import * as core from 'liblexiglow.so';
import { DatabaseRows } from './DatabaseRows';
import { restoreLearningBackup } from './LearningRestore';
import { migrateAdaptiveMetrics, migrateLearningSemantics } from './LearningMigrations';
import { readDay, readPlan, readProgress, readRecord, readWord, wordIdentities, loadIdentities, dictionaryRows, progressFields, planFields, undoFields } from './LearningRows';
import { relationalStore } from '@kit.ArkData';
import { ConfusingWord, GlowRecord, PracticeResult, WordEnrichment, WordRelation, DailyPlan, DaySummary, DictionaryBook, DictionaryCatalog, LearnedDate, LearnedWord, ReviewRecord, ReviewResult,
  DataExport, WordIdentity, MasteredWord, MistakeWord, ReviewUndo, Statistics, StudyItem, StudySession, Word, WordBook, WordProgress } from '../model/AppModels';
import { dateKey, dayStart, shiftedDate, weekStart } from '../utils/TimeUtils';
import { CONFUSING_SEEDS, ENRICHMENT_SEEDS } from '../utils/WordEnrichmentSeeds';
import { DatabaseManager, DatabaseTransaction, DatabaseStatement } from './DatabaseManager';
import { LookupDictionaryPack, LookupDictionaryEntry } from '../model/LookupDictionaryModels';

export class LearningRepository {
  private database: DatabaseManager;

  constructor(database: DatabaseManager) {
    this.database = database;
  }

  private store(): relationalStore.RdbStore {
    return this.database.getStore();
  }

  async scalar(sql: string, args: relationalStore.ValueType[] = []): Promise<number> {
    const rows = await DatabaseRows.query(this.store(), sql, args);
    try {
      return rows.goToFirstRow() ? rows.getDouble(0) : 0;
    } finally {
      rows.close();
    }
  }

  async dictionaryVersion(): Promise<number> {
    return this.scalar("SELECT CAST(value AS INTEGER) FROM app_meta WHERE key='dictionary_version'");
  }

  /** Append query-only identities without changing book membership, progress, or study plans. */
  async importLookupDictionary(pack: LookupDictionaryPack): Promise<void> {
    const source = [String(pack.version), pack.sourceCommit];
    const check = core.transform('lookupImport', ['check'].concat(source));
    await this.database.transaction(async (store: DatabaseTransaction) => {
      const versionRows = await store.querySql(check[0]);
      try { if (versionRows.goToFirstRow() && versionRows.getString(0) === check[1]) { return; } }
      finally { versionRows.close(); }
      await store.applyPlan(core.transform('lookupImport', ['stage'].concat(source)));
      console.info('[LexiGlowStartup] lookup stage created');
      await store.insertRows<LookupDictionaryEntry>('lookup', pack.entries,
        (entry: LookupDictionaryEntry) => [entry.word, entry.meaning, entry.phonetic]);
      console.info('[LexiGlowStartup] lookup stage loaded');
      await store.applyPlan(core.transform('lookupImport', ['update'].concat(source)));
      console.info('[LexiGlowStartup] lookup meanings updated');
      await store.applyPlan(core.transform('lookupImport', ['finish'].concat(source)));
    });
  }

  migrateLearningSemantics(): Promise<void> {
    return migrateLearningSemantics(this.database);
  }

  async importCatalog(catalog: DictionaryCatalog): Promise<void> {
    const versions = [String(await this.dictionaryVersion()), String(catalog.version)];
    const action = core.transform('catalogAction', versions)[0];
    if (action === 'skip') { return; }
    if (action === 'check') {
      const books = await this.getBooks();
      const sizes = [String(books.length)];
      for (const book of books) { sizes.push(book.id, String(book.totalCount)); }
      for (const book of catalog.books) {
        sizes.push(book.id, core.transform('bookCount', book.words.map((word: Word) => word.word))[0]);
      }
      if (core.transform('catalogRepair', sizes)[0] === 'skip') { return; }
    }
    for (const book of catalog.books) {
      await this.insertBook(book);
    }
    await this.database.transaction(async (store: DatabaseTransaction) => {
      await store.applyPlan(core.transform('bookWrites', ['version', String(catalog.version)]));
    });
  }

