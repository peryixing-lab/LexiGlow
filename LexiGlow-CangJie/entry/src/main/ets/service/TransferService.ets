import { BookImportTask } from './BookImportTask';
import { BackupJson } from './BackupJson';
import { documentType, readDocument } from './DocumentFile';
import * as core from 'liblexiglow.so';
import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { fileIo, picker } from '@kit.CoreFileKit';
import { DocxReader } from './DocxReader';
import { Word, DataExport } from '../model/AppModels';
import { BackupService } from './BackupService';
import { dateKey } from '../utils/TimeUtils';

export class ImportedBook {
  name: string;
  words: Word[];
  constructor(name: string, words: Word[]) {
    this.name = name;
    this.words = words;
  }
}

class ImportDocument {
  format: string = '';
  name: string = '';
  words: Word[] = [];
}

/** Picker grants access only to the file selected by the user, with no storage permission. */
export class TransferService {

  /** @throws { BusinessError } The picker or file read failed before import preview. */
  static async importFile(context: common.UIAbilityContext, task?: BookImportTask): Promise<ImportedBook> {
    task?.check();
    const options = new picker.DocumentSelectOptions();
    options.maxSelectNumber = 1;
    options.fileSuffixFilters = ['词书 JSON / CSV / TXT / DOCX|.json,.csv,.txt,.docx'];
    const uris = await new picker.DocumentViewPicker(context).select(options);
    task?.check();
    if (uris.length === 0) {
      throw new Error('已取消选择文件');
    }
    const file = await fileIo.open(uris[0], fileIo.OpenMode.READ_ONLY);
    try {
      const bytes = await readDocument(file.fd, 'book', task);
      task?.check();
      const source = documentType('book', uris[0], bytes);
      const name = source[1];
      if (source[0] === 'docx') {
        return await TransferService.parseDocx(bytes, name, task);
      }
      const content = util.TextDecoder.create('utf-8', { fatal: true }).decodeToString(bytes);
      return await TransferService.parseAsync(content, name, task);
    } finally {
      await fileIo.close(file);
    }
  }

  /** @throws { BusinessError } The backup file could not be opened or read. */
  static async importBackup(context: common.UIAbilityContext): Promise<DataExport> {
    const options = new picker.DocumentSelectOptions();
    options.maxSelectNumber = 1;
    options.fileSuffixFilters = ['词萤学习备份|.json'];
    const uris = await new picker.DocumentViewPicker(context).select(options);
    if (uris.length === 0) { throw new Error('已取消选择文件'); }
    const file = await fileIo.open(uris[0], fileIo.OpenMode.READ_ONLY);
    try {
      const size = (await fileIo.stat(file.fd)).size;
      const plan = core.transform('readPolicy', ['backup', String(size)]);
      const json = new BackupJson();
      const decoder = util.TextDecoder.create('utf-8', { fatal: true });
      const buffer = new ArrayBuffer(Math.min(size, Number(plan[0]), 65536));
      let offset = 0;
      let invalid = false;
      while (offset < size) {
        const length = Math.min(buffer.byteLength, size - offset);
        const count = await fileIo.read(file.fd, buffer, { length: length });
        if (count <= 0 || count > length) { throw new Error(plan[1]); }
        offset += count;
        if (!invalid) {
          try { json.append(decoder.decodeToString(new Uint8Array(buffer, 0, count), { stream: offset < size })); }
          catch (_) { invalid = true; }
        }
      }
      if (invalid) { throw new Error('备份编码有误，请选择词萤导出的 JSON 文件'); }
      return BackupService.preview(json);
    } finally { await fileIo.close(file); }
  }

  /** @throws { BusinessError } The selected backup destination could not be written. */
  static async exportFile(context: common.UIAbilityContext, data: string | string[]): Promise<string> {
    const parts: string[] = typeof data === 'string' ? [data] : data;
    const encoder = new util.TextEncoder();
    let size = 0;
    for (const part of parts) {
      size += /[^\x00-\x7F]/.test(part) ? encoder.encodeInto(part).byteLength : part.length;
    }
    if (size > BackupService.MAX_BYTES) {
      throw new Error('学习备份超过 20 MB，暂时无法导出完整备份');
    }
    return TransferService.save(context, parts,
      `词萤学习备份_${dateKey(Date.now())}.json`, 'JSON 数据|.json');
  }

