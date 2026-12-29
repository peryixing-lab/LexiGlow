import { BookImportTask } from './BookImportTask';
import * as core from 'liblexiglow.so';
import { ExperienceRepository } from '../repository/ExperienceRepository';
import { ExperienceService } from './ExperienceService';
import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { PracticeResult, WordEnrichment, AppSnapshot, DailyPlan, DataExport, DictionaryBook, DictionaryCatalog, ReviewRecord, ReviewResult,
  LearnedDate, LearnedWord, MistakeWord, WordBook, StudyItem, StudySession, UserSettings, Word, WordProgress } from '../model/AppModels';
import { ArticleService } from './ArticleService';
import { BackupEncoder } from './BackupEncoder';
import { BackupService } from './BackupService';
import { DatabaseManager } from '../repository/DatabaseManager';
import { LearningRepository } from '../repository/LearningRepository';
import { UserSettingsStore } from '../store/UserSettingsStore';
import { dateKey, dayStart } from '../utils/TimeUtils';
import { examPlanAdvice, scheduleReview, SessionLimits, updatePlan } from './ReviewScheduler';
import { OfflineDictionaryService } from './OfflineDictionaryService';
import { PendingWordService } from './PendingWordService';

/** The UI only talks to this service; SQL, scheduling, and durable resume stay below the page layer. */
export class LearningService {
  private static instance: LearningService = new LearningService();
  private database: DatabaseManager = new DatabaseManager();
  private repository: LearningRepository = new LearningRepository(this.database);
  private settingsStore: UserSettingsStore = new UserSettingsStore();
  private session: StudySession = new StudySession();
  private initializing: Promise<void> | undefined = undefined;
  private answering: Promise<StudySession> | undefined = undefined;
  private ready: boolean = false;
  private undoAvailable: boolean = false;
  private operations: Promise<void> = Promise.resolve();
  private lookupDictionary: OfflineDictionaryService = new OfflineDictionaryService();

  /** A restore must not race an older plan refresh, setting change, answer, or export snapshot. */
  private serialize<T>(operation: () => Promise<T>): Promise<T> {
    const result = this.operations.then(operation);
    this.operations = result.then(() => {}, () => {});
    return result;
  }

  static getInstance(): LearningService {
    return LearningService.instance;
  }

  async initialize(context: common.Context): Promise<void> {
    if (this.ready) {
      return;
    }
    if (!this.initializing) {
      this.initializing = this.prepare(context);
    }
    try {
      await this.initializing;
    } catch (error) {
      this.initializing = undefined;
      throw new Error((error as Error).message || '学习数据初始化失败');
    }
  }

  private async prepare(context: common.Context): Promise<void> {
    const startedAt = Date.now();
    for (const step of core.transform('initializeSteps', [])) {
      switch (step) {
        case 'database':
          console.info('[LexiGlowStartup] database begin');
          await this.database.initialize(context);
          break;
        case 'settings':
          console.info('[LexiGlowStartup] settings begin');
          await this.settingsStore.initialize(context, this.database);
          break;
        case 'catalog': await this.installCatalog(context); break;
        case 'dictionary': await this.installLookup(context); break;
        case 'learning':
          console.info('[LexiGlowStartup] learning migrations');
          await this.repository.migrateLearningSemantics();
          break;
        case 'adaptive': await this.repository.migrateAdaptiveMetrics(); break;
        case 'enrichment': await this.repository.importEnrichmentSeeds(); break;
        case 'selection': await this.restoreSelection(); break;
        case 'clearUndo': await this.repository.clearUndo(); break;
        case 'services':
          ExperienceService.getInstance().initialize(this.database);
          PendingWordService.getInstance().initialize(this.database);
          ArticleService.getInstance().initialize(context, this.database);
          break;
        case 'session': this.session = await this.repository.loadSession(); break;
        case 'plan': await this.ensurePlan(); break;
        default: throw new Error('学习数据初始化失败');
      }
    }
    this.ready = true;
    console.info(`[LexiGlowStartup] ready ${Date.now() - startedAt}ms`);
  }