  async insertBook(book: DictionaryBook): Promise<number> {
    let count = 0;
    await this.database.transaction(async (store: DatabaseTransaction) => {
      await store.applyPlan(core.transform('bookWrites', ['book', book.id, book.name, book.category, book.description]));
      const identities = new Map<string, number>();
      const lastId = await loadIdentities(store, identities);
      const heads = core.transform('bookHeads', book.words.map((word: Word) => word.word));
      const missing: Word[] = [];
      for (let i = 0; i < heads.length; i += 3) {
        if (!identities.has(heads[i + 1])) { missing.push(book.words[Number(heads[i])]); }
      }
      await store.insertRows<Word>('word', missing,
        (word: Word) => [word.word, word.meaning, word.phonetic, word.example, word.translation]);
      if (missing.length > 0) { await loadIdentities(store, identities, lastId); }
      const existing: string[] = [];
      const rows = await dictionaryRows(store, 'members', book.id);
      try {
        while (rows.goToNextRow()) {
          existing.push(String(rows.getLong(0)));
        }
      } finally {
        rows.close();
      }
      const fields = [book.category, String(existing.length)].concat(existing);
      for (let i = 0; i < heads.length; i += 3) {
        const id = identities.get(heads[i + 1]);
        fields.push(id === undefined ? '' : String(id), heads[i], heads[i + 2]);
      }
      const items = core.transform('bookItems', fields);
      const page = [items[0], book.id];
      for (let i = 1; i < items.length; i += 3) {
        page.push(items[i], items[i + 1]);
        if (items[0] === 'override') {
          const word = book.words[Number(items[i + 1])];
          page.push(items[i + 2], word.phonetic, word.meaning, word.example, word.translation);
        }
        if ((i + 2) % 1500 === 0) { await store.insertPage(page); page.length = 2; }
      }
      if (page.length > 2) { await store.insertPage(page); }
      const totals = await dictionaryRows(store, 'count', book.id);
      try {
        count = totals.goToFirstRow() ? totals.getLong(0) : 0;
      } finally {
        totals.close();
      }
    });
    return count;
  }

  private report(fields: string[], transaction?: DatabaseTransaction): Promise<DatabaseRows> {
    const query = new DatabaseStatement(core.transform('reportQuery', fields));
    if (transaction) { return transaction.querySql(query.sql, query.args); }
    return DatabaseRows.query(this.store(), query.sql, query.args);
  }

  async getBooks(): Promise<WordBook[]> {
    const rows = await this.report(['books']);
    const books: WordBook[] = [];
    try {
      while (rows.goToNextRow()) {
        const book = new WordBook();
        book.id = rows.getString('id');
        book.name = rows.getString('name');
        book.category = rows.getString('category');
        book.description = rows.getString('description');
        book.totalCount = rows.getLong('total_count');
        book.learnedCount = rows.getLong('learned_count');
        books.push(book);
      }
    } finally {
      rows.close();
    }
    return books;
  }

  private async selectWords(fields: string[]): Promise<Word[]> {
    const plan = core.transform('wordQuery', fields);
    if (plan.length === 0) { return []; }
    const statement = new DatabaseStatement(plan);
    return this.queryWords(statement.sql, statement.args);
  }

  async queryWords(sql: string, args: relationalStore.ValueType[] = []): Promise<Word[]> {
    const rows = await DatabaseRows.query(this.store(), sql, args);
    const words: Word[] = [];
    try {
      while (rows.goToNextRow()) {
        words.push(readWord(rows));
      }
    } finally {
      rows.close();
    }
    return words;
  }

  // Traverse a single ordered snapshot. Wait for the worker before reading
  // another page and close the cursor on cancellation or conversion failure.
  async scanImportWords(check: () => void,
    consume: (page: Word[], seen: number, total: number) => Promise<void>): Promise<void> {
    check();
    const query = new DatabaseStatement(core.transform('dictionaryRead', ['import', '']));
    const rows = await DatabaseRows.query(this.store(), query.sql, query.args);
    try {
      check();
      let page: Word[] = [];
      let seen = 0;
      let total = 0;
      while (rows.goToNextRow()) {
        if (seen === 0) { total = rows.getLong('dictionary_size'); }
        page.push(readWord(rows));
        seen++;
        if (page.length === 4096) {
          await consume(page, seen, total);
          check();
          page = [];
        }
      }
      if (page.length > 0) { await consume(page, seen, total); }
    } finally { rows.close(); }
  }

  async getWord(id: number): Promise<Word> {
    const words = await this.queryWords('SELECT * FROM word WHERE id=?', [id]);
    if (words.length === 0) {
      throw new Error('这个单词暂时不可用');
    }
    return words[0];
  }

