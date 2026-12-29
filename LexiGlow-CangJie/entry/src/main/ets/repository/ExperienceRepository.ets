import { BackupEncoder } from '../service/BackupEncoder';
import * as core from 'liblexiglow.so';
import { DatabaseRows } from './DatabaseRows';
import { PracticeAttempt, SentenceMemory, ReadingProgress, SentenceRecallAttempt } from '../model/ExperienceModels';
import { Article } from '../model/ArticleModels';
import { DataExport } from '../model/AppModels';
import { DatabaseManager, DatabaseTransaction } from './DatabaseManager';
import { PendingWordService } from '../service/PendingWordService';

export class ExperienceRepository {
  private database: DatabaseManager;
  constructor(database: DatabaseManager) { this.database = database; }

  async saveAttempt(attempt: PracticeAttempt): Promise<void> {
    const duration = core.transform('attemptDuration', ['word', attempt.id || '', String(attempt.wordId),
      Number.isFinite(attempt.durationMs) ? String(attempt.durationMs) : '', attempt.mode || ''])[0];
    await this.database.transaction(async (store: DatabaseTransaction) => {
      await store.applyPlan(core.transform('experienceWrites', ['attempt', attempt.id, String(attempt.wordId),
        attempt.mode, attempt.correct ? '1' : '0', attempt.hinted ? '1' : '0', duration, String(attempt.recordedAt)]));
    });
  }

  async attempts(wordId: number = 0): Promise<PracticeAttempt[]> {
    const rows = await DatabaseRows.query(this.database.getStore(), wordId > 0 ?
      'SELECT * FROM practice_attempt WHERE word_id=? ORDER BY recorded_at DESC,id DESC LIMIT 100' :
      'SELECT * FROM practice_attempt ORDER BY recorded_at DESC,id DESC LIMIT 1000', wordId > 0 ? [wordId] : []);
    return ExperienceRepository.readAttempts(rows);
  }

  private static readAttempts(rows: DatabaseRows): PracticeAttempt[] {
    const result: PracticeAttempt[] = [];
    try { while (rows.goToNextRow()) {
      const item = new PracticeAttempt(); item.id = rows.getString(0); item.wordId = rows.getLong(1);
      item.mode = rows.getString(2); item.correct = rows.getLong(3) === 1; item.hinted = rows.getLong(4) === 1;
      item.durationMs = rows.getLong(5); item.recordedAt = rows.getLong(6); result.push(item);
    } } finally { rows.close(); }
    return result;
  }

  async sentences(wordId: number = 0): Promise<SentenceMemory[]> {
    const rows = await DatabaseRows.query(this.database.getStore(), wordId > 0 ?
      'SELECT * FROM sentence_memory WHERE word_id=? ORDER BY created_at DESC LIMIT 100' :
      'SELECT * FROM sentence_memory ORDER BY created_at DESC LIMIT 5000', wordId > 0 ? [wordId] : []);
    return ExperienceRepository.readSentences(rows);
  }

  private static readSentences(rows: DatabaseRows): SentenceMemory[] {
    const result: SentenceMemory[] = [];
    try { while (rows.goToNextRow()) {
      const item = new SentenceMemory(); item.id = rows.getString(0); item.wordId = rows.getLong(1);
      item.articleId = rows.getLong(2); item.articleTitle = rows.getString(3); item.paragraphKey = rows.getString(4);
      item.sentence = rows.getString(5); item.note = rows.getString(6); item.createdAt = rows.getLong(7);
      item.targetText = rows.getString(8); item.targetStart = rows.getLong(9); item.recallEnabled = rows.getLong(10) === 1;
      result.push(item);
    } } finally { rows.close(); }
    return result;
  }

  async saveSentence(item: SentenceMemory): Promise<void> {
    const note = core.transform('sentenceNoteText', [item.id || '', String(item.wordId), item.sentence,
      item.note, item.targetText || '', String(item.targetStart)])[0];
    await this.database.transaction(async (store: DatabaseTransaction) => {
      if (item.articleId > 0) {
        const source = await store.querySql('SELECT id FROM article WHERE id=?', [item.articleId]);
        try {
          const origin = core.transform('detachedSource', [String(item.articleId), item.paragraphKey,
            source.goToFirstRow() ? '1' : '0']);
          item.articleId = Number(origin[0]);
          item.paragraphKey = origin[1];
        }
        finally { source.close(); }
      }
      const existing = await store.querySql('SELECT id,target_text,target_start FROM sentence_memory WHERE word_id=? AND article_id=? AND paragraph_key=? AND sentence=?',
        [item.wordId, item.articleId, item.paragraphKey, item.sentence]);
      let existingId = '';
      let target = '';
      let start = -1;
      try {
        if (existing.goToFirstRow()) {
          existingId = existing.getString(0);
          target = existing.getString(1);
          start = existing.getLong(2);
        }
      } finally { existing.close(); }
      if (existingId) {
        await store.applyPlan(core.transform('experienceWrites', ['updateMemory', note, item.targetText,
          String(item.targetStart), item.recallEnabled ? '1' : '0', existingId, target, String(start)]));
        item.id = existingId;
        return;
      }
      const counts = await store.querySql('SELECT COUNT(*),SUM(CASE WHEN word_id=? THEN 1 ELSE 0 END) FROM sentence_memory',
        [item.wordId]);
      let total = 0;
      let saved = 0;
      try {
        if (counts.goToFirstRow()) { total = counts.getLong(0); saved = counts.getLong(1); }
      } finally { counts.close(); }
      await store.applyPlan(core.transform('experienceWrites', ['memory', item.id, String(item.wordId),
        String(item.articleId), item.articleTitle, item.paragraphKey, item.sentence, note, String(item.createdAt),
        item.targetText, String(item.targetStart), item.recallEnabled ? '1' : '0', String(saved), String(total)]));
    });
  }