  private async installCatalog(context: common.Context): Promise<void> {
    console.info('[LexiGlowStartup] catalog read');
    let bytes: Uint8Array;
    try { bytes = await context.resourceManager.getRawFileContent('wordbooks/catalog.json'); }
    catch (error) { throw new Error('无法读取内置词书资源'); }
    const catalog = JSON.parse(util.TextDecoder.create('utf-8').decodeToString(bytes)) as DictionaryCatalog;
    core.transform('dictionaryHeader', ['catalog', typeof catalog.version === 'number' ? String(catalog.version) : '',
      Array.isArray(catalog.books) ? String(catalog.books.length) : '-1']);
    for (const book of catalog.books) {
      await this.validateWords(book.words);
    }
    console.info('[LexiGlowStartup] catalog import');
    await this.repository.importCatalog(catalog);
  }

  private async installLookup(context: common.Context): Promise<void> {
    console.info('[LexiGlowStartup] lookup read');
    const lookup = await this.lookupDictionary.initialize(context);
    console.info('[LexiGlowStartup] lookup import');
    await this.repository.importLookupDictionary(lookup);
  }

  private async restoreSelection(): Promise<void> {
    console.info('[LexiGlowStartup] session and plan');
    const settings = this.getSettings();
    const books = await this.repository.getBooks();
    const chosen = core.transform('selectBook', ['startup', settings.currentBookId]
      .concat(books.map((book: WordBook) => book.id)))[0];
    if (chosen !== settings.currentBookId) {
      settings.currentBookId = chosen;
      await this.settingsStore.save(settings);
    }
  }

  getSettings(): UserSettings {
    return this.settingsStore.getSettings();
  }

  updateSettings(settings: UserSettings): Promise<void> {
    return this.serialize(() => this.updateSettingsNow(settings));
  }

  private async updateSettingsNow(settings: UserSettings): Promise<void> {
    const books = await this.repository.getBooks();
    core.transform('selectBook', ['save', settings.currentBookId].concat(books.map((book: WordBook) => book.id)));
    await this.settingsStore.save(settings);
    await this.ensurePlan();
  }

  private async ensurePlan(now: number = Date.now()): Promise<DailyPlan> {
    return this.refreshPlan(now);
  }

  private async refreshPlan(now: number = Date.now()): Promise<DailyPlan> {
    const settings = this.getSettings();
    const key = dateKey(now);
    const existing = await this.repository.getPlan(key);
    const plan = existing || new DailyPlan();
    plan.date = key;
    // 旧预算/考试偏好仍可读取和导出，每日新词量始终使用用户保存的目标。
    plan.budget = 'normal';
    const due = await this.repository.countDue(now);
    const available = await this.repository.countUnlearned(settings.currentBookId);
    updatePlan(plan, due, available, settings.dailyNewTarget);
    await this.repository.savePlan(plan);
    return plan;
  }

  getSnapshot(): Promise<AppSnapshot> {
    return this.serialize(() => this.getSnapshotNow());
  }

  private async getSnapshotNow(): Promise<AppSnapshot> {
    const now = Date.now();
    const snapshot = new AppSnapshot();
    snapshot.settings = this.getSettings();
    snapshot.plan = await this.ensurePlan(now);
    snapshot.books = await this.repository.getBooks();
    snapshot.dueCount = await this.repository.countDue(now);
    const counts = core.transform('snapshotQueries', []);
    snapshot.mistakeCount = await this.repository.scalar(counts[0]);
    snapshot.favoriteCount = await this.repository.scalar(counts[1]);
    snapshot.newWordCount = await this.repository.scalar(counts[2]);
    snapshot.stats = await this.repository.getStatistics(now);
    snapshot.advice = examPlanAdvice(snapshot.settings.examDate,
      await this.repository.countUnlearned(snapshot.settings.currentBookId), snapshot.settings.dailyNewTarget, now);
    const selected = snapshot.books.find((book) => book.id === snapshot.settings.currentBookId);
    const offset = core.transform('dailyOffset', [String(dayStart(now)), String(selected ? selected.totalCount : 0)])[0];
    if (selected && offset !== '') {
      const words = await this.repository.getDailyWord(selected.id, Number(offset));
      if (words.length > 0) {
        snapshot.dailyWord = words[0];
      }
    }
    return snapshot;
  }

