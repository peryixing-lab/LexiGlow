import * as core from 'liblexiglow.so';
import { DatabaseManager, DatabaseTransaction } from './DatabaseManager';

/** The current ResultSet must be closed before applying the approved writes. */
class ReplayPages {
  private state: string[] = new Array<string>(12).fill('');
  private pending: string[][] = [];
  readonly approved: string[][] = [];

  append(mode: string, fields: string[], finalPage: boolean): void {
    const data = core.transform('replayHistory', [mode, finalPage ? 'finish' : 'page'].concat(this.state, fields));
    this.state = data.slice(0, 12);
    let i = 12;
    while (i < data.length) {
      const action = data[i++];
      const size = Number(data[i++]);
      if (size > 0) { this.pending.push(data.slice(i, i + size)); }
      i += size;
      if (action === 'accept') {
        for (const batch of this.pending) { this.approved.push(batch); }
      }
      if (action !== 'hold') { this.pending = []; }
    }
  }
}

async function migrate(database: DatabaseManager, mode: string): Promise<void> {
  await database.transaction(async (store: DatabaseTransaction) => {
    const marker = await store.querySql(core.transform('migrationSource', [mode])[0]);
    let version = '';
    try { if (marker.goToFirstRow()) { version = marker.getString(0); } }
    finally { marker.close(); }
    const source = core.transform('migrationSource', [mode, version]);
    if (source.length === 0) { return; }
    const rows = await store.querySql(source[0]);
    const pages = new ReplayPages();
    try {
      let fields: string[] = [];
      while (rows.goToNextRow()) {
        for (let i = 0; i < 9; i++) { fields.push(String(rows.getLong(i))); }
        if (fields.length === 2048 * 9) {
          pages.append(mode, fields, false);
          fields = [];
        }
      }
      pages.append(mode, fields, true);
    } finally { rows.close(); }
    for (const plan of pages.approved) { await store.applyPlan(plan); }
    await store.applyPlan(core.transform('finishMigration', [mode]));
  });
}

export function migrateLearningSemantics(database: DatabaseManager): Promise<void> {
  return migrate(database, 'learning');
}

export function migrateAdaptiveMetrics(database: DatabaseManager): Promise<void> {
  return migrate(database, 'adaptive');
}