  async removeSentence(id: string): Promise<void> {
    await this.database.transaction(async (store: DatabaseTransaction) => { await store.applyPlan(core.transform('experienceWrites', ['removeMemory', id])); });
  }

  async recallAttempts(sentenceId: string = ''): Promise<SentenceRecallAttempt[]> {
    const rows = await DatabaseRows.query(this.database.getStore(), sentenceId ?
      'SELECT * FROM sentence_recall_attempt WHERE sentence_id=? ORDER BY recorded_at DESC,id DESC LIMIT 100' :
      'SELECT * FROM sentence_recall_attempt ORDER BY recorded_at DESC,id DESC LIMIT 300000', sentenceId ? [sentenceId] : []);
    return ExperienceRepository.readRecallAttempts(rows);
  }

  private static readRecallAttempts(rows: DatabaseRows): SentenceRecallAttempt[] {
    const result: SentenceRecallAttempt[] = [];
    try { while (rows.goToNextRow()) {
      const item = new SentenceRecallAttempt(); item.id = rows.getString(0); item.sentenceId = rows.getString(1);
      item.correct = rows.getLong(2) === 1; item.hinted = rows.getLong(3) === 1;
      item.durationMs = rows.getLong(4); item.recordedAt = rows.getLong(5); result.push(item);
    } } finally { rows.close(); }
    return result;
  }

  async saveRecallAttempt(attempt: SentenceRecallAttempt, targetText: string = '', targetStart: number = -1): Promise<void> {
    const duration = core.transform('attemptDuration', ['recall', attempt.id || '', attempt.sentenceId || '',
      Number.isFinite(attempt.durationMs) ? String(attempt.durationMs) : '',
      Number.isFinite(attempt.recordedAt) ? String(attempt.recordedAt) : ''])[0];
    await this.database.transaction(async (store: DatabaseTransaction) => {
      const source = await store.querySql('SELECT * FROM sentence_memory WHERE id=?', [attempt.sentenceId]);
      const memories = ExperienceRepository.readSentences(source);
      const sourceItem = memories.length === 1 ? memories[0] : new SentenceMemory();
      await store.applyPlan(core.transform('experienceWrites', ['recall', attempt.id, attempt.sentenceId,
        attempt.correct ? '1' : '0', attempt.hinted ? '1' : '0', duration, String(attempt.recordedAt),
        sourceItem.sentence, sourceItem.targetText || '', String(sourceItem.targetStart), targetText, String(targetStart)]));
    });
  }

  async reading(articleId: number): Promise<ReadingProgress> {
    const rows = await DatabaseRows.query(this.database.getStore(), 'SELECT * FROM reading_progress WHERE article_id=?', [articleId]);
    const progress = new ReadingProgress(); progress.articleId = articleId;
    try { if (rows.goToFirstRow()) {
      progress.paragraphIndex = rows.getLong(1); progress.completed = rows.getLong(2) === 1;
      progress.answers = JSON.parse(rows.getString(3)) as number[]; progress.updatedAt = rows.getLong(4);
    } } finally { rows.close(); }
    return progress;
  }

  async savePosition(articleId: number, paragraphIndex: number): Promise<void> {
    await this.database.transaction(async (store: DatabaseTransaction) => {
      await store.applyPlan(core.transform('experienceWrites', ['position', String(articleId),
        String(paragraphIndex), String(Date.now())]));
    });
  }

  async saveReading(progress: ReadingProgress): Promise<void> {
    core.transform('readingProgress', [String(progress.articleId), String(progress.paragraphIndex),
      String(progress.answers.length)]);
    await this.database.transaction(async (store: DatabaseTransaction) => {
      await store.applyPlan(core.transform('experienceWrites', ['reading', String(progress.articleId),
        String(progress.paragraphIndex), progress.completed ? '1' : '0', JSON.stringify(progress.answers), String(progress.updatedAt)]));
    });
  }

