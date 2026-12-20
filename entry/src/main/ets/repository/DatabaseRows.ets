import { BusinessError } from '@kit.BasicServicesKit';
import { relationalStore } from '@kit.ArkData';

/** Keep SQL and user content out of diagnostics. Failed reads must abort the operation. */
export function databaseError(operation: string, error: Error): Error {
  const code = (error as BusinessError).code;
  if (typeof code === 'number') {
    return new Error(`学习数据库${operation}失败（${code}）`);
  }
  return error;
}

/** Owns one cursor. Callers close it in finally, including on a failed field conversion. */
export class DatabaseRows {
  private rows: relationalStore.ResultSet;
  private indexes: Map<string, number> = new Map<string, number>();

  private constructor(rows: relationalStore.ResultSet) {
    this.rows = rows;
  }

  static async query(store: relationalStore.RdbStore | relationalStore.Transaction, sql: string,
    args: relationalStore.ValueType[] = []): Promise<DatabaseRows> {
    try {
      return new DatabaseRows(await store.querySql(sql, args));
    } catch (error) {
      throw databaseError('查询', error as Error);
    }
  }

  private index(column: number | string): number {
    if (typeof column === 'number') { return column; }
    const cached = this.indexes.get(column);
    if (cached !== undefined) { return cached; }
    let index: number;
    try { index = this.rows.getColumnIndex(column); }
    catch (error) { throw databaseError(`定位字段 ${column}`, error as Error); }
    if (index < 0) { throw new Error(`学习数据缺少字段 ${column}`); }
    this.indexes.set(column, index);
    return index;
  }

  get columnNames(): string[] { return this.rows.columnNames; }

  goToFirstRow(): boolean {
    try { return this.rows.goToFirstRow(); }
    catch (error) { throw databaseError('定位首行', error as Error); }
  }

  goToNextRow(): boolean {
    try { return this.rows.goToNextRow(); }
    catch (error) { throw databaseError('读取下一行', error as Error); }
  }

  getString(column: number | string): string {
    try { return this.rows.getString(this.index(column)); }
    catch (error) { throw databaseError(`读取文本字段 ${column}`, error as Error); }
  }

  getLong(column: number | string): number {
    try { return this.rows.getLong(this.index(column)); }
    catch (error) { throw databaseError(`读取整数字段 ${column}`, error as Error); }
  }

  getDouble(column: number | string): number {
    try { return this.rows.getDouble(this.index(column)); }
    catch (error) { throw databaseError(`读取数值字段 ${column}`, error as Error); }
  }

  close(): void {
    try { this.rows.close(); }
    catch (error) { console.warn('词萤数据库游标关闭失败', (error as BusinessError).code); }
  }
}