  async getWords(bookId: string, filter: string, query: string, limit: number = 50000): Promise<Word[]> {
    return this.selectWords(['search', bookId, query, String(limit), filter]);
  }

  /** Only the first new-word record establishes a learning date; later reviews never move it. */
  async getLearnedDates(): Promise<LearnedDate[]> {
    const statement = new DatabaseStatement(core.transform('wordQuery', ['dates', '']));
    const rows = await DatabaseRows.query(this.store(), statement.sql, statement.args);
    let grouped: string[] = [];
    let keys: string[] = [];
    try {
      while (rows.goToNextRow()) {
        const time = rows.getDouble(0);
        keys.push(Number.isFinite(time) && time > 0 && time <= 8640000000000000 ? dateKey(time) : '');
        if (keys.length === 16384) {
          grouped = core.transform('learnedGroups', [String(grouped.length / 2)].concat(grouped, keys));
          keys = [];
        }
      }
    } finally { rows.close(); }
    if (keys.length > 0) {
      grouped = core.transform('learnedGroups', [String(grouped.length / 2)].concat(grouped, keys));
    }
    const dates: LearnedDate[] = [];
    for (let i = 0; i < grouped.length; i += 2) {
      const group = new LearnedDate();
      group.date = grouped[i];
      group.count = Number(grouped[i + 1]);
      dates.push(group);
    }
    return dates;
  }

  private learnedDateRange(date: string): number[] {
    if (!/^\d{4}-\d{2}-\d{2}$/.test(date)) {
      return [];
    }
    const year = Number(date.slice(0, 4));
    const month = Number(date.slice(5, 7));
    const day = Number(date.slice(8, 10));
    const parsed = new Date(0);
    parsed.setHours(0, 0, 0, 0);
    // setFullYear also handles years below 100 without Date's 1900 offset.
    parsed.setFullYear(year, month - 1, day);
    if (!Number.isFinite(parsed.getTime()) || parsed.getFullYear() !== year ||
      parsed.getMonth() !== month - 1 || parsed.getDate() !== day || dateKey(parsed.getTime()) !== date) {
      return [];
    }
    const start = dayStart(parsed.getTime());
    const next = new Date(start);
    next.setDate(next.getDate() + 1);
    return [start, next.getTime()];
  }

  async getLearnedWords(date: string, query: string = '', offset: number = 0, limit: number = 50,
    bookId: string = ''): Promise<LearnedWord[]> {
    const fields = ['learned', bookId, query, String(limit), String(offset), date];
    if (date.length > 0) {
      const range = this.learnedDateRange(date);
      for (const time of range) { fields.push(String(time)); }
    }
    const statement = new DatabaseStatement(core.transform('wordQuery', fields));
    const rows = await DatabaseRows.query(this.store(), statement.sql, statement.args);
    const learned: LearnedWord[] = [];
    try {
      while (rows.goToNextRow()) {
        const item = new LearnedWord();
        item.word = readWord(rows);
        const firstLearnedAt = rows.getDouble('first_learned_at');
        item.firstLearnedAt = Number.isFinite(firstLearnedAt) && firstLearnedAt > 0 &&
          firstLearnedAt <= 8640000000000000 ? firstLearnedAt : 0;
        item.strength = rows.getLong('strength');
        learned.push(item);
      }
    } finally {
      rows.close();
    }
    return learned;
  }

  /** The challenge is practice only: sampling leaves all learning and review progress untouched. */
  async getChallengeWords(limit: number = 10, bookId: string = ''): Promise<Word[]> {
    return this.selectWords(['challenge', bookId, String(limit)]);
  }

  async getUnlearned(bookId: string, limit: number): Promise<Word[]> {
    return this.selectWords(['unlearned', bookId, String(limit)]);
  }

  async countUnlearned(bookId: string): Promise<number> {
    const statement = new DatabaseStatement(core.transform('wordQuery', ['available', bookId]));
    return this.scalar(statement.sql, statement.args);
  }

  async getDue(now: number, limit: number, exam: boolean = false, bookId: string = '', buffered: boolean = false): Promise<Word[]> {
    return this.selectWords(['due', bookId, String(limit), String(now), exam ? '1' : '0', buffered ? '1' : '0']);
  }

  async getDailyWord(bookId: string, offset: number): Promise<Word[]> {
    return this.selectWords(['daily', bookId, String(offset)]);
  }

  async getBookWord(bookId: string, wordId: number): Promise<Word> {
    const words = await this.selectWords(['single', bookId, String(wordId)]);
    if (words.length === 0) {
      throw new Error('词书中没有这个单词');
    }
    return words[0];
  }

