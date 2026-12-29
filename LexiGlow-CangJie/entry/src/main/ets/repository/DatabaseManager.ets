import * as core from 'liblexiglow.so';
import { databaseError, DatabaseRows } from './DatabaseRows';
import { common } from '@kit.AbilityKit';
import { relationalStore } from '@kit.ArkData';

export class DatabaseStatement {
  readonly sql: string;
  readonly args: relationalStore.ValueType[] = [];
  readonly next: number;

  constructor(plan: string[], index: number = 0) {
    if (index + 2 > plan.length) { throw new Error('数据库语句不完整'); }
    this.sql = plan[index++];
    const types = plan[index++];
    if (index + types.length > plan.length) { throw new Error('数据库参数数量错误'); }
    for (let i = 0; i < types.length; i++) {
      const value = plan[index++];
      if (types[i] === 's') { this.args.push(value); }
      else if (types[i] === 'i' && Number.isSafeInteger(Number(value)) && value !== '') {
        this.args.push(Number(value));
      } else { throw new Error('数据库参数类型错误'); }
    }
    this.next = index;
  }
}

/** All reads and writes inside a transaction use its connection, including reads after batchInsert. */
export class DatabaseTransaction {
  private transaction: relationalStore.Transaction;

  constructor(transaction: relationalStore.Transaction) {
    this.transaction = transaction;
  }

  async executeSql(sql: string, args: relationalStore.ValueType[] = []): Promise<void> {
    try { await this.transaction.execute(sql, args); }
    catch (error) { throw databaseError('写入', error as Error); }
  }

  querySql(sql: string, args: relationalStore.ValueType[] = []): Promise<DatabaseRows> {
    return DatabaseRows.query(this.transaction, sql, args);
  }

  queryPlan(plan: string[]): Promise<DatabaseRows> {
    const statement = new DatabaseStatement(plan);
    if (statement.next !== plan.length) { throw new Error('数据库查询语句数量错误'); }
    return this.querySql(statement.sql, statement.args);
  }

  /** Only native plans produce these statements. Keep the original transaction connection. */
  async applyPlan(plan: string[]): Promise<void> {
    let index = 0;
    while (index < plan.length) {
      const statement = new DatabaseStatement(plan, index);
      await this.executeSql(statement.sql, statement.args);
      index = statement.next;
    }
  }

  async insertRows<T>(key: string, rows: T[], fields: (row: T, index: number) => string[],
    bookId: string = ''): Promise<void> {
    for (let start = 0; start < rows.length; start += 500) {
      const data = [key, bookId];
      const end = Math.min(start + 500, rows.length);
      for (let i = start; i < end; i++) {
        for (const field of fields(rows[i], i)) { data.push(field); }
      }
      await this.insertPage(data);
    }
  }

  // Bind the original numeric values without converting the whole row to
  // strings and back. Native code chooses the surviving rows and their IDs.
  async insertMapped<T>(key: string, rows: T[], localId: (item: T) => string,
    values: (item: T, id: number) => relationalStore.ValueType[]): Promise<void> {
    for (let start = 0; start < rows.length; start += 500) {
      const ids = [key];
      const end = Math.min(start + 500, rows.length);
      for (let i = start; i < end; i++) { ids.push(localId(rows[i])); }
      const plan = core.transform('mappedStorage', ids);
      const width = plan[1].length;
      const batch: relationalStore.ValuesBucket[] = [];
      for (let i = 2 + width; i < plan.length; i += 2) {
        const offset = start + Number(plan[i]);
        const data = values(rows[offset], Number(plan[i + 1]));
        if (data.length !== width) { throw new Error('数据库字段数量错误'); }
        const row: relationalStore.ValuesBucket = {};
        for (let col = 0; col < width; col++) {
          row[plan[2 + col]] = data[col];
        }
        batch.push(row);
      }
      if (batch.length > 0) { await this.batchInsert(plan[0], batch); }
    }
  }