  /** @throws { BusinessError } The selected word list destination could not be written. */
  static async exportBookFile(context: common.UIAbilityContext, name: string, words: Word[],
    format: string): Promise<string> {
    const content = TransferService.formatBook(name, words, format);
    const filename = (name.trim().replace(/[\\/:*?"<>|\u0000-\u001F]/g, '_').slice(0, 60) || '词萤词书') + `.${format}`;
    return TransferService.save(context, [content], filename, `词书 ${format.toUpperCase()}|.${format}`);
  }

  static formatBook(name: string, words: Word[], format: string): string {
    if (format === 'json') {
      const book = new ImportDocument();
      book.name = name;
      book.words = words;
      return JSON.stringify(book, null, 2);
    }
    const rows: string[] = [format];
    for (const word of words) {
      rows.push(word.word, word.phonetic, word.meaning, word.example, word.translation);
    }
    return core.transform('formatBook', rows)[0];
  }

  /** @throws { BusinessError } Propagate write and close failures to prevent a false success message. */
  private static async save(context: common.UIAbilityContext, parts: string[], filename: string,
    filter: string): Promise<string> {
    const options = new picker.DocumentSaveOptions();
    options.newFileNames = [filename];
    options.fileSuffixChoices = [filter];
    const uris = await new picker.DocumentViewPicker(context).save(options);
    if (uris.length === 0) {
      throw new Error('已取消保存文件');
    }
    const encoder = new util.TextEncoder();
    const file = await fileIo.open(uris[0], fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
    try {
      for (const part of parts) {
        const bytes = encoder.encodeInto(part);
        let offset = 0;
        while (offset < bytes.length) {
          const buffer = offset === 0 && bytes.byteLength <= 65536 && bytes.buffer.byteLength === bytes.byteLength ?
            bytes.buffer : bytes.slice(offset, offset + 65536).buffer;
          const count = await fileIo.write(file.fd, buffer);
          if (count <= 0 || count > buffer.byteLength) { throw new Error('备份未能完整写入，请重试'); }
          offset += count;
        }
      }
    } finally {
      await fileIo.close(file);
    }
    return uris[0];
  }

  // Preserve the synchronous entry point for existing callers. File, paste
  // and DOCX import use the same field adapter with background preparation.
  static parse(text: string, name: string = '我的导入词书'): ImportedBook {
    return TransferService.book(core.transform('parseBook', TransferService.fields(text, name)));
  }

  static async parseAsync(text: string, name: string = '我的导入词书', task?: BookImportTask): Promise<ImportedBook> {
    task?.progress('解析词书', 20);
    const fields = TransferService.fields(text, name);
    const rows = await BookImportTask.batch(['parseBook'].concat(fields), task);
    task?.progress('整理词条', 35);
    return TransferService.book(rows);
  }

  private static fields(text: string, name: string): string[] {
    const content = text.replace(/^\uFEFF/, '').trim();
    const kind = core.transform('importKind', [String(content.length), content.charAt(0)])[0];
    let words: Word[] = [];
    let rows: string[] = ['text', name, content];
    if (kind !== 'text') {
      let document: ImportDocument | undefined = undefined;
      try {
        if (kind === 'array') {
          words = JSON.parse(content) as Word[];
        } else {
          document = JSON.parse(content) as ImportDocument;
          words = document.words;
        }
      } catch (_error) {
        throw new Error('JSON 格式有误，请使用单词数组或含 words 数组的词书');
      }
      const bookName = core.transform('importedBookName', [typeof document?.format === 'string' ? document.format : '',
        Array.isArray(words) ? String(words.length) : '-1', typeof document?.name === 'string' ? document.name : '', name])[0];
      rows = ['json', bookName];
      for (const item of words) {
        if (item === null || typeof item !== 'object') {
          rows.push('!', '', '', '', '');
          continue;
        }
        rows.push(TransferService.field(item.word), TransferService.field(item.phonetic),
          TransferService.field(item.meaning), TransferService.field(item.example), TransferService.field(item.translation));
      }
    }
    return rows;
  }

  private static book(data: string[]): ImportedBook {
    const normalized: Word[] = [];
    for (let i = 1; i < data.length; i += 5) {
      const word = new Word();
      word.word = data[i];
      word.phonetic = data[i + 1];
      word.meaning = data[i + 2];
      word.example = data[i + 3];
      word.translation = data[i + 4];
      normalized.push(word);
    }
    return new ImportedBook(data[0], normalized);
  }

  private static field(value: string): string {
    if (value === undefined || value === null) { return ''; }
    return typeof value === 'string' ? ':' + value : '?';
  }

  static async parseDocx(bytes: Uint8Array, name: string = '我的导入词书', task?: BookImportTask): Promise<ImportedBook> {
    task?.progress('读取文档', 11);
    const text = await DocxReader.read(bytes);
    const lines = await BookImportTask.batch(['docxLines', text], task);
    return TransferService.parseAsync(lines[0], name, task);
  }
}