  private async assertCustomBook(bookId: string): Promise<void> {
    const books = await this.getBooks();
    const book = books.find((item: WordBook) => item.id === bookId);
    if (!book || book.category !== 'custom') {
      throw new Error('只能编辑自己的自定义词书');
    }
  }

  async renameBook(bookId: string, name: string): Promise<void> {
    await this.assertCustomBook(bookId);
    await this.database.transaction(async (store: DatabaseTransaction) => {
      await store.applyPlan(core.transform('bookWrites', ['rename', name, bookId]));
    });
  }

  async updateBookWord(bookId: string, wordId: number, edited: Word): Promise<number> {
    await this.assertCustomBook(bookId);
    await this.getBookWord(bookId, wordId);
    let targetId = wordId;
    await this.database.transaction(async (store: DatabaseTransaction) => {
      const oldRows = await store.querySql('SELECT order_index FROM word_book_item WHERE book_id=? AND word_id=?', [bookId, wordId]);
      let order = 0;
      try {
        if (!oldRows.goToFirstRow()) {
          throw new Error('词条已发生变化，请重新打开');
        }
        order = oldRows.getLong(0);
      } finally {
        oldRows.close();
      }
      const values = [edited.word, edited.phonetic, edited.meaning, edited.example, edited.translation];
      const insert = core.transform('bookWrites', ['identity'].concat(values));
      await store.applyPlan(insert);
      const identity = insert[2];
      const rows = await store.querySql('SELECT id FROM word WHERE word=? COLLATE NOCASE', [identity]);
      try {
        if (!rows.goToFirstRow()) {
          throw new Error('词条保存失败');
        }
        targetId = rows.getLong(0);
      } finally {
        rows.close();
      }
      let duplicate = false;
      if (targetId !== wordId) {
        const conflict = await store.querySql('SELECT 1 FROM word_book_item WHERE book_id=? AND word_id=?',
          [bookId, targetId]);
        try { duplicate = conflict.goToFirstRow(); }
        finally { conflict.close(); }
      }
      await store.applyPlan(core.transform('bookWrites', ['edit', bookId, String(wordId),
        String(targetId), String(order), duplicate ? '1' : '0'].concat(values)));
    });
    return targetId;
  }

  async countDue(now: number): Promise<number> {
    const query = new DatabaseStatement(core.transform('reportQuery', ['due', String(now)]));
    return this.scalar(query.sql, query.args);
  }

  async getProgress(id: number): Promise<WordProgress> {
    const rows = await DatabaseRows.query(this.store(), 'SELECT * FROM word_progress WHERE word_id=?', [id]);
    try {
      if (rows.goToFirstRow()) {
        return readProgress(rows);
      }
    } finally {
      rows.close();
    }
    const progress = new WordProgress();
    progress.wordId = id;
    return progress;
  }

  async setFlag(id: number, favorite: boolean, value: boolean): Promise<void> {
    await this.getWord(id);
    await this.database.transaction(async (store: DatabaseTransaction) => {
      await store.applyPlan(core.transform('flagWrites', [String(id), favorite ? 'favorite' : 'new', value ? '1' : '0']));
    });
  }

  async getSessionHistory(ids: string[]): Promise<ReviewRecord[]> {
    const records: ReviewRecord[] = [];
    for (let start = 0; start < ids.length; start += 250) {
      const rows = await this.report(['sessionHistory'].concat(ids.slice(start, start + 250)));
      try {
        while (rows.goToNextRow()) { records.push(readRecord(rows)); }
      } finally { rows.close(); }
    }
    return records;
  }

  async getHistory(id: number): Promise<ReviewRecord[]> {
    const rows = await this.report(['history', String(id)]);
    const records: ReviewRecord[] = [];
    try {
      while (rows.goToNextRow()) {
        records.push(readRecord(rows));
      }
    } finally {
      rows.close();
    }
    return records;
  }

  async getPlan(date: string): Promise<DailyPlan | undefined> {
    const rows = await DatabaseRows.query(this.store(), 'SELECT * FROM daily_plan WHERE date=?', [date]);
    try {
      return rows.goToFirstRow() ? readPlan(rows) : undefined;
    } finally {
      rows.close();
    }
  }

  async savePlan(plan: DailyPlan): Promise<void> {
    await this.database.transaction(async (store: DatabaseTransaction) => {
      await store.applyPlan(core.transform('saveLearningPlan', planFields(plan)));
    });
  }

