import * as core from 'liblexiglow.so';
import { common, Want } from '@kit.AbilityKit';
import { uniformTypeDescriptor as utd } from '@kit.ArkData';
import { util } from '@kit.ArkTS';
import { fileIo as fs, fileUri } from '@kit.CoreFileKit';
import { systemShare } from '@kit.ShareKit';
import { MistakeWord, Word, WordEnrichment, WordProgress } from '../model/AppModels';
import { ArticleImport } from '../model/ArticleModels';
import { SentenceMemory } from '../model/ExperienceModels';
import { dateKey } from '../utils/TimeUtils';
import { SharedWordService } from './SharedWordService';

/**
 * Bidirectional bridge between LexiGlow (词萤) and LexiNote (知萤):
 * 1. Exports words, collected sentences, and mistake books as YAML-Frontmatter + WikiLink Markdown notes for LexiNote.
 * 2. Converts incoming Markdown notes from LexiNote into clean prose articles for LexiGlow companion reading.
 */
export class LexiNoteBridgeService {
  static sanitizeFileName(rawTitle: string, fallback: string = '词萤学习笔记'): string {
    return core.transform('noteName', [rawTitle || '', fallback])[0];
  }

  static resolveMarkdownUtd(): string {
    try {
      const resolved = utd.getUniformDataTypeByFilenameExtension('.md');
      if (resolved && resolved.trim().length > 0) {
        return resolved;
      }
    } catch (_) {}
    return 'general.markdown';
  }

  private static encodeSpelling(spelling: string): string {
    return encodeURIComponent(spelling.trim().toLowerCase().replace(/’/g, "'"));
  }

  static buildWordNoteMarkdown(word: Word, progress: WordProgress,
    enrichment?: WordEnrichment, today: string = dateKey()): string {
    const rows: string[] = [word.word, LexiNoteBridgeService.encodeSpelling(word.word), word.phonetic || '',
      word.meaning || '', String(progress.strength || 0), String(progress.reviewCount), today,
      word.example || '', word.translation || ''];
    if (enrichment) {
      const collocations: string[] = enrichment.collocations ?? [];
      const family = enrichment.familyWords ?? [];
      rows.push(enrichment.prefix || '', enrichment.root || '', enrichment.suffix || '', enrichment.analysis || '',
        String(collocations.length), String(family.length));
      for (const item of collocations) { rows.push(item); }
      for (const relation of family) { rows.push(relation.word?.word || ''); }
      for (const item of enrichment.confusingWords ?? []) {
        rows.push(item.word?.word || '', item.note || '', item.word?.meaning || '');
      }
    }
    return core.transform('wordNote', rows)[0];
  }

  static buildSentenceNoteMarkdown(memory: SentenceMemory, explicitSpelling: string = '', today: string = dateKey()): string {
    return core.transform('sentenceNote', [memory.sentence, memory.articleTitle || '', String(memory.articleId),
      memory.note || '', explicitSpelling, today, LexiNoteBridgeService.encodeSpelling(explicitSpelling)])[0];
  }

  static buildSentenceCollectionMarkdown(memories: SentenceMemory[], today: string = dateKey()): string {
    const rows: string[] = [today];
    for (const item of memories.slice(0, 50)) {
      rows.push(item.sentence, item.articleTitle || '', String(item.articleId), item.note || '');
    }
    return core.transform('sentenceCollection', rows)[0];
  }

  static buildMistakeBookMarkdown(mistakes: MistakeWord[], today: string = dateKey()): string {
    const rows: string[] = [today];
    for (const item of mistakes.slice(0, 50)) {
      const word = item.word;
      rows.push(word.word, word.phonetic || '', word.meaning || '', String(item.wrongCount), String(item.strength),
        LexiNoteBridgeService.encodeSpelling(word.word), word.example || '', word.translation || '');
    }
    return core.transform('mistakesNote', rows)[0];
  }

  static extractArticleFromMarkdown(rawMarkdown: string, fallbackTitle: string = '知萤联动文章'): ArticleImport {
    const data = core.transform('noteArticle', [rawMarkdown || '', fallbackTitle || '']);
    const result = new ArticleImport();
    result.title = data[0];
    result.body = data[1];
    return result;
  }

  static readSharedFileUri(uri: string): string {
    if (!uri) {
      return '';
    }
    const path = uri.startsWith('file:') ? new fileUri.FileUri(uri).path : uri;
    try {
      const file = fs.openSync(uri, fs.OpenMode.READ_ONLY);
      try {
        let stat = fs.statSync(file.fd);
        if (stat.size <= 0 && fs.accessSync(path)) {
          stat = fs.statSync(path);
        }
        if (stat.size <= 0 || stat.size > 512 * 1024) {
          return '';
        }
        const buffer = new ArrayBuffer(stat.size);
        const readLen = fs.readSync(file.fd, buffer);
        return util.TextDecoder.create('utf-8', { ignoreBOM: true }).decodeToString(new Uint8Array(buffer, 0, readLen));
      } finally {
        fs.closeSync(file);
      }
    } catch (_) {
      try {
        const size = fs.statSync(path).size;
        if (size > 0 && size <= 512 * 1024) {
          return (fs.readTextSync(path) || '').replace(/^\uFEFF/, '');
        }
      } catch (_) { return ''; }
      return '';
    }
  }

