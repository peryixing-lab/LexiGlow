import { DatabaseRows } from './DatabaseRows';
import { restoreLearningBackup } from './LearningRestore';
import { migrateAdaptiveMetrics, migrateLearningSemantics } from './LearningMigrations';
import { readDay, readPlan, readProgress, readRecord, readWord, wordIdentities, writeSession } from './LearningRows';
import { relationalStore } from '@kit.ArkData';
import { ConfusingWord, GlowRecord, PracticeResult, WordEnrichment, WordRelation, DailyPlan, DaySummary, DictionaryBook, DictionaryCatalog, LearnedDate, LearnedWord, ReviewRecord, ReviewResult,
  DataExport, MasteredWord, MistakeWord, ReviewUndo, Statistics, StudyItem, StudySession, Word, WordBook, WordProgress } from '../model/AppModels';
import { dateKey, dayStart, shiftedDate, weekStart } from '../utils/TimeUtils';
import { CONFUSING_SEEDS, ENRICHMENT_SEEDS } from '../utils/WordEnrichmentSeeds';
import { DatabaseManager, DatabaseTransaction } from './DatabaseManager';
import { LookupDictionaryPack } from '../model/LookupDictionaryModels';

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
    const marker = `${pack.version}_${pack.sourceCommit}`;
    await this.database.transaction(async (store: DatabaseTransaction) => {
      const versionRows = await store.querySql("SELECT value FROM app_meta WHERE key='lookup_dictionary_version'");
      try { if (versionRows.goToFirstRow() && versionRows.getString(0) === marker) { return; } }
      finally { versionRows.close(); }
      await store.executeSql('DROP TABLE IF EXISTS temp.lookup_import_stage');
      await store.executeSql('CREATE TEMP TABLE lookup_import_stage(word TEXT PRIMARY KEY COLLATE NOCASE,phonetic TEXT NOT NULL,meaning TEXT NOT NULL)');
      console.info('[LexiGlowStartup] lookup stage created');
      let pending: relationalStore.ValuesBucket[] = [];
      for (const entry of pack.entries) {
        pending.push({ word: entry.word, phonetic: entry.phonetic, meaning: entry.meaning });
        if (pending.length === 500) { await store.batchInsert('lookup_import_stage', pending); pending = []; }
      }
      if (pending.length > 0) { await store.batchInsert('lookup_import_stage', pending); }
      console.info('[LexiGlowStartup] lookup stage loaded');
      // Upgrade only bundled book definitions, leaving custom-only entries and book overrides intact.
      // Drive the update by one ID set. Two independent IN sets make SQLite probe their Cartesian product.
      await store.executeSql("UPDATE word SET meaning=(SELECT s.meaning FROM lookup_import_stage s WHERE s.word=word.word COLLATE NOCASE) WHERE EXISTS(SELECT 1 FROM lookup_import_stage s WHERE s.word=word.word COLLATE NOCASE) AND id IN(SELECT i.word_id FROM word_book_item i JOIN word_book b ON i.book_id=b.id WHERE b.category<>'custom')");
      console.info('[LexiGlowStartup] lookup meanings updated');
      await store.executeSql("INSERT INTO word(word,phonetic,meaning,example,translation) SELECT s.word,s.phonetic,s.meaning,'','' FROM lookup_import_stage s WHERE NOT EXISTS(SELECT 1 FROM word w WHERE w.word=s.word COLLATE NOCASE) ORDER BY s.word");
      await store.executeSql('DROP TABLE lookup_import_stage');
      await store.executeSql('INSERT OR REPLACE INTO app_meta(key,value) VALUES(?,?)', ['lookup_dictionary_version', marker]);
    });
  }

  migrateLearningSemantics(): Promise<void> {
    return migrateLearningSemantics(this.database);
  }

  async importCatalog(catalog: DictionaryCatalog): Promise<void> {
    const storedVersion = await this.dictionaryVersion();
    if (storedVersion > catalog.version) {
      return;
    }
    if (storedVersion === catalog.version) {
      const books = await this.getBooks();
      const needsRepair = catalog.books.some((book: DictionaryBook) => {
        const saved = books.find((item: WordBook) => item.id === book.id);
        const unique = new Set<string>();
        for (const word of book.words) {
          unique.add(word.word.trim().toLowerCase());
        }
        return !saved || saved.totalCount !== unique.size;
      });
      if (!needsRepair) {
        return;
      }
    }
    for (const book of catalog.books) {
      await this.insertBook(book);
    }
    await this.database.transaction(async (store: DatabaseTransaction) => {
      await store.executeSql('INSERT OR REPLACE INTO app_meta(key,value) VALUES(?,?)',
        ['dictionary_version', `${catalog.version}`]);
    });
  }

  async insertBook(book: DictionaryBook): Promise<number> {
    let count = 0;
    await this.database.transaction(async (store: DatabaseTransaction) => {
      await store.executeSql('INSERT INTO word_book(id,name,category,description) VALUES(?,?,?,?) ON CONFLICT(id) DO UPDATE SET name=excluded.name, category=excluded.category, description=excluded.description',
        [book.id, book.name, book.category, book.description]);
      let identities = await wordIdentities(store);
      const pending = new Set<string>();
      let wordBatch: relationalStore.ValuesBucket[] = [];
      for (const word of book.words) {
        const identity = word.word.trim().toLowerCase();
        if (!identities.has(identity) && !pending.has(identity)) {
          const values: relationalStore.ValuesBucket = {
            word: identity, phonetic: word.phonetic, meaning: word.meaning,
            example: word.example, translation: word.translation
          };
          pending.add(identity);
          wordBatch.push(values);
          if (wordBatch.length === 500) {
            await store.batchInsert('word', wordBatch);
            wordBatch = [];
          }
        }
      }
      if (wordBatch.length > 0) {
        await store.batchInsert('word', wordBatch);
      }
      identities = await wordIdentities(store);
      const existing = new Set<number>();
      const rows = await store.querySql('SELECT word_id FROM word_book_item WHERE book_id=?', [book.id]);
      try {
        while (rows.goToNextRow()) {
          existing.add(rows.getLong(0));
        }
      } finally {
        rows.close();
      }
      let itemBatch: relationalStore.ValuesBucket[] = [];
      let index = 0;
      for (const word of book.words) {
        const id = identities.get(word.word.trim().toLowerCase());
        if (id !== undefined && !existing.has(id)) {
          const item: relationalStore.ValuesBucket = { book_id: book.id, word_id: id, order_index: index };
          if (book.category === 'custom') {
            item.override_word = word.word.trim();
            item.override_phonetic = word.phonetic;
            item.override_meaning = word.meaning;
            item.override_example = word.example;
            item.override_translation = word.translation;
          }
          itemBatch.push(item);
          existing.add(id);
          if (itemBatch.length === 500) {
            await store.batchInsert('word_book_item', itemBatch);
            itemBatch = [];
          }
        }
        index += 1;
      }
      if (itemBatch.length > 0) {
        await store.batchInsert('word_book_item', itemBatch);
      }
      const totals = await store.querySql('SELECT COUNT(*) FROM word_book_item WHERE book_id=?', [book.id]);
      try {
        count = totals.goToFirstRow() ? totals.getLong(0) : 0;
      } finally {
        totals.close();
      }
    });
    return count;
  }

  async getBooks(): Promise<WordBook[]> {
    const rows = await DatabaseRows.query(this.store(), 'SELECT b.*, COUNT(i.word_id) AS total_count, SUM(CASE WHEN p.review_count>0 THEN 1 ELSE 0 END) AS learned_count FROM word_book b LEFT JOIN word_book_item i ON b.id=i.book_id LEFT JOIN word_progress p ON i.word_id=p.word_id GROUP BY b.id ORDER BY b.rowid');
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

  private scopedWordColumns(): string {
    return "w.id,COALESCE(i.override_word,w.word) AS word,COALESCE(i.override_phonetic,w.phonetic) AS phonetic,COALESCE(i.override_meaning,w.meaning) AS meaning,COALESCE(i.override_example,w.example) AS example,COALESCE(i.override_translation,w.translation) AS translation,COALESCE(i.book_id,'') AS source_book_id";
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

  async getWord(id: number): Promise<Word> {
    const words = await this.queryWords('SELECT * FROM word WHERE id=?', [id]);
    if (words.length === 0) {
      throw new Error('这个单词暂时不可用');
    }
    return words[0];
  }

  async getWords(bookId: string, filter: string, query: string, limit: number = 50000): Promise<Word[]> {
    const args: relationalStore.ValueType[] = [];
    let sql = bookId.length > 0 ? `SELECT ${this.scopedWordColumns()} FROM word w JOIN word_book_item i ON w.id=i.word_id LEFT JOIN word_progress p ON w.id=p.word_id WHERE i.book_id=?` :
      'SELECT w.* FROM word w LEFT JOIN word_progress p ON w.id=p.word_id WHERE 1=1';
    if (bookId.length > 0) {
      args.push(bookId);
    }
    if (filter === 'favorites') {
      sql += ' AND p.favorite=1';
    } else if (filter === 'new') {
      sql += ' AND p.is_new_word=1';
    }
    if (query.trim().length > 0) {
      const needle = query.trim().replace(/\\/g, '\\\\').replace(/%/g, '\\%').replace(/_/g, '\\_');
      sql += bookId.length > 0 ? " AND (COALESCE(i.override_word,w.word) LIKE ? ESCAPE '\\' OR COALESCE(i.override_meaning,w.meaning) LIKE ? ESCAPE '\\')" :
        " AND (w.word LIKE ? ESCAPE '\\' OR w.meaning LIKE ? ESCAPE '\\')";
      args.push(`${needle}%`);
      args.push(`%${needle}%`);
    }
    sql += ' ORDER BY w.word COLLATE NOCASE,w.id LIMIT ?';
    args.push(Math.max(1, Math.min(50000, limit)));
    return this.queryWords(sql, args);
  }

  private learnedHistoryJoin(): string {
    return "LEFT JOIN (SELECT word_id,MIN(review_at) AS first_learned_at FROM review_record WHERE item_type='new' GROUP BY word_id) f ON w.id=f.word_id";
  }

  /** Only the first new-word record establishes a learning date; later reviews never move it. */
  async getLearnedDates(): Promise<LearnedDate[]> {
    const rows = await DatabaseRows.query(this.store(), `SELECT COALESCE(f.first_learned_at,0) AS first_learned_at FROM word w JOIN word_progress p ON w.id=p.word_id ${this.learnedHistoryJoin()} WHERE p.review_count>0`);
    const grouped = new Map<string, number>();
    try {
      while (rows.goToNextRow()) {
        const firstLearnedAt = rows.getDouble(0);
        const validTimestamp = Number.isFinite(firstLearnedAt) && firstLearnedAt > 0 &&
          firstLearnedAt <= 8640000000000000;
        const key = validTimestamp ? dateKey(firstLearnedAt) : '';
        grouped.set(key, (grouped.get(key) || 0) + 1);
      }
    } finally {
      rows.close();
    }
    const dates: LearnedDate[] = [];
    for (const key of grouped.keys()) {
      const group = new LearnedDate();
      group.date = key;
      group.count = grouped.get(key) || 0;
      dates.push(group);
    }
    dates.sort((left: LearnedDate, right: LearnedDate) => {
      if (left.date === right.date) {
        return 0;
      }
      if (left.date.length === 0) {
        return 1;
      }
      if (right.date.length === 0) {
        return -1;
      }
      return left.date > right.date ? -1 : 1;
    });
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
    const args: relationalStore.ValueType[] = [bookId];
    let sql = `SELECT ${this.scopedWordColumns()},CASE WHEN f.first_learned_at>0 AND f.first_learned_at<=8640000000000000 THEN f.first_learned_at ELSE 0 END AS first_learned_at,p.strength FROM word w JOIN word_progress p ON w.id=p.word_id LEFT JOIN word_book_item i ON w.id=i.word_id AND i.book_id=? ${this.learnedHistoryJoin()} WHERE p.review_count>0`;
    if (date.length === 0) {
      sql += ' AND (f.first_learned_at IS NULL OR f.first_learned_at<=0 OR f.first_learned_at>8640000000000000)';
    } else {
      const range = this.learnedDateRange(date);
      if (range.length === 0) {
        throw new Error('请选择有效的学习日期');
      }
      sql += ' AND f.first_learned_at>0 AND f.first_learned_at<=8640000000000000 AND f.first_learned_at>=? AND f.first_learned_at<?';
      args.push(range[0]);
      args.push(range[1]);
    }
    if (query.trim().length > 0) {
      const needle = query.trim().replace(/\\/g, '\\\\').replace(/%/g, '\\%').replace(/_/g, '\\_');
      sql += " AND (COALESCE(i.override_word,w.word) LIKE ? ESCAPE '\\' OR COALESCE(i.override_meaning,w.meaning) LIKE ? ESCAPE '\\')";
      args.push(`${needle}%`);
      args.push(`%${needle}%`);
    }
    const pageSize = Math.max(1, Math.min(100, Math.floor(Number.isFinite(limit) ? limit : 50)));
    const pageOffset = Math.max(0, Math.min(Number.MAX_SAFE_INTEGER,
      Math.floor(Number.isFinite(offset) ? offset : 0)));
    sql += ' ORDER BY first_learned_at DESC,w.id DESC LIMIT ? OFFSET ?';
    args.push(pageSize);
    args.push(pageOffset);
    const rows = await DatabaseRows.query(this.store(), sql, args);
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
    const count = Math.max(1, Math.min(1000, Math.floor(Number.isFinite(limit) ? limit : 10)));
    return this.queryWords(`SELECT ${this.scopedWordColumns()} FROM word w JOIN word_progress p ON w.id=p.word_id LEFT JOIN word_book_item i ON w.id=i.word_id AND i.book_id=? WHERE p.review_count>0 AND LENGTH(TRIM(COALESCE(i.override_meaning,w.meaning)))>0 ORDER BY RANDOM() LIMIT ?`,
      [bookId, count]);
  }

  async getUnlearned(bookId: string, limit: number): Promise<Word[]> {
    if (limit <= 0) {
      return [];
    }
    return this.queryWords(`SELECT ${this.scopedWordColumns()} FROM word w LEFT JOIN word_progress p ON w.id=p.word_id LEFT JOIN word_book_item i ON w.id=i.word_id AND i.book_id=? WHERE COALESCE(p.review_count,0)=0 AND (p.is_new_word=1 OR i.word_id IS NOT NULL) ORDER BY COALESCE(p.is_new_word,0) DESC,COALESCE(i.order_index,0) ASC,w.id LIMIT ?`,
      [bookId, limit]);
  }

  async countUnlearned(bookId: string): Promise<number> {
    return this.scalar('SELECT COUNT(*) FROM word w LEFT JOIN word_progress p ON w.id=p.word_id LEFT JOIN word_book_item i ON w.id=i.word_id AND i.book_id=? WHERE COALESCE(p.review_count,0)=0 AND (p.is_new_word=1 OR i.word_id IS NOT NULL)', [bookId]);
  }

  async getDue(now: number, limit: number, exam: boolean = false, bookId: string = '', buffered: boolean = false): Promise<Word[]> {
    if (limit <= 0) {
      return [];
    }
    const order = buffered ? 'p.strength ASC,p.consecutive_failures DESC,p.next_review_at ASC' : exam ? 'p.wrong_count DESC,p.strength ASC,p.next_review_at ASC' :
      'p.consecutive_failures DESC,p.next_review_at ASC,p.strength ASC';
    return this.queryWords(`SELECT ${this.scopedWordColumns()} FROM word w JOIN word_progress p ON w.id=p.word_id LEFT JOIN word_book_item i ON w.id=i.word_id AND i.book_id=? WHERE p.review_count>0 AND p.next_review_at<=? ORDER BY ${order} LIMIT ?`, [bookId, now, limit]);
  }

  async getDailyWord(bookId: string, offset: number): Promise<Word[]> {
    return this.queryWords(`SELECT ${this.scopedWordColumns()} FROM word w JOIN word_book_item i ON w.id=i.word_id WHERE i.book_id=? ORDER BY i.order_index LIMIT 1 OFFSET ?`, [bookId, offset]);
  }

  async getBookWord(bookId: string, wordId: number): Promise<Word> {
    const words = await this.queryWords(`SELECT ${this.scopedWordColumns()} FROM word w JOIN word_book_item i ON w.id=i.word_id WHERE i.book_id=? AND i.word_id=?`, [bookId, wordId]);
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
      await store.executeSql('UPDATE word_book SET name=? WHERE id=?', [name, bookId]);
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
      const identity = edited.word.trim().toLowerCase();
      await store.executeSql('INSERT OR IGNORE INTO word(word,phonetic,meaning,example,translation) VALUES(?,?,?,?,?)',
        [identity, edited.phonetic, edited.meaning, edited.example, edited.translation]);
      const rows = await store.querySql('SELECT id FROM word WHERE word=? COLLATE NOCASE', [identity]);
      try {
        if (!rows.goToFirstRow()) {
          throw new Error('词条保存失败');
        }
        targetId = rows.getLong(0);
      } finally {
        rows.close();
      }
      if (targetId !== wordId) {
        const conflict = await store.querySql('SELECT 1 FROM word_book_item WHERE book_id=? AND word_id=?',
          [bookId, targetId]);
        try {
          if (conflict.goToFirstRow()) {
            throw new Error('这本词书已经有这个单词，请编辑原有词条或使用其他词头');
          }
        } finally {
          conflict.close();
        }
        await store.executeSql('DELETE FROM word_book_item WHERE book_id=? AND word_id=?', [bookId, wordId]);
      }
      await store.executeSql('INSERT INTO word_book_item(book_id,word_id,order_index,override_word,override_phonetic,override_meaning,override_example,override_translation) VALUES(?,?,?,?,?,?,?,?) ON CONFLICT(book_id,word_id) DO UPDATE SET override_word=excluded.override_word,override_phonetic=excluded.override_phonetic,override_meaning=excluded.override_meaning,override_example=excluded.override_example,override_translation=excluded.override_translation',
        [bookId, targetId, order, edited.word.trim(), edited.phonetic, edited.meaning, edited.example, edited.translation]);
    });
    return targetId;
  }

  async countDue(now: number): Promise<number> {
    return this.scalar('SELECT COUNT(*) FROM word_progress WHERE review_count>0 AND next_review_at<=?', [now]);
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
      await store.executeSql('INSERT OR IGNORE INTO word_progress(word_id) VALUES(?)', [id]);
      await store.executeSql(favorite ? 'UPDATE word_progress SET favorite=? WHERE word_id=?' :
        'UPDATE word_progress SET is_new_word=? WHERE word_id=?', [value ? 1 : 0, id]);
    });
  }

  async getHistory(id: number): Promise<ReviewRecord[]> {
    const rows = await DatabaseRows.query(this.store(), 'SELECT * FROM review_record WHERE word_id=? ORDER BY review_at DESC,id DESC LIMIT 5', [id]);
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
      await store.executeSql('INSERT INTO daily_plan(date,new_target,review_target,new_done,review_done,estimated_minutes,budget,backlog_count) VALUES(?,?,?,?,?,?,?,?) ON CONFLICT(date) DO UPDATE SET new_target=excluded.new_target,review_target=excluded.review_target,estimated_minutes=excluded.estimated_minutes,budget=excluded.budget,backlog_count=excluded.backlog_count',
        [plan.date, plan.newTarget, plan.reviewTarget, plan.newDone, plan.reviewDone, plan.estimatedMinutes, plan.budget, plan.backlogCount]);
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
      await store.executeSql('DELETE FROM review_undo');
      await writeSession(store, session);
    });
  }

  /** Answer and resume cursor are one durable unit, preventing repeats after an interrupted save. */
  async record(previous: WordProgress, next: WordProgress, result: ReviewResult,
    responseMs: number, session: StudySession, now: number, extraNewGoal: number = 25): Promise<void> {
    const date = dateKey(now);
    const isNew = previous.reviewCount === 0;
    const duration = Math.max(0, Math.min(300000, Math.floor(Number.isFinite(responseMs) ? responseMs : 0)));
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
      await store.executeSql('INSERT INTO word_progress(word_id,strength,level,next_review_at,last_review_at,review_count,wrong_count,favorite,is_new_word,hesitation_count,last_response_ms,consecutive_failures,consecutive_known) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?) ON CONFLICT(word_id) DO UPDATE SET strength=excluded.strength,level=excluded.level,next_review_at=excluded.next_review_at,last_review_at=excluded.last_review_at,review_count=excluded.review_count,wrong_count=excluded.wrong_count,hesitation_count=excluded.hesitation_count,last_response_ms=excluded.last_response_ms,consecutive_failures=excluded.consecutive_failures,consecutive_known=excluded.consecutive_known',
        [next.wordId, next.strength, next.level, next.nextReviewAt, next.lastReviewAt, next.reviewCount,
          next.wrongCount, next.favorite ? 1 : 0, next.isNewWord ? 1 : 0, next.hesitationCount,
          next.lastResponseMs, next.consecutiveFailures, next.consecutiveKnown]);
      await store.executeSql('INSERT INTO review_record(word_id,result,review_at,response_ms,previous_level,next_level,previous_strength,next_strength,item_type) VALUES(?,?,?,?,?,?,?,?,?)',
        [next.wordId, result, now, duration, previous.level, next.level, previous.strength, next.strength,
          isNew ? 'new' : 'review']);
      const inserted = await store.querySql('SELECT last_insert_rowid()');
      try { undo.recordId = inserted.goToFirstRow() ? inserted.getLong(0) : 0; }
      finally { inserted.close(); }
      if (next.strength >= 75) {
        await store.executeSql('INSERT OR IGNORE INTO mastered_word(word_id,first_mastered_at) VALUES(?,?)',
          [next.wordId, now]);
      }
      await store.executeSql(isNew ? 'UPDATE daily_plan SET new_done=new_done+1 WHERE date=?' :
        'UPDATE daily_plan SET review_done=review_done+1 WHERE date=?', [date]);
      await store.executeSql('INSERT INTO daily_summary(date,new_count,review_count,known_count,total_count,duration_ms) VALUES(?,?,?,?,1,?) ON CONFLICT(date) DO UPDATE SET new_count=new_count+excluded.new_count,review_count=review_count+excluded.review_count,known_count=known_count+excluded.known_count,total_count=total_count+1,duration_ms=duration_ms+excluded.duration_ms',
        [date, isNew ? 1 : 0, isNew ? 0 : 1, !isNew && result === ReviewResult.KNOW ? 1 : 0, duration]);
      await this.restoreYesterdayGlow(store, now, extraNewGoal);
      await writeSession(store, session);
      await store.executeSql('INSERT OR REPLACE INTO review_undo(id,payload) VALUES(1,?)', [JSON.stringify(undo)]);
    });
  }

  async clearUndo(): Promise<void> {
    await this.database.transaction(async (store: DatabaseTransaction) => { await store.executeSql('DELETE FROM review_undo'); });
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
      await store.executeSql('DELETE FROM review_record WHERE id=? AND word_id=?', [undo.recordId, undo.wordId]);
      if (undo.progress) {
        const p = undo.progress;
        await store.executeSql('INSERT OR REPLACE INTO word_progress(word_id,strength,level,next_review_at,last_review_at,review_count,wrong_count,favorite,is_new_word,hesitation_count,last_response_ms,consecutive_failures,consecutive_known) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?)',
          [p.wordId,p.strength,p.level,p.nextReviewAt,p.lastReviewAt,p.reviewCount,p.wrongCount,p.favorite?1:0,p.isNewWord?1:0,p.hesitationCount,p.lastResponseMs,p.consecutiveFailures,p.consecutiveKnown]);
      } else { await store.executeSql('DELETE FROM word_progress WHERE word_id=?', [undo.wordId]); }
      await store.executeSql('DELETE FROM daily_plan WHERE date=?', [undo.date]);
      if (undo.plan) {
        const p = undo.plan;
        await store.executeSql('INSERT INTO daily_plan(date,new_target,review_target,new_done,review_done,estimated_minutes,budget,backlog_count) VALUES(?,?,?,?,?,?,?,?)',
          [p.date,p.newTarget,p.reviewTarget,p.newDone,p.reviewDone,p.estimatedMinutes,p.budget,p.backlogCount]);
      }
      await store.executeSql('DELETE FROM daily_summary WHERE date=?', [undo.date]);
      if (undo.day) {
        const d = undo.day;
        await store.executeSql('INSERT INTO daily_summary(date,new_count,review_count,known_count,total_count,duration_ms) VALUES(?,?,?,?,?,?)',
          [d.date,d.newCount,d.reviewCount,d.knownCount,d.totalCount,d.durationMs]);
      }
      if (!undo.mastered) { await store.executeSql('DELETE FROM mastered_word WHERE word_id=?', [undo.wordId]); }
      await store.executeSql('DELETE FROM daily_glow WHERE date=?', [undo.glowDate]);
      if (undo.glow) {
        const g = undo.glow;
        await store.executeSql('INSERT INTO daily_glow(date,earned_on,reason) VALUES(?,?,?)',[g.date,g.earnedOn,g.reason]);
      }
      if (undo.sessionExists) { await writeSession(store, undo.session); }
      else { await store.executeSql('DELETE FROM study_session'); }
      await store.executeSql('DELETE FROM review_undo');
      restored = undo.session;
    });
    return restored;
  }

  async getMistakes(offset: number = 0, limit: number = 50): Promise<MistakeWord[]> {
    const rows = await DatabaseRows.query(this.store(), 'SELECT w.*,p.wrong_count,p.last_review_at,p.strength FROM word w JOIN word_progress p ON w.id=p.word_id WHERE p.wrong_count>0 AND p.strength<75 ORDER BY p.wrong_count DESC,p.last_review_at DESC,w.id LIMIT ? OFFSET ?',
      [Math.max(1,Math.min(50,Math.floor(limit))),Math.max(0,Math.floor(offset))]);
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
    const rows = await DatabaseRows.query(this.store(), 'SELECT * FROM daily_summary WHERE date>=? ORDER BY date ASC', [since]);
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
    stats.totalLearned = await this.scalar('SELECT COUNT(*) FROM word_progress WHERE review_count>0');
    stats.mastered = await this.scalar('SELECT COUNT(*) FROM word_progress WHERE review_count>0 AND strength>=75');
    stats.weekMastered = await this.scalar('SELECT COUNT(*) FROM mastered_word WHERE first_mastered_at>=? AND first_mastered_at<=?', [weekStart(now), now]);
    for (let index = 0; index < 4; index++) {
      stats.strengthCounts[index] = await this.scalar('SELECT COUNT(*) FROM word_progress WHERE review_count>0 AND strength>=? AND strength<?', [index * 25, index === 3 ? 101 : (index + 1) * 25]);
    }
    const actualDays = await this.getDays();
    const glowRecords = await this.getGlowRecords();
    stats.glowDays = glowRecords.map((item: GlowRecord) => item.date);
    const byDate = new Map<string, DaySummary>();
    for (const day of actualDays) {
      byDate.set(day.date, day);
    }
    // Zero-activity dates belong on the calendar as well as days with persisted events.
    for (let offset = -27; offset <= 0; offset++) {
      const key = shiftedDate(now, offset);
      const saved = byDate.get(key);
      const day = saved || new DaySummary();
      day.date = key;
      day.glowing = stats.glowDays.indexOf(key) >= 0;
      stats.days.push(day);
    }
    const recent = actualDays.filter((day: DaySummary) => day.date >= dateKey(weekStart(now)) && day.date <= dateKey(now));
    let known = 0;
    let reviews = 0;
    for (const day of recent) {
      known += day.knownCount;
      reviews += day.reviewCount;
    }
    stats.successRate = reviews > 0 ? Math.round(known / reviews * 100) : 0;
    const activeDates = new Set<string>();
    for (const day of actualDays) {
      if (day.totalCount > 0) {
        activeDates.add(day.date);
      }
    }
    let offset = activeDates.has(dateKey(now)) ? 0 : -1;
    while (activeDates.has(shiftedDate(now, offset))) {
      stats.streak += 1;
      offset -= 1;
    }
    return stats;
  }

  async backupBookWords(bookId: string): Promise<Word[]> {
    return this.queryWords(`SELECT ${this.scopedWordColumns()} FROM word w JOIN word_book_item i ON w.id=i.word_id WHERE i.book_id=? ORDER BY i.order_index,w.id`, [bookId]);
  }

  backupNonBuiltinWords(): Promise<Word[]> {
    return this.queryWords("SELECT w.* FROM word w WHERE w.id NOT IN(SELECT i.word_id FROM word_book_item i JOIN word_book b ON i.book_id=b.id WHERE b.category<>'custom') ORDER BY w.id");
  }

  async allWords(): Promise<Word[]> {
    const rows = await DatabaseRows.query(this.store(), 'SELECT * FROM word ORDER BY id');
    const words: Word[] = [];
    try { while (rows.goToNextRow()) { words.push(readWord(rows)); } }
    finally { rows.close(); }
    return words;
  }

  async allMasteredWords(): Promise<MasteredWord[]> {
    const rows = await DatabaseRows.query(this.store(), 'SELECT word_id,first_mastered_at FROM mastered_word ORDER BY word_id');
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
    const rows = await DatabaseRows.query(this.store(), 'SELECT * FROM word_progress ORDER BY word_id');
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

  async allRecords(): Promise<ReviewRecord[]> {
    const rows = await DatabaseRows.query(this.store(), 'SELECT * FROM review_record ORDER BY id');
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
    const rows = await DatabaseRows.query(this.store(), 'SELECT * FROM daily_plan ORDER BY date');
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
      const targetVersion = `1_${dictionaryVersion}`;
      if (enrichmentVersion === targetVersion) {
        return;
      }
      const identities = await wordIdentities(store);
      for (const seed of ENRICHMENT_SEEDS) {
        const wordId = identities.get(seed.word);
        if (wordId === undefined) {
          continue;
        }
        await store.executeSql('INSERT OR REPLACE INTO word_enrichment(word_id,core_meanings,collocations) VALUES(?,?,?)',
          [wordId, JSON.stringify(seed.coreMeanings), JSON.stringify(seed.collocations)]);
        if (seed.analysis.length > 0) {
          await store.executeSql('INSERT OR REPLACE INTO word_etymology(word_id,root,prefix,suffix,analysis,family_words) VALUES(?,?,?,?,?,?)',
            [wordId, seed.root, seed.prefix, seed.suffix, seed.analysis, JSON.stringify(seed.family)]);
        }
      }
      for (const seed of CONFUSING_SEEDS) {
        const first = identities.get(seed.first);
        const second = identities.get(seed.second);
        if (first === undefined || second === undefined) {
          continue;
        }
        await store.executeSql('INSERT OR REPLACE INTO confusing_words(word_id,paired_word_id,distinction_note) VALUES(?,?,?)',
          [first, second, seed.note]);
        await store.executeSql('INSERT OR REPLACE INTO confusing_words(word_id,paired_word_id,distinction_note) VALUES(?,?,?)',
          [second, first, seed.note]);
      }
      await store.executeSql('INSERT OR REPLACE INTO app_meta(key,value) VALUES(?,?)',
        ['lexical_enrichment_version', targetVersion]);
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
    const count = Math.max(1, Math.min(5, Math.floor(Number.isFinite(limit) ? limit : 5)));
    const tomorrow = new Date(dayStart(now));
    tomorrow.setDate(tomorrow.getDate() + 1);
    return this.queryWords(`SELECT ${this.scopedWordColumns()} FROM word w JOIN word_progress p ON w.id=p.word_id LEFT JOIN word_book_item i ON w.id=i.word_id AND i.book_id=? JOIN (SELECT word_id,COUNT(*) AS misses FROM review_record WHERE review_at>=? AND review_at<? AND result IN(0,1) GROUP BY word_id) r ON w.id=r.word_id WHERE p.review_count>0 ORDER BY r.misses DESC,p.strength ASC,p.last_review_at DESC LIMIT ?`,
      [bookId, dayStart(now), tomorrow.getTime(), count]);
  }

  async getAudioWords(now: number, limit: number = 30, bookId: string = ''): Promise<Word[]> {
    const count = Math.max(1, Math.min(120, Math.floor(Number.isFinite(limit) ? limit : 30)));
    return this.queryWords(`SELECT ${this.scopedWordColumns()} FROM word w JOIN word_progress p ON w.id=p.word_id LEFT JOIN word_book_item i ON w.id=i.word_id AND i.book_id=? WHERE p.review_count>0 ORDER BY CASE WHEN p.next_review_at<=? THEN 0 ELSE 1 END,p.consecutive_failures DESC,p.strength ASC,p.next_review_at ASC LIMIT ?`,
      [bookId, now, count]);
  }

  async getSpellingWords(limit: number = 5, bookId: string = ''): Promise<Word[]> {
    const count = Math.max(1, Math.min(20, Math.floor(Number.isFinite(limit) ? limit : 5)));
    return this.queryWords(`SELECT ${this.scopedWordColumns()} FROM word w JOIN word_progress p ON w.id=p.word_id LEFT JOIN word_book_item i ON w.id=i.word_id AND i.book_id=? WHERE p.review_count>0 AND LENGTH(w.word) BETWEEN 3 AND 24 AND w.word NOT GLOB '*[^a-zA-Z]*' ORDER BY CASE WHEN p.strength>=75 THEN 0 ELSE 1 END,RANDOM() LIMIT ?`, [bookId, count]);
  }

  async getConstellationWords(limit: number = 120): Promise<LearnedWord[]> {
    const count = Math.max(1, Math.min(120, Math.floor(Number.isFinite(limit) ? limit : 120)));
    const rows = await DatabaseRows.query(this.store(), 'SELECT w.*,p.strength,p.next_review_at,COALESCE(e.root,\'\') AS family_key,COALESCE(f.first_learned_at,0) AS first_learned_at FROM word w JOIN word_progress p ON w.id=p.word_id LEFT JOIN word_etymology e ON w.id=e.word_id LEFT JOIN (SELECT word_id,MIN(review_at) AS first_learned_at FROM review_record GROUP BY word_id) f ON w.id=f.word_id WHERE p.review_count>0 ORDER BY p.last_review_at DESC,w.id LIMIT ?', [count]);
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
    if (['spelling', 'meaning', 'recall', 'dictation', 'cloze', 'mistake'].indexOf(mode) < 0 || !Number.isInteger(total) || total < 1 || total > 50 ||
      !Number.isInteger(correct) || correct < 0 || correct > total || !Number.isFinite(durationMs) || durationMs < 0) {
      throw new Error('练习结果格式不正确');
    }
    const result = new PracticeResult();
    result.mode = mode;
    result.correct = correct;
    result.total = total;
    result.durationMs = Math.min(3600000, Math.floor(durationMs));
    result.completedAt = now;
    await this.database.transaction(async (store: DatabaseTransaction) => {
      await store.executeSql('INSERT INTO practice_result(mode,correct_count,total_count,duration_ms,practiced_at) VALUES(?,?,?,?,?)',
        [mode, correct, total, result.durationMs, now]);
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
    const count = Math.max(1, Math.min(100000, Math.floor(Number.isFinite(limit) ? limit : 10)));
    const rows = await DatabaseRows.query(this.store(), 'SELECT * FROM practice_result ORDER BY practiced_at DESC,id DESC LIMIT ?', [count]);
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

  private async restoreYesterdayGlow(store: DatabaseTransaction, now: number, extraNewGoal: number): Promise<void> {
    const today = dateKey(now);
    const yesterday = shiftedDate(now, -1);
    const previous = await store.querySql('SELECT total_count FROM daily_summary WHERE date=?', [yesterday]);
    let active = false;
    try {
      active = previous.goToFirstRow() && previous.getLong(0) > 0;
    } finally {
      previous.close();
    }
    if (active) {
      return;
    }
    const rows = await store.querySql('SELECT s.new_count,p.review_done,p.review_target FROM daily_summary s JOIN daily_plan p ON s.date=p.date WHERE s.date=?', [today]);
    let reason = '';
    try {
      if (rows.goToFirstRow()) {
        if (rows.getLong(2) > 0 && rows.getLong(1) >= rows.getLong(2)) {
          reason = 'review_complete';
        } else if (rows.getLong(0) >= extraNewGoal) {
          reason = 'extra_five_new';
        }
      }
    } finally {
      rows.close();
    }
    if (reason.length > 0) {
      await store.executeSql('INSERT OR IGNORE INTO daily_glow(date,earned_on,reason) VALUES(?,?,?)', [yesterday, today, reason]);
    }
  }

  async getGlowRecords(): Promise<GlowRecord[]> {
    const rows = await DatabaseRows.query(this.store(), 'SELECT * FROM daily_glow ORDER BY date');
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