  async loadSession(): Promise<StudySession> {
    const rows = await DatabaseRows.query(this.store(), 'SELECT payload FROM study_session WHERE id=1');
    let payload: string;
    try {
      if (!rows.goToFirstRow()) { return new StudySession(); }
      payload = rows.getString(0);
    } finally {
      rows.close();
    }
    try {
      const session = JSON.parse(payload) as StudySession;
      if (Array.isArray(session.items) && Number.isInteger(session.index) && session.index >= 0 &&
        session.index <= session.items.length && session.items.length <= 250 &&
        Number.isInteger(session.completed) && session.completed === session.index &&
        Number.isFinite(session.startedAt) && typeof session.mode === 'string' &&
        session.items.every((item: StudyItem) => item !== null && typeof item === 'object' &&
          item.word !== null && typeof item.word === 'object' && Number.isInteger(item.word.id) &&
          item.word.id > 0 && typeof item.word.word === 'string' && typeof item.word.phonetic === 'string' &&
          typeof item.word.meaning === 'string' && typeof item.word.example === 'string' &&
          typeof item.word.translation === 'string' && ['new', 'review'].indexOf(item.type) >= 0)) {
        return session;
      }
    } catch (_) {
      // Only an invalid payload is recoverable. A failed database read must reach the caller.
    }
    return new StudySession();
  }

  async saveSession(session: StudySession): Promise<void> {
    await this.database.transaction(async (store: DatabaseTransaction) => {
      await store.applyPlan(core.transform('sessionWrites', [JSON.stringify(session)]));
    });
  }

  /** Answer and resume cursor are one durable unit, preventing repeats after an interrupted save. */
  async record(previous: WordProgress, next: WordProgress, result: ReviewResult,
    responseMs: number, session: StudySession, now: number, extraNewGoal: number = 25): Promise<void> {
    const date = dateKey(now);
    const response = Number.isFinite(responseMs) ? Math.trunc(responseMs) : 0;
    const fields = progressFields(next);
    fields.push(String(previous.reviewCount), String(previous.level), String(previous.strength), String(result),
      String(Math.max(Number.MIN_SAFE_INTEGER, Math.min(Number.MAX_SAFE_INTEGER, response))), String(now), date);
    await this.database.transaction(async (store: DatabaseTransaction) => {
      const undo = new ReviewUndo();
      undo.wordId = next.wordId; undo.date = date; undo.glowDate = shiftedDate(now, -1);
      const oldProgress = await store.querySql('SELECT * FROM word_progress WHERE word_id=?', [next.wordId]);
      try { if (oldProgress.goToFirstRow()) { undo.progress = readProgress(oldProgress); } }
      finally { oldProgress.close(); }
      const oldPlan = await store.querySql('SELECT * FROM daily_plan WHERE date=?', [date]);
      try { if (oldPlan.goToFirstRow()) { undo.plan = readPlan(oldPlan); } }
      finally { oldPlan.close(); }
      const oldDay = await store.querySql('SELECT * FROM daily_summary WHERE date=?', [date]);
      try { if (oldDay.goToFirstRow()) { undo.day = readDay(oldDay); } }
      finally { oldDay.close(); }
      const oldMastered = await store.querySql('SELECT 1 FROM mastered_word WHERE word_id=?', [next.wordId]);
      try { undo.mastered = oldMastered.goToFirstRow(); } finally { oldMastered.close(); }
      const oldGlow = await store.querySql('SELECT * FROM daily_glow WHERE date=?', [undo.glowDate]);
      try {
        if (oldGlow.goToFirstRow()) {
          const glow = new GlowRecord(); glow.date = oldGlow.getString(0);
          glow.earnedOn = oldGlow.getString(1); glow.reason = oldGlow.getString(2); undo.glow = glow;
        }
      } finally { oldGlow.close(); }
      const oldSession = await store.querySql('SELECT payload FROM study_session WHERE id=1');
      try {
        undo.sessionExists = oldSession.goToFirstRow();
        if (undo.sessionExists) { undo.session = JSON.parse(oldSession.getString(0)) as StudySession; }
        else {
          undo.session = JSON.parse(JSON.stringify(session)) as StudySession;
          undo.session.index = Math.max(0, session.index - 1); undo.session.completed = undo.session.index;
        }
      } finally { oldSession.close(); }
      await store.applyPlan(core.transform('recordWrites', fields));
      const inserted = await store.querySql('SELECT last_insert_rowid()');
      try { undo.recordId = inserted.goToFirstRow() ? inserted.getLong(0) : 0; }
      finally { inserted.close(); }
      fields.push(undo.glowDate, String(extraNewGoal));
      await store.applyPlan(core.transform('summaryWrites', fields));
      await store.applyPlan(core.transform('sessionWrites', [JSON.stringify(session), JSON.stringify(undo)]));
    });
  }

