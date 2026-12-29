import * as core from 'liblexiglow.so';
import { DataExport } from '../model/AppModels';

const INVALID_JSON = '备份不是完整的 JSON 文件，请重新导出';

// Every array at this level is replaced with its slot before JSON.parse.
// Resolving slots only after parsing preserves duplicate and escaped keys.
class ArrayPages {
  private arrays: Object[][] = [];
  private page: string[] = [];

  open(): string {
    const slot = '[' + String(this.arrays.length) + ']';
    this.arrays.push([]);
    return slot;
  }

  append(text: string): void {
    if (text.length > 0) { this.page.push(text); }
  }

  flush(last: boolean, children?: ArrayPages): void {
    const rows = JSON.parse('[' + this.page.join('') + ']') as Object[];
    this.page = [];
    const target = this.arrays[this.arrays.length - 1];
    if (rows.length === 0 && (!last || target.length > 0)) { throw new Error(INVALID_JSON); }
    for (const row of rows) {
      if (children) { children.restore(row); }
      target.push(row);
    }
    // All nested slots in this batch have now been resolved or overwritten
    // by duplicate JSON keys. The next outer page starts with a fresh table.
    if (children) { children.clear(); }
  }

  restore(row: Object): void {
    if (this.arrays.length === 0 || !row || typeof row !== 'object') { return; }
    const fields = row as Record<string, Object>;
    for (const key of Object.keys(fields)) {
      const value = fields[key];
      if (Array.isArray(value)) { fields[key] = this.arrays[Number(value[0])]; }
    }
  }

  clear(): void {
    this.arrays = [];
    this.page = [];
  }
}

export class BackupJson {
  private cursor: string[] = ['0', '0', '-1', '-1'];
  private header: string[] = [];
  private outer: ArrayPages = new ArrayPages();
  private inner: ArrayPages = new ArrayPages();
  private first: boolean = true;
  private failed: boolean = false;

  append(chunk: string): void {
    if (this.failed || chunk.length === 0) { return; }
    const text = this.first ? chunk.replace(/^\uFEFF/, '') : chunk;
    this.first = false;
    try {
      const cuts = core.transform('backupScan', this.cursor.concat([text]));
      this.cursor = cuts.slice(0, 4);
      let offset = 0;
      for (let i = 4; i < cuts.length; i += 2) {
        const at = Number(cuts[i + 1]);
        const part = text.slice(offset, at);
        switch (cuts[i]) {
          case 'open':
            this.header.push(part, this.outer.open());
            break;
          case 'innerOpen':
            this.outer.append(part);
            this.outer.append(this.inner.open());
            break;
          case 'innerPage':
          case 'innerClose':
            this.inner.append(part);
            this.inner.flush(cuts[i] === 'innerClose');
            break;
          case 'page':
          case 'close':
            this.outer.append(part);
            this.outer.flush(cuts[i] === 'close', this.inner);
            break;
          default: throw new Error(INVALID_JSON);
        }
        offset = at + 1;
      }
      if (offset < text.length) {
        if (this.cursor[3] !== '-1') { this.inner.append(text.slice(offset)); }
        else if (this.cursor[2] !== '-1') { this.outer.append(text.slice(offset)); }
        else { this.header.push(text.slice(offset)); }
      }
    } catch (_) {
      // Finish reading to preserve the precedence of file and UTF-8 errors.
      this.failed = true;
      this.clear();
    }
  }

  private clear(): void {
    this.outer.clear();
    this.inner.clear();
    this.header = [];
  }

  finish(): DataExport {
    if (this.first) { throw new Error('请选择不超过 20 MB 的词萤学习备份'); }
    if (this.failed || this.cursor[0] !== '0' || this.cursor[1] !== '0') { throw new Error(INVALID_JSON); }
    try {
      const data = JSON.parse(this.header.join('')) as DataExport;
      if (!Array.isArray(data)) { this.outer.restore(data); }
      return data;
    } catch (_) { throw new Error(INVALID_JSON); }
    finally { this.clear(); }
  }
}