  async getWords(bookId: string, filter: string, query: string): Promise<Word[]> {
    const words = await this.repository.getWords(bookId, filter, query);
    if (bookId || filter !== 'all' || !query.trim()) { return words; }
    const candidates = await this.lookupCandidates(query);
    const candidateIds = candidates.map((word: Word): number => word.id);
    const surface = query.trim().toLowerCase().replace(/’/g, "'");
    const independentSurface = this.lookupSpellings(surface).indexOf(surface) >= 0;
    const fields: string[] = [query, independentSurface ? '1' : '0', candidateIds.join(',')];
    for (const word of words) { fields.push(String(word.id), word.word); }
    const matches = core.transform('searchMatches', fields);
    return candidates.concat(matches.map((index: string) => words[Number(index)]));
  }

  getWord(id: number): Promise<Word> {
    return this.repository.getWord(id);
  }

  getProgress(id: number): Promise<WordProgress> {
    return this.repository.getProgress(id);
  }

  getSessionHistory(ids: string[]): Promise<ReviewRecord[]> {
    return this.repository.getSessionHistory(ids);
  }

  getHistory(id: number): Promise<ReviewRecord[]> {
    return this.repository.getHistory(id);
  }

  getLearnedDates(): Promise<LearnedDate[]> {
    return this.repository.getLearnedDates();
  }

  getLearnedWords(date: string, query: string = '', offset: number = 0): Promise<LearnedWord[]> {
    return this.repository.getLearnedWords(date, query, offset, 50, this.getSettings().currentBookId);
  }

  getChallengeWords(limit: number = 10): Promise<Word[]> {
    return this.repository.getChallengeWords(limit, this.getSettings().currentBookId);
  }

  async getTargetedWords(ids: number[]): Promise<Word[]> {
    const words: Word[] = [];
    for (const key of core.transform('targetedIds', ids.map((value: number) => String(value)))) {
      const id = Number(key);
      const progress = await this.repository.getProgress(id);
      if (progress.reviewCount > 0) {
        try { words.push(await this.repository.getBookWord(this.getSettings().currentBookId, id)); }
        catch { words.push(await this.repository.getWord(id)); }
      }
    }
    return words;
  }

  getWordEnrichment(id: number): Promise<WordEnrichment> {
    return this.repository.getWordEnrichment(id);
  }

  findWordBySpelling(headword: string): Promise<Word | undefined> {
    return this.repository.findWordBySpelling(headword);
  }

  /** Exact and lemma candidates share persistent word IDs across reading, search, and sharing. */
  async lookupCandidates(spelling: string): Promise<Word[]> {
    const result: Word[] = [];
    for (const headword of this.lookupDictionary.headwords(spelling)) {
      const word = await this.repository.findWordBySpelling(headword);
      if (word) { result.push(word); }
    }
    return core.transform('distinctCandidates', result.map((word: Word) => String(word.id)))
      .map((index: string) => result[Number(index)]);
  }

  lookupSpellings(spelling: string): string[] { return this.lookupDictionary.headwords(spelling); }

  getNightWords(limit: number = 5): Promise<Word[]> {
    return this.repository.getNightWords(Date.now(), limit, this.getSettings().currentBookId);
  }

  getAudioWords(limit: number = 30): Promise<Word[]> {
    return this.repository.getAudioWords(Date.now(), limit, this.getSettings().currentBookId);
  }

  getDeskWords(limit: number = 30): Promise<Word[]> {
    return this.getAudioWords(limit);
  }

  getSpellingWords(limit: number = 5): Promise<Word[]> {
    return this.repository.getSpellingWords(limit, this.getSettings().currentBookId);
  }

  getConstellationWords(limit: number = 120): Promise<LearnedWord[]> {
    return this.repository.getConstellationWords(limit);
  }

  savePracticeResult(mode: string, correct: number, total: number, durationMs: number): Promise<PracticeResult> {
    return this.serialize(() => this.repository.savePracticeResult(mode, correct, total, durationMs, Date.now()));
  }