  async clearUndo(): Promise<void> {
    await this.database.transaction(async (store: DatabaseTransaction) => { await store.applyPlan(core.transform('experienceWrites', ['clearUndo'])); });
  }

  async undoLast(): Promise<StudySession | undefined> {
    let restored: StudySession | undefined = undefined;
    await this.database.transaction(async (store: DatabaseTransaction) => {
      const rows = await store.querySql('SELECT payload FROM review_undo WHERE id=1');
      let undo: ReviewUndo;
      try {
        if (!rows.goToFirstRow()) { return; }
        undo = JSON.parse(rows.getString(0)) as ReviewUndo;
      } finally { rows.close(); }
      await store.applyPlan(core.transform('undoWrites', undoFields(undo)));
      restored = undo.session;
    });
    return restored;
  }

  async getMistakes(offset: number = 0, limit: number = 50): Promise<MistakeWord[]> {
    const rows = await this.report(['mistakes', String(limit), String(offset)]);
    const result: MistakeWord[] = [];
    try {
      while (rows.goToNextRow()) {
        const item = new MistakeWord(); item.word = readWord(rows);
        item.wrongCount = rows.getLong('wrong_count');
        item.lastReviewAt = rows.getLong('last_review_at');
        item.strength = rows.getLong('strength'); result.push(item);
      }
    } finally { rows.close(); }
    return result;
  }

  async getDays(since: string = ''): Promise<DaySummary[]> {
    const rows = await this.report(['days', since]);
    const days: DaySummary[] = [];
    try {
      while (rows.goToNextRow()) {
        days.push(readDay(rows));
      }
    } finally {
      rows.close();
    }
    return days;
  }

  async getStatistics(now: number): Promise<Statistics> {
    const stats = new Statistics();
    const start = weekStart(now);
    const rows = await this.report(['analytics', dateKey(now), dateKey(start), String(start), String(now)]);
    try {
      while (rows.goToNextRow()) {
        const section = rows.getLong(0);
        if (section === 0) {
          stats.totalLearned = rows.getLong(2);
          stats.mastered = rows.getLong(3);
          stats.weekMastered = rows.getLong(4);
          for (let i = 0; i < stats.strengthCounts.length; i++) { stats.strengthCounts[i] = rows.getLong(i + 5); }
          stats.successRate = rows.getLong(9);
          stats.streak = rows.getLong(10);
        } else if (section === 1) {
          const day = new DaySummary();
          day.date = rows.getString(1);
          day.newCount = rows.getLong(2);
          day.reviewCount = rows.getLong(3);
          day.knownCount = rows.getLong(4);
          day.totalCount = rows.getLong(5);
          day.durationMs = rows.getLong(6);
          day.glowing = rows.getLong(7) !== 0;
          stats.days.push(day);
        } else { stats.glowDays.push(rows.getString(1)); }
      }
    } finally { rows.close(); }
    return stats;
  }

  async backupBookWords(bookId: string): Promise<Word[]> {
    return this.selectWords(['backup', bookId]);
  }

  backupNonBuiltinWords(): Promise<Word[]> {
    const query = new DatabaseStatement(core.transform('reportQuery', ['extraWords']));
    return this.queryWords(query.sql, query.args);
  }

  async allWords(): Promise<Word[]> {
    const rows = await this.report(['words']);
    const words: Word[] = [];
    try { while (rows.goToNextRow()) { words.push(readWord(rows)); } }
    finally { rows.close(); }
    return words;
  }

  async allMasteredWords(): Promise<MasteredWord[]> {
    const rows = await this.report(['mastered']);
    const result: MasteredWord[] = [];
    try {
      while (rows.goToNextRow()) {
        const item = new MasteredWord();
        item.wordId = rows.getLong(0); item.firstMasteredAt = rows.getLong(1); result.push(item);
      }
    } finally { rows.close(); }
    return result;
  }

  restoreBackup(backup: DataExport): Promise<number> {
    return restoreLearningBackup(this.database, backup);
  }

