import * as core from 'liblexiglow.so';
import { DatabaseRows } from '../repository/DatabaseRows';
import { DatabaseManager, DatabaseTransaction } from '../repository/DatabaseManager';
import { PendingWordDraft } from '../model/PendingWordModels';
import { DataExport } from '../model/AppModels';

/** Unknown words remain drafts until the user supplies a meaning; they are never daily tasks. */
export class PendingWordService {
  private static instance: PendingWordService = new PendingWordService();
  private database?: DatabaseManager;
  static getInstance(): PendingWordService { return PendingWordService.instance; }
  initialize(database: DatabaseManager): void { this.database = database; }
  private db(): DatabaseManager {
    if (!this.database) { throw new Error('待补充词尚未载入'); }
    return this.database;
  }
  private static read(rows: DatabaseRows): PendingWordDraft[] {
    const result: PendingWordDraft[] = [];
    try { while (rows.goToNextRow()) {
      const draft = new PendingWordDraft(); draft.id = rows.getString(0); draft.spelling = rows.getString(1);
      draft.sentence = rows.getString(2); draft.articleId = rows.getLong(3); draft.articleTitle = rows.getString(4);
      draft.paragraphKey = rows.getString(5); draft.targetText = rows.getString(6); draft.targetStart = rows.getLong(7);
      draft.createdAt = rows.getLong(8); result.push(draft);
    } } finally { rows.close(); }
    return result;
  }
  list(): Promise<PendingWordDraft[]> {
    return DatabaseRows.query(this.db().getStore(), 'SELECT * FROM pending_word ORDER BY created_at DESC,id DESC LIMIT 500')
      .then((rows: DatabaseRows): PendingWordDraft[] => PendingWordService.read(rows));
  }
  private static fields(draft: PendingWordDraft): string[] {
    return [draft.id, draft.spelling, draft.sentence, String(draft.articleId), draft.articleTitle,
      draft.paragraphKey, draft.targetText, String(draft.targetStart), String(draft.createdAt)];
  }

  private static async resolveSource(store: DatabaseTransaction, draft: PendingWordDraft): Promise<void> {
    if (draft.articleId <= 0) { return; }
    const article = await store.querySql('SELECT id FROM article WHERE id=?', [draft.articleId]);
    try {
      const source = core.transform('detachedSource', [String(draft.articleId), draft.paragraphKey, article.goToFirstRow() ? '1' : '0']);
      draft.articleId = Number(source[0]);
      draft.paragraphKey = source[1];
    } finally { article.close(); }
  }

  async save(input: PendingWordDraft): Promise<void> {
    const draft = JSON.parse(JSON.stringify(input)) as PendingWordDraft;
    draft.spelling = core.transform('draft', [draft.id, draft.spelling, draft.sentence, draft.targetText,
      String(draft.targetStart), String(draft.articleId), draft.articleTitle, draft.paragraphKey, String(draft.createdAt)])[0];
    await this.db().transaction(async (store: DatabaseTransaction) => {
      await PendingWordService.resolveSource(store, draft);
      const existing = await store.querySql('SELECT id FROM pending_word WHERE spelling=? AND article_id=? AND paragraph_key=? AND sentence=?',
        [draft.spelling, draft.articleId, draft.paragraphKey, draft.sentence]);
      try { if (existing.goToFirstRow()) { return; } } finally { existing.close(); }
      const count = await store.querySql('SELECT COUNT(*) FROM pending_word');
      let total = 0;
      try { if (count.goToFirstRow()) { total = count.getLong(0); } }
      finally { count.close(); }
      await store.applyPlan(core.transform('experienceWrites',
        ['draft'].concat(PendingWordService.fields(draft), [String(total)])));
    });
  }
  async remove(id: string): Promise<void> {
    await this.db().transaction(async (store: DatabaseTransaction) => { await store.applyPlan(core.transform('experienceWrites', ['removeDraft', id])); });
  }
  async complete(draftId: string, meaning: string): Promise<void> {
    const text = core.transform('draftMeaning', [meaning])[0];
    await this.db().transaction(async (store: DatabaseTransaction) => {
      const draft = PendingWordService.read(await store.querySql('SELECT * FROM pending_word WHERE id=?', [draftId]))[0];
      if (!draft) { return; }
      await store.applyPlan(core.transform('experienceWrites', ['define', draft.spelling, text]));
      const word = await store.querySql('SELECT id FROM word WHERE word=? COLLATE NOCASE', [draft.spelling]);
      let wordId = 0;
      try { if (word.goToFirstRow()) { wordId = word.getLong(0); } } finally { word.close(); }
      if (wordId <= 0) { throw new Error('单词未能保存，请重试'); }
      await PendingWordService.resolveSource(store, draft);
      const count = await store.querySql('SELECT COUNT(*),SUM(CASE WHEN word_id=? THEN 1 ELSE 0 END) FROM sentence_memory', [wordId]);
      let total = 0;
      let saved = 0;
      try {
        if (count.goToFirstRow()) { total = count.getLong(0); saved = count.getLong(1); }
      } finally { count.close(); }
      await store.applyPlan(core.transform('experienceWrites', ['complete'].concat(
        PendingWordService.fields(draft), [String(wordId), String(total), String(saved)])));
    });
  }
  static async exportInside(store: DatabaseTransaction, backup: DataExport): Promise<void> {
    backup.pendingWords = PendingWordService.read(await store.querySql('SELECT * FROM pending_word ORDER BY created_at DESC,id DESC'));
  }
  static async restoreInside(store: DatabaseTransaction, backup: DataExport): Promise<void> {
    const fields = ['pending', String(backup.version)];
    if (backup.version >= 5) {
      for (const draft of backup.pendingWords) {
        for (const value of PendingWordService.fields(draft)) { fields.push(value); }
      }
    }
    await store.applyPlan(core.transform('experienceRestore', fields));
  }
}