  getPracticeResults(limit: number = 10): Promise<PracticeResult[]> {
    return this.repository.getPracticeResults(limit);
  }

  setFavorite(id: number, value: boolean): Promise<void> {
    return this.serialize(() => this.repository.setFlag(id, true, value));
  }

  setNewWord(id: number, value: boolean): Promise<void> {
    return this.serialize(() => this.repository.setFlag(id, false, value));
  }

  startSession(mode: string): Promise<StudySession> {
    return this.serialize(() => this.startSessionNow(mode));
  }

  private async startSessionNow(mode: string): Promise<StudySession> {
    const start = core.transform('startStudy', [mode, this.session.mode, String(this.session.index),
      String(this.session.items.length)]);
    if (start[1] === '1') { return this.getSession(); }
    const now = Date.now();
    const plan = await this.ensurePlan(now);
    const settings = this.getSettings();
    const hasDue = start[2] === '1' && (await this.repository.countDue(now)) > 0;
    const limits = new SessionLimits(plan, Number(start[0]), hasDue);
    const sources = core.transform('studySources', [String(limits.review), String(limits.fresh),
      String(limits.mistakes), settings.learningMode, String(plan.backlogCount)]);
    const due = sources[0] === 'mistakes' ?
      (await this.repository.getMistakes(0, Number(sources[1]))).map((item: MistakeWord) => item.word) :
      await this.repository.getDue(now, Number(sources[1]), sources[3] === '1', settings.currentBookId, sources[4] === '1');
    const fresh: Word[] = sources[2] === '1' ? await this.repository.getUnlearned(settings.currentBookId, limits.fresh) : [];
    const next = new StudySession();
    next.mode = mode;
    next.startedAt = now;
    for (const word of due) {
      const item = new StudyItem();
      item.word = word;
      item.type = 'review';
      next.items.push(item);
    }
    for (const word of fresh) {
      const item = new StudyItem();
      item.word = word;
      item.type = 'new';
      next.items.push(item);
    }
    this.undoAvailable = false;
    await this.repository.saveSession(next);
    this.session = next;
    return this.getSession();
  }

  getSession(): StudySession {
    // The page receives a copy; direct UI state mutation cannot alter the persistent cursor.
    return JSON.parse(JSON.stringify(this.session)) as StudySession;
  }

  async record(result: ReviewResult, responseMs: number): Promise<StudySession> {
    if (!this.answering) {
      this.answering = this.serialize(() => this.submit(result, responseMs));
    }
    try {
      return await this.answering;
    } finally {
      this.answering = undefined;
    }
  }

  private async submit(result: ReviewResult, responseMs: number): Promise<StudySession> {
    if (this.session.index >= this.session.items.length) {
      return this.getSession();
    }
    const now = Date.now();
    await this.ensurePlan(now);
    const item = this.session.items[this.session.index];
    const previous = await this.repository.getProgress(item.word.id);
    const progress = scheduleReview(previous, result, now, responseMs);
    const next = this.getSession();
    const state = core.advance([next.index, next.items.length, previous.reviewCount, this.getSettings().dailyNewTarget]);
    next.items[next.index].type = state[1] === 1 ? 'new' : 'review';
    next.index = state[0];
    next.completed = state[0];
    await this.repository.record(previous, progress, result, responseMs, next, now, state[2]);
    this.session = next;
    this.undoAvailable = true;
    return this.getSession();
  }

  canUndo(): boolean { return this.undoAvailable; }

  invalidateUndo(): Promise<void> {
    this.undoAvailable = false;
    return this.serialize(() => this.repository.clearUndo());
  }

  undoLast(): Promise<StudySession> {
    return this.serialize(async () => {
      if (!this.undoAvailable) { throw new Error('没有可撤销的判断'); }
      const session = await this.repository.undoLast();
      this.undoAvailable = false;
      if (!session) { throw new Error('没有可撤销的判断'); }
      this.session = session;
      return this.getSession();
    });
  }

  getMistakes(offset: number = 0): Promise<MistakeWord[]> { return this.repository.getMistakes(offset); }

  clearSession(): Promise<void> {
    return this.serialize(() => this.clearSessionNow());
  }