  static async resolveSharedWant(want: Want): Promise<ArticleImport> {
    const result = new ArticleImport();
    result.title = '知萤联动笔记';
    result.body = '';
    try {
      const direct = await SharedWordService.textFromWant(want);
      if (direct) {
        result.body = direct;
      }
      if (want.action === 'ohos.want.action.sendData') {
        const shared = await systemShare.getSharedData(want);
        for (const record of shared.getRecords()) {
          if (record.title && record.title.trim()) {
            result.title = record.title.trim().replace(/\.(md|markdown|txt)$/i, '').slice(0, 80) || result.title;
          }
          if (!result.body && record.uri) {
            const fileText = LexiNoteBridgeService.readSharedFileUri(record.uri);
            if (fileText.trim()) {
              result.body = fileText.trim().slice(0, 60000);
            }
          }
        }
      }
      if (result.body.trim()) {
        const cleaned = LexiNoteBridgeService.extractArticleFromMarkdown(result.body, result.title);
        if (cleaned.title) {
          result.title = cleaned.title;
        }
        if (cleaned.body) {
          result.body = cleaned.body;
        }
      }
    } catch (_) {}
    return result;
  }

  /** @throws { BusinessError } The cache file could not be created or flushed. */
  static writeShareFile(context: common.Context, title: string, markdownContent: string): string {
    const baseDir = context.cacheDir || context.filesDir;
    const shareDir = `${baseDir}/lexinote-share`;
    if (!fs.accessSync(shareDir)) {
      fs.mkdirSync(shareDir, true);
    }
    const fileName = LexiNoteBridgeService.sanitizeFileName(title);
    const fullPath = `${shareDir}/${fileName}`;
    const normalized = markdownContent.replace(/\r\n?/g, '\n');
    const content = normalized.endsWith('\n') ? normalized : `${normalized}\n`;
    const file = fs.openSync(fullPath, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
    try {
      fs.writeSync(file.fd, content);
      fs.fsyncSync(file.fd);
    } finally {
      fs.closeSync(file);
    }
    return fullPath;
  }

  static extractFrontmatterTitle(markdownContent: string, fallbackTitle: string): string {
    const fields = core.transform('noteTitle', [markdownContent || '', fallbackTitle || '']);
    const value = fields[0];
    if (value.startsWith('"') && value.endsWith('"')) {
      try { return (JSON.parse(value) as string).trim(); } catch (_) {}
    }
    return fields[1];
  }

  /** @throws { BusinessError } The share file or system share panel is unavailable. */
  static async shareMarkdownToLexiNote(
    context: common.UIAbilityContext,
    title: string,
    markdownContent: string
  ): Promise<void> {
    const normalized = (markdownContent || '').replace(/\r\n?/g, '\n');
    const content = normalized.endsWith('\n') ? normalized : `${normalized}\n`;
    const cleanTitle = LexiNoteBridgeService.extractFrontmatterTitle(content, title);

    const encodedTitle = encodeURIComponent(cleanTitle);
    const encodedContent = encodeURIComponent(content);
    const importUri = encodedContent.length <= 3200
      ? `lexinote://import?source=LexiGlow&workspace=${encodeURIComponent('词萤')}&title=${encodedTitle}&content=${encodedContent}`
      : `lexinote://import?source=LexiGlow&workspace=${encodeURIComponent('词萤')}&title=${encodedTitle}`;
    const wantParams: Record<string, Object> = {
      'lexinoteMarkdownTitle': cleanTitle,
      'lexinoteMarkdownContent': content,
      'lexinoteSourceApp': 'LexiGlow',
      'lexinoteWorkspaceName': '词萤'
    };
    try {
      await context.startAbility({
        bundleName: 'com.lovexjy.lexinote',
        abilityName: 'EntryAbility',
        uri: importUri,
        parameters: wantParams
      });
      return;
    } catch (_) {
      try {
        await context.startAbility({
          action: 'ohos.want.action.viewData',
          entities: ['entity.system.browsable'],
          uri: importUri,
          parameters: wantParams
        });
        return;
      } catch (_) {}
    }

    const filePath = LexiNoteBridgeService.writeShareFile(context, cleanTitle, content);
    const fileName = LexiNoteBridgeService.sanitizeFileName(cleanTitle);
    const record: systemShare.SharedRecord = {
      utd: LexiNoteBridgeService.resolveMarkdownUtd(),
      uri: fileUri.getUriFromPath(filePath),
      title: fileName,
      label: 'FILE',
      description: '词萤 LexiGlow · 导出到知萤双链笔记'
    };
    const shareData = new systemShare.SharedData(record);
    const controller = new systemShare.ShareController(shareData);
    await controller.show(context, {
      previewMode: systemShare.SharePreviewMode.DEFAULT,
      selectionMode: systemShare.SelectionMode.SINGLE
    });
  }
}