  async allProgress(): Promise<WordProgress[]> {
    const rows = await this.report(['progress']);
    const progress: WordProgress[] = [];
    try {
      while (rows.goToNextRow()) {
        progress.push(readProgress(rows));
      }
    } finally {
      rows.close();
    }
    return progress;
  }

  async backupDictionary(backup: DataExport): Promise<void> {
    const fields = ['backupDictionary'];
    for (const item of backup.session.items) { fields.push(String(item.word.id)); }
    const rows = await this.report(fields);
    try {
      while (rows.goToNextRow()) {
        const identity = new WordIdentity();
        identity.id = rows.getLong('id');
        identity.word = rows.getString('word');
        backup.wordIdentities.push(identity);
        if (rows.getLong('include_body') === 1) { backup.words.push(readWord(rows)); }
      }
    } finally { rows.close(); }
  }

  backupRecords(): Promise<DatabaseRows> { return this.report(['records']); }

  async allRecords(): Promise<ReviewRecord[]> {
    const rows = await this.report(['records']);
    const records: ReviewRecord[] = [];
    try {
      while (rows.goToNextRow()) {
        records.push(readRecord(rows));
      }
    } finally {
      rows.close();
    }
    return records;
  }

  async allPlans(): Promise<DailyPlan[]> {
    const rows = await this.report(['plans']);
    const plans: DailyPlan[] = [];
    try {
      while (rows.goToNextRow()) {
        plans.push(readPlan(rows));
      }
    } finally {
      rows.close();
    }
    return plans;
  }
  migrateAdaptiveMetrics(): Promise<void> {
    return migrateAdaptiveMetrics(this.database);
  }

  async importEnrichmentSeeds(): Promise<void> {
    await this.database.transaction(async (store: DatabaseTransaction) => {
      const versionRows = await store.querySql("SELECT key,value FROM app_meta WHERE key IN('dictionary_version','lexical_enrichment_version')");
      let dictionaryVersion = '0';
      let enrichmentVersion = '';
      try {
        while (versionRows.goToNextRow()) {
          if (versionRows.getString(0) === 'dictionary_version') {
            dictionaryVersion = versionRows.getString(1);
          } else {
            enrichmentVersion = versionRows.getString(1);
          }
        }
      } finally {
        versionRows.close();
      }
      const versions = [dictionaryVersion, enrichmentVersion];
      if (core.transform('enrichmentWrites', versions).length === 0) { return; }
      const identities = await wordIdentities(store);
      const fields = versions.concat([String(ENRICHMENT_SEEDS.length)]);
      for (const seed of ENRICHMENT_SEEDS) {
        const id = identities.get(seed.word);
        fields.push(id === undefined ? '' : String(id), JSON.stringify(seed.coreMeanings),
          JSON.stringify(seed.collocations), seed.root, seed.prefix, seed.suffix, seed.analysis, JSON.stringify(seed.family));
      }
      for (const seed of CONFUSING_SEEDS) {
        const first = identities.get(seed.first);
        const second = identities.get(seed.second);
        fields.push(first === undefined ? '' : String(first), second === undefined ? '' : String(second), seed.note);
      }
      await store.applyPlan(core.transform('enrichmentWrites', fields));
    });
  }

  async findWordBySpelling(spelling: string): Promise<Word | undefined> {
    const words = await this.queryWords('SELECT * FROM word WHERE word=? COLLATE NOCASE LIMIT 1', [spelling.trim()]);
    return words.length > 0 ? words[0] : undefined;
  }