  private async clearSessionNow(): Promise<void> {
    const next = new StudySession();
    this.undoAvailable = false;
    await this.repository.saveSession(next);
    this.session = next;
  }

  private async validateWords(words: Word[]): Promise<void> {
    core.transform('dictionaryHeader', ['book', '', Array.isArray(words) ? String(words.length) : '-1']);
    const fields: string[] = [];
    const text = (value: string): string => typeof value === 'string' ? 's' + value : '';
    for (const word of words) {
      fields.push(text(word.word), text(word.phonetic), text(word.meaning), text(word.example), text(word.translation));
      if (fields.length >= 5120) { await core.prepareBook(['bookPage'].concat(fields)); fields.length = 0; }
    }
    if (fields.length > 0) { await core.prepareBook(['bookPage'].concat(fields)); }
  }

  importWords(bookName: string, words: Word[]): Promise<number> {
    return this.serialize(() => this.importWordsNow(bookName, words));
  }

  private async importWordsNow(bookName: string, words: Word[]): Promise<number> {
    await this.validateWords(words);
    const book = new DictionaryBook();
    book.id = `custom_${Date.now()}_${Math.floor(Math.random() * 10000)}`;
    book.name = core.transform('bookName', [bookName])[0];
    book.category = 'custom';
    book.description = '你导入的自定义词书，学习进度与已有词汇共享。';
    book.words = words;
    return this.repository.insertBook(book);
  }

  renameBook(bookId: string, name: string): Promise<void> {
    return this.serialize(() => this.renameBookNow(bookId, name));
  }

  private async renameBookNow(bookId: string, name: string): Promise<void> {
    await this.repository.renameBook(bookId, core.transform('bookName', [name])[0]);
  }

  getBookWord(bookId: string, wordId: number): Promise<Word> {
    return this.repository.getBookWord(bookId, wordId);
  }

  updateBookWord(bookId: string, wordId: number, edited: Word): Promise<Word> {
    return this.serialize(() => this.updateBookWordNow(bookId, wordId, edited));
  }

  private async updateBookWordNow(bookId: string, wordId: number, edited: Word): Promise<Word> {
    await this.validateWords([edited]);
    const targetId = await this.repository.updateBookWord(bookId, wordId, edited);
    const saved = await this.repository.getBookWord(bookId, targetId);
    const session = this.getSession();
    const fields: string[] = [String(session.index), String(wordId), bookId, this.getSettings().currentBookId];
    for (const item of session.items) { fields.push(String(item.word.id), item.word.sourceBookId || ''); }
    const slots = core.transform('editableSlots', fields);
    for (const slot of slots) { session.items[Number(slot)].word = saved; }
    if (slots.length > 0) {
      await this.repository.saveSession(session);
      this.session = session;
    }
    return saved;
  }

  exportBook(bookId: string): Promise<Word[]> {
    return this.repository.getWords(bookId, 'all', '', 50000);
  }

  async resolveImportWords(words: Word[], task?: BookImportTask): Promise<Word[]> {
    task?.progress('读取本地词典', 40);
    core.transform('dictionaryHeader', ['book', '', Array.isArray(words) ? String(words.length) : '-1']);
    const value = (text: string): string => typeof text === 'string' ? text : '';
    const matches = new Array<Word | undefined>(words.length);
    // An explicit meaning also disables all local pronunciation/example
    // fallback. Do not even open the dictionary for fully defined books.
    const missing: number[] = [];
    for (let i = 0; i < words.length; i++) {
      if (!value(words[i].meaning).trim()) { missing.push(i); }
    }
    if (missing.length > 0) {
      const lookup = task ?? BookImportTask.standalone();
      try {
        const heads = ['heads'];
        for (const index of missing) { heads.push(value(words[index].word)); }
        await BookImportTask.batch(heads, lookup);
        await this.repository.scanImportWords(() => { lookup.check(); },
          async (page: Word[], seen: number, total: number): Promise<void> => {
            const fields = ['lookupPage'];
            for (const word of page) { fields.push(word.word); }
            const pairs = await BookImportTask.batch(fields, lookup);
            // Later dictionary rows override earlier rows, even across pages.
            for (let i = 0; i < pairs.length; i += 2) {
              matches[missing[Number(pairs[i])]] = page[Number(pairs[i + 1])];
            }
            lookup.progress('匹配本地词典', 40 + 20 * seen / total);
          });
      } finally { lookup.releaseWorker(); }
    }
    task?.check();
    const resolved: Word[] = [];
    for (let i = 0; i < words.length; i += 512) {
      const rows = ['fillDefinitions'];
      for (let j = i; j < Math.min(i + 512, words.length); j++) {
        const source = words[j];
        const local = matches[j];
        rows.push(value(source.word), value(source.meaning), value(source.phonetic), value(source.example), value(source.translation),
          local?.meaning ?? '', local?.phonetic ?? '', local?.example ?? '', local?.translation ?? '');
      }
      const data = await BookImportTask.batch(rows, task);
      task?.progress('补充释义', 60 + 35 * Math.min(i + 512, words.length) / words.length);
      for (let j = 0; j < data.length; j += 5) {
        const word = new Word();
        word.word = data[j]; word.meaning = data[j + 1]; word.phonetic = data[j + 2];
        word.example = data[j + 3]; word.translation = data[j + 4];
        resolved.push(word);
      }
    }
    return resolved;
  }