  async exportInto(backup: DataExport, encoder?: BackupEncoder): Promise<void> {
    await this.database.transaction(async (store: DatabaseTransaction) => {
      const practiceAttempts = await store.querySql('SELECT * FROM practice_attempt ORDER BY recorded_at DESC,id DESC');
      if (encoder) { encoder.capture('practiceAttempts', practiceAttempts); }
      else { backup.practiceAttempts = ExperienceRepository.readAttempts(practiceAttempts); }
      backup.sentences = ExperienceRepository.readSentences(await store.querySql('SELECT * FROM sentence_memory ORDER BY created_at DESC'));
      const sentenceRecallAttempts = await store.querySql('SELECT * FROM sentence_recall_attempt ORDER BY recorded_at DESC,id DESC');
      if (encoder) { encoder.capture('sentenceRecallAttempts', sentenceRecallAttempts); }
      else { backup.sentenceRecallAttempts = ExperienceRepository.readRecallAttempts(sentenceRecallAttempts); }
      const articles = await store.querySql('SELECT id,title,body,created_at FROM article ORDER BY id');
      try { while (articles.goToNextRow()) {
        const article = new Article(); article.id = articles.getLong(0); article.title = articles.getString(1);
        article.body = articles.getString(2); article.characterCount = article.body.length; article.createdAt = articles.getLong(3);
        backup.articles.push(article);
      } } finally { articles.close(); }
      const readings = await store.querySql('SELECT * FROM reading_progress ORDER BY article_id');
      try { while (readings.goToNextRow()) {
        const progress = new ReadingProgress(); progress.articleId = readings.getLong(0); progress.paragraphIndex = readings.getLong(1);
        progress.completed = readings.getLong(2) === 1; progress.answers = JSON.parse(readings.getString(3)) as number[];
        progress.updatedAt = readings.getLong(4); backup.readingProgress.push(progress);
      } } finally { readings.close(); }
      await PendingWordService.exportInside(store, backup);
    });
  }

  static async restore(store: DatabaseTransaction, backup: DataExport, idMap: Map<number, number>): Promise<void> {
    for (const step of core.transform('restoreSteps', [String(backup.version)])) {
      if (step === 'pending') {
        await PendingWordService.restoreInside(store, backup);
      } else if (step === 'article') {
        // Article bodies can be large. Do not duplicate the entire reading archive across the bridge.
        for (const article of backup.articles) {
          await store.applyPlan(core.transform('experienceRestore', [step, String(article.id), article.title,
            article.body, String(article.createdAt)]));
        }
      } else if (step === 'attempt') {
        await ExperienceRepository.restoreRows(store, step, backup.practiceAttempts, (item: PracticeAttempt) => {
          const wordId = idMap.get(item.wordId);
          return [item.id, wordId ? String(wordId) : '', item.mode, item.correct ? '1' : '0',
            item.hinted ? '1' : '0', String(item.durationMs), String(item.recordedAt)];
        });
      } else if (step === 'memory') {
        await ExperienceRepository.restoreRows(store, step, backup.sentences, (item: SentenceMemory) => {
          const wordId = idMap.get(item.wordId);
          return [item.id, wordId ? String(wordId) : '', String(item.articleId), item.articleTitle, item.paragraphKey,
            item.sentence, item.note, String(item.createdAt), item.targetText || '',
            String(item.targetStart === undefined ? -1 : item.targetStart), item.recallEnabled === false ? '0' : '1'];
        });
      } else if (step === 'reading') {
        await ExperienceRepository.restoreRows(store, step, backup.readingProgress, (item: ReadingProgress) => {
          return [String(item.articleId), String(item.paragraphIndex), item.completed ? '1' : '0',
            JSON.stringify(item.answers), String(item.updatedAt)];
        });
      } else if (step === 'recall') {
        await ExperienceRepository.restoreRows(store, step, backup.sentenceRecallAttempts, (attempt: SentenceRecallAttempt) => {
          return [attempt.id, attempt.sentenceId, attempt.correct ? '1' : '0', attempt.hinted ? '1' : '0',
            String(attempt.durationMs), String(attempt.recordedAt)];
        });
      } else {
        await store.applyPlan(core.transform('experienceRestore', [step]));
      }
    }
  }

  private static async restoreRows<T>(store: DatabaseTransaction, kind: string, rows: T[],
    encode: (item: T) => string[]): Promise<void> {
    for (let offset = 0; offset < rows.length; offset += 256) {
      const fields = [kind];
      for (const row of rows.slice(offset, offset + 256)) {
        for (const value of encode(row)) { fields.push(value); }
      }
      await store.applyPlan(core.transform('experienceRestore', fields));
    }
  }
}