  async insertPage(data: string[]): Promise<void> {
    const plan = core.transform('storageRows', data);
    const types = plan[1];
    const width = types.length;
    if (width === 0 || plan.length < width + 2 || (plan.length - 2) % width !== 0) {
      throw new Error('数据库字段数量错误');
    }
    const rows: relationalStore.ValuesBucket[] = [];
    for (let i = 2 + width; i < plan.length; i += width) {
      const row: relationalStore.ValuesBucket = {};
      for (let col = 0; col < width; col++) {
        const value = plan[i + col];
        const name = plan[2 + col];
        if (types[col] === 's') { row[name] = value; }
        else if (types[col] === 'i' && value !== '' && Number.isSafeInteger(Number(value))) {
          row[name] = Number(value);
        } else { throw new Error('数据库参数类型错误'); }
      }
      rows.push(row);
    }
    if (rows.length > 0) { await this.batchInsert(plan[0], rows); }
  }

  async batchInsert(table: string, values: relationalStore.ValuesBucket[]): Promise<number> {
    try { return await this.transaction.batchInsert(table, values); }
    catch (error) { throw databaseError('批量写入', error as Error); }
  }
}

/** Owns the connection and serializes transactions so one mutation cannot commit another's work. */
export class DatabaseManager {
  private store: relationalStore.RdbStore | undefined = undefined;
  private writes: Promise<void> = Promise.resolve();
  private safetyBackupName: string = 'pre_restore.db';

  async initialize(context: common.Context, databaseName: string = 'ciying.db'): Promise<void> {
    this.safetyBackupName = core.transform('safetyFile', [databaseName])[0];
    const config: relationalStore.StoreConfig = {
      name: databaseName, securityLevel: relationalStore.SecurityLevel.S1
    };
    try {
      this.store = await relationalStore.getRdbStore(context, config);
      await this.store.executeSql('PRAGMA foreign_keys = ON');
    } catch (error) { throw databaseError('打开', error as Error); }
    const schema = core.transform('upgradeStore', [String(this.store.version)]);
    if (schema.length > 0) {
      await this.transaction((store: DatabaseTransaction) => store.applyPlan(schema));
    }
  }

  getStore(): relationalStore.RdbStore {
    if (!this.store) {
      throw new Error('学习数据库尚未初始化');
    }
    return this.store;
  }

  async transaction(operation: (store: DatabaseTransaction) => Promise<void>, safetyBackup: boolean = false): Promise<void> {
    const task = this.writes.then(async () => {
      const store = this.getStore();
      const steps = core.transform('transactionPlan', [safetyBackup ? '1' : '0']);
      let transaction: relationalStore.Transaction | undefined = undefined;
      let failure: Error | undefined = undefined;
      for (const step of steps) {
        if (failure === undefined) {
          try {
            if (step === 'backup') { await store.backup(this.safetyBackupName); }
            else if (step === 'begin') { transaction = await store.createTransaction(); }
            else if (step === 'work' && transaction) { await operation(new DatabaseTransaction(transaction)); }
            else if (step === 'commit' && transaction) { await transaction.commit(); return; }
            else { throw new Error('未知的学习事务操作'); }
          } catch (error) {
            // Failed backups or failed opens have not mutated any data.
            if (!transaction) { throw error as Error; }
            failure = new Error((error as Error)?.message || '学习数据保存失败');
          }
        } else if (step === 'rollback' && transaction) {
          try { await transaction.rollback(); }
          catch (_) {
            if (!steps.includes('restore')) { throw new Error('学习事务回滚失败，请重新打开应用'); }
          }
        } else if (step === 'restore') {
          await store.restore(this.safetyBackupName);
        }
      }
      if (failure) { throw failure; }
    });
    this.writes = task.then(() => {}, () => {});
    await task;
  }

  async backup(destination: string): Promise<void> {
    const task = this.writes.then(() => this.getStore().backup(destination));
    this.writes = task.then(() => {}, () => {});
    await task;
  }
}