  restoreData(data: DataExport): Promise<number> {
    return this.serialize(() => this.restoreDataNow(data));
  }

  private async restoreDataNow(data: DataExport): Promise<number> {
    // Validate again at the mutation boundary; callers cannot bypass preview validation.
    const backup = BackupService.revalidate(data);
    // Notification registration/permission belongs to this installation, never to the source device.
    const localSettings = this.getSettings();
    backup.settings.reminderEnabled = localSettings.reminderEnabled;
    backup.settings.reminderHour = localSettings.reminderHour;
    backup.settings.reminderMinute = localSettings.reminderMinute;
    const localBooks = await this.repository.getBooks();
    const choices = localBooks.map((book: WordBook) => book.id);
    for (const book of backup.books) {
      if (book.category === 'custom') { choices.push(book.id); }
    }
    backup.settings.currentBookId = core.transform('selectBook',
      ['restore', backup.settings.currentBookId].concat(choices))[0];
    const skipped = await this.repository.restoreBackup(backup);
    this.undoAvailable = false;
    this.settingsStore.acceptCommitted(backup.settings);
    this.session = backup.session;
    // Enrichment is derived from bundled seeds; rebuilding cannot invalidate a committed restore.
    await this.repository.importEnrichmentSeeds().catch(() => {});
    return skipped;
  }

  exportData(): Promise<string> {
    return this.serialize(() => this.exportDataNow());
  }

  private async exportDataNow(): Promise<string> {
    return (await this.exportPartsNow()).join('');
  }

  exportParts(): Promise<string[]> {
    return this.serialize(() => this.exportPartsNow(BackupService.MAX_BYTES));
  }

  private async exportPartsNow(limit: number = Number.MAX_SAFE_INTEGER): Promise<string[]> {
    const encoder = new BackupEncoder(limit);
    const backup = new DataExport();
    backup.exportedAt = Date.now();
    backup.dictionaryVersion = await this.repository.dictionaryVersion();
    backup.compact = true;
    backup.masteredWords = await this.repository.allMasteredWords();
    backup.settings = this.getSettings();
    backup.progress = await this.repository.allProgress();
    encoder.capture('records', await this.repository.backupRecords());
    backup.plans = await this.repository.allPlans();
    backup.days = await this.repository.getDays();
    backup.session = this.getSession();
    backup.practiceResults = await this.repository.getPracticeResults(100000);
    backup.glowRecords = await this.repository.getGlowRecords();
    const books = await this.repository.getBooks();
    for (const item of books) {
      const book = new DictionaryBook();
      book.id = item.id;
      book.name = item.name;
      book.category = item.category;
      book.description = item.description;
      book.words = item.category === 'custom' ? await this.repository.backupBookWords(item.id) : [];
      backup.books.push(book);
    }
    await new ExperienceRepository(this.database).exportInto(backup, encoder);
    await this.repository.backupDictionary(backup);
    return encoder.finish(backup);
  }
}
