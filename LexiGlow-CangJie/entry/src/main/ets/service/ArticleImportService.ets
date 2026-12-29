import { documentType, readDocument } from './DocumentFile';
import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { fileIo, picker } from '@kit.CoreFileKit';
import { ArticleImport } from '../model/ArticleModels';
import { normalizeArticleBody } from '../utils/ArticleTokenizer';
import { DocxReader } from './DocxReader';

export class ArticleImportService {
  /** Picker cancellation returns no draft and never writes article data.
   * @throws { BusinessError } A failed picker or file read leaves the draft untouched.
   */
  static async importFile(context: common.UIAbilityContext): Promise<ArticleImport | undefined> {
    const options = new picker.DocumentSelectOptions();
    options.maxSelectNumber = 1;
    options.fileSuffixFilters = ['文章 TXT / DOCX|.txt,.docx'];
    const uris = await new picker.DocumentViewPicker(context).select(options);
    if (uris.length === 0) { return undefined; }
    const file = await fileIo.open(uris[0], fileIo.OpenMode.READ_ONLY);
    try {
      const bytes = await readDocument(file.fd, 'article');
      const source = documentType('article', uris[0], bytes);
      let body: string;
      if (source[0] === 'docx') {
        body = await DocxReader.read(bytes);
      } else {
        try { body = util.TextDecoder.create('utf-8', { fatal: true }).decodeToString(bytes); }
        catch (_) { throw new Error('TXT 编码无法读取，请保存为 UTF-8 后再导入'); }
      }
      const draft = new ArticleImport();
      draft.title = source[1];
      draft.body = normalizeArticleBody(body);
      return draft;
    } finally { await fileIo.close(file); }
  }
}