  async getWordEnrichment(wordId: number): Promise<WordEnrichment> {
    const enrichment = new WordEnrichment();
    const rows = await DatabaseRows.query(this.store(), 'SELECT core_meanings,collocations FROM word_enrichment WHERE word_id=?', [wordId]);
    try {
      if (rows.goToFirstRow()) {
        enrichment.coreMeanings = JSON.parse(rows.getString(0)) as string[];
        enrichment.collocations = JSON.parse(rows.getString(1)) as string[];
      }
    } finally {
      rows.close();
    }
    let family: string[] = [];
    const etymology = await DatabaseRows.query(this.store(), 'SELECT root,prefix,suffix,analysis,family_words FROM word_etymology WHERE word_id=?', [wordId]);
    try {
      if (etymology.goToFirstRow()) {
        enrichment.root = etymology.getString(0);
        enrichment.prefix = etymology.getString(1);
        enrichment.suffix = etymology.getString(2);
        enrichment.analysis = etymology.getString(3);
        family = JSON.parse(etymology.getString(4)) as string[];
      }
    } finally {
      etymology.close();
    }
    for (const spelling of family) {
      const word = await this.findWordBySpelling(spelling);
      if (word && word.id !== wordId) {
        const relation = new WordRelation();
        relation.word = word;
        const progress = await this.getProgress(word.id);
        relation.strength = progress.strength;
        relation.learned = progress.reviewCount > 0;
        enrichment.familyWords.push(relation);
      }
    }
    const pairs = await DatabaseRows.query(this.store(), 'SELECT paired_word_id,distinction_note FROM confusing_words WHERE word_id=? ORDER BY paired_word_id', [wordId]);
    const pairedIds: number[] = [];
    const notes: string[] = [];
    try {
      while (pairs.goToNextRow()) {
        pairedIds.push(pairs.getLong(0));
        notes.push(pairs.getString(1));
      }
    } finally {
      pairs.close();
    }
    for (let index = 0; index < pairedIds.length; index++) {
      const pair = new ConfusingWord();
      pair.word = await this.getWord(pairedIds[index]);
      pair.note = notes[index];
      enrichment.confusingWords.push(pair);
    }
    return enrichment;
  }

  async getNightWords(now: number, limit: number = 5, bookId: string = ''): Promise<Word[]> {
    const today = dayStart(now);
    const tomorrow = new Date(today);
    tomorrow.setDate(tomorrow.getDate() + 1);
    return this.selectWords(['night', bookId, String(limit), String(today), String(tomorrow.getTime())]);
  }

  async getAudioWords(now: number, limit: number = 30, bookId: string = ''): Promise<Word[]> {
    return this.selectWords(['audio', bookId, String(limit), String(now)]);
  }

  async getSpellingWords(limit: number = 5, bookId: string = ''): Promise<Word[]> {
    return this.selectWords(['spelling', bookId, String(limit)]);
  }

  async getConstellationWords(limit: number = 120): Promise<LearnedWord[]> {
    const rows = await this.report(['constellation', String(limit)]);
    const words: LearnedWord[] = [];
    try {
      while (rows.goToNextRow()) {
        const item = new LearnedWord();
        item.word = readWord(rows);
        item.strength = rows.getLong('strength');
        item.nextReviewAt = rows.getLong('next_review_at');
        item.familyKey = rows.getString('family_key');
        item.firstLearnedAt = rows.getLong('first_learned_at');
        words.push(item);
      }
    } finally {
      rows.close();
    }
    return words;
  }

  async savePracticeResult(mode: string, correct: number, total: number, durationMs: number,
    now: number): Promise<PracticeResult> {
    if (!Number.isFinite(durationMs)) { throw new Error('练习结果格式不正确'); }
    const duration = core.transform('practiceDuration', [mode, String(correct), String(total), String(durationMs)]);
    const result = new PracticeResult();
    result.mode = mode;
    result.correct = correct;
    result.total = total;
    result.durationMs = Number(duration[0]);
    result.completedAt = now;
    await this.database.transaction(async (store: DatabaseTransaction) => {
      await store.applyPlan(core.transform('experienceWrites', ['practice', mode, String(correct), String(total),
        String(result.durationMs), String(now)]));
      const rows = await store.querySql('SELECT last_insert_rowid()');
      try {
        result.id = rows.goToFirstRow() ? rows.getLong(0) : 0;
      } finally {
        rows.close();
      }
    });
    return result;
  }

  async getPracticeResults(limit: number = 10): Promise<PracticeResult[]> {
    const rows = await this.report(['practice', String(limit)]);
    const results: PracticeResult[] = [];
    try {
      while (rows.goToNextRow()) {
        const result = new PracticeResult();
        result.id = rows.getLong('id');
        result.mode = rows.getString('mode');
        result.correct = rows.getLong('correct_count');
        result.total = rows.getLong('total_count');
        result.durationMs = rows.getLong('duration_ms');
        result.completedAt = rows.getLong('practiced_at');
        results.push(result);
      }
    } finally {
      rows.close();
    }
    return results;
  }

  async getGlowRecords(): Promise<GlowRecord[]> {
    const rows = await this.report(['glow']);
    const records: GlowRecord[] = [];
    try {
      while (rows.goToNextRow()) {
        const record = new GlowRecord();
        record.date = rows.getString('date');
        record.earnedOn = rows.getString('earned_on');
        record.reason = rows.getString('reason');
        records.push(record);
      }
    } finally {
      rows.close();
    }
    return records;
  }
}
