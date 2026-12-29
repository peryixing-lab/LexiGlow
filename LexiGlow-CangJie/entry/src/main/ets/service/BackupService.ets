import { BackupJson } from './BackupJson';
import * as core from 'liblexiglow.so';
import { PracticeAttempt, SentenceMemory, SentenceRecallAttempt, ReadingProgress } from '../model/ExperienceModels';
import { Article } from '../model/ArticleModels';
import { PendingWordDraft } from '../model/PendingWordModels';
import { curatedArticles } from '../data/CuratedArticles';
import { articleParagraphs } from '../utils/ArticleTokenizer';
import { DataExport, DictionaryBook, Word, WordProgress, ReviewRecord, DailyPlan, DaySummary,
  StudySession, StudyItem, UserSettings, PracticeResult, GlowRecord, MasteredWord, WordIdentity } from '../model/AppModels';

// Keep in sync with the ordered source tags in backup_index.cj.
enum WordSource { Identity, Empty, Extra, Full, Book, Legacy, Session }

/** Validates the complete graph before any database write. Limits apply to file input and decoded data. */
export class BackupService {
  static readonly MAX_BYTES: number = 20 * 1024 * 1024;
  private static readonly WORD_KEYS: string[] = Object.keys(new Word());
  private static readonly IDENTITY_KEYS: string[] = Object.keys(new WordIdentity());
  private static readonly HISTORY_KEYS: string[] = Object.keys(new ReviewRecord());

  // JSON.parse creates private objects. Never adopt a caller's preview object
  // during revalidation. Extra keys, missing defaults or a different field
  // order take the normal model-construction path.
  private static canonical(value: Object, expected: string[]): boolean {
    const keys = Object.keys(value);
    if (keys.length !== expected.length) { return false; }
    for (let i = 0; i < keys.length; i++) {
      if (keys[i] !== expected[i]) { return false; }
    }
    return true;
  }

  static parse(text: string): DataExport {
    if (text.length === 0 || text.length > BackupService.MAX_BYTES) {
      throw new Error('请选择不超过 20 MB 的词萤学习备份');
    }
    // The caller already holds a complete string (e.g. revalidation).
    // Slicing it into UTF-8 bridge chunks would retain both representations.
    let input: DataExport;
    try { input = JSON.parse(text.charCodeAt(0) === 0xFEFF ? text.slice(1) : text) as DataExport; }
    catch (_) { throw new Error('备份不是完整的 JSON 文件，请重新导出'); }
    return BackupService.rebuild(input);
  }

  static preview(json: BackupJson): DataExport {
    return BackupService.rebuild(json.finish());
  }

  // Count compact JSON length with each large array represented by [] in
  // the header. Count every occurrence, even if two books share a word list.
  private static pageLength(rows: Object[]): number {
    let length = 0;
    for (let i = 0; i < rows.length; i += 256) {
      length += JSON.stringify(rows.slice(i, i + 256)).length - 2 + (i === 0 ? 0 : 1);
      if (length > BackupService.MAX_BYTES) { throw new Error('请选择不超过 20 MB 的词萤学习备份'); }
    }
    return length;
  }

  static revalidate(data: DataExport): DataExport {
    if (!data) { return BackupService.parse(JSON.stringify(data)); }
    const pages = new Set<Object>();
    const collect = (rows: Object[]): void => {
      if (Array.isArray(rows) && rows.length >= 256) { pages.add(rows); }
    };
    collect(data.records);
    collect(data.words);
    collect(data.wordIdentities);
    if (Array.isArray(data.books)) {
      for (const book of data.books) { if (book) { collect(book.words); } }
    }
    if (pages.size === 0) { return BackupService.parse(JSON.stringify(data)); }
    let length = 0;
    const header = JSON.stringify(data, (key: string, value: Object): Object => {
      if ((key === 'records' || key === 'words' || key === 'wordIdentities') && pages.has(value)) {
        length += BackupService.pageLength(value as Object[]);
        return [];
      }
      return value;
    });
    if (length + header.length > BackupService.MAX_BYTES) {
      throw new Error('请选择不超过 20 MB 的词萤学习备份');
    }
    // Rebuild validates every field and replaces rows in private array copies.
    // The caller retains its original order, word definitions and source IDs.
    const input = JSON.parse(header) as DataExport;
    if (pages.has(data.records)) { input.records = data.records.slice(); }
    if (pages.has(data.words)) { input.words = data.words.slice(); }
    if (pages.has(data.wordIdentities)) { input.wordIdentities = data.wordIdentities.slice(); }
    if (Array.isArray(input.books)) {
      for (let i = 0; i < input.books.length; i++) {
        const book = data.books[i];
        if (book && pages.has(book.words)) { input.books[i].words = book.words.slice(); }
      }
    }
    return BackupService.rebuild(input, data);
  }

  private static rebuild(input: DataExport, source?: DataExport): DataExport {
    const owned = source === undefined;
    BackupService.object(input, '备份');
    BackupService.check('备份', [input.format, input.version, input.exportedAt, input.version >= 3 ? input.dictionaryVersion : 0]);
    const output = new DataExport();
    output.version = input.version;
    output.compact = input.version >= 3 && input.compact === true;
    output.exportedAt = input.exportedAt;
    output.dictionaryVersion = input.version >= 3 ? input.dictionaryVersion : 0;
    // Collect candidates in the same order as the source. The native engine
    // resolves the authoritative object for each word across backup versions.
    let capacity = 0;
    if (output.compact && Array.isArray(input.wordIdentities)) { capacity += input.wordIdentities.length; }
    if (input.version >= 3 && Array.isArray(input.words)) { capacity += input.words.length; }
    if (Array.isArray(input.books)) {
      for (const book of input.books) { if (book && Array.isArray(book.words)) { capacity += book.words.length; } }
    }
    if (input.session && Array.isArray(input.session.items)) { capacity += input.session.items.length; }
    const count = Math.min(300000, capacity);
    const candidates = new Array<Word | WordIdentity>(count);
    const spellings = new Array<string>(count);
    const graph = new Float64Array(2 * count);
    let used = 0;
    const normalize = (value: Word): Word => {
      return owned && BackupService.canonical(value, BackupService.WORD_KEYS) ? value : BackupService.word(value);
    };
    const addWord = (kind: WordSource, word: Word | WordIdentity): void => {
      const i = 2 * used;
      if (i >= graph.length) { throw new Error('Invalid text operation or field count'); }
      graph[i] = kind;
      graph[i + 1] = word.id;
      spellings[used] = word.word;
      candidates[used++] = word;
    };
    if (output.compact) {
      output.wordIdentities = BackupService.decode<WordIdentity>(BackupService.array(input.wordIdentities, '单词身份'), '单词身份',
        (v: WordIdentity) => [v.id, v.word],
        (value: WordIdentity) => {
          const identity: WordIdentity = owned && BackupService.canonical(value, BackupService.IDENTITY_KEYS) ?
            value : { id: value.id, word: value.word };
          identity.word = value.word.trim();
          addWord(WordSource.Identity, identity);
          return identity;
        });
      BackupService.decode<Word>(BackupService.array(input.words || [], '自定义单词'), '自定义单词',
        BackupService.wordFields, (value: Word) => {
          const extra = value.meaning === '' ? value : normalize(value);
          addWord(value.meaning === '' ? WordSource.Empty : WordSource.Extra, extra);
          return extra;
        });
    } else if (input.version >= 3) {
      BackupService.decode<Word>(BackupService.array(input.words, '完整词典'), '单词',
        BackupService.wordFields, normalize).forEach((word: Word) => { addWord(WordSource.Full, word); });
    }
    output.books = BackupService.array(input.books, '词书').map((book: DictionaryBook) => {
      BackupService.object(book, '词书');
      BackupService.check('词书', [book.id, book.name, book.category, book.description]);
      const next = new DictionaryBook();
      next.id = book.id;
      next.name = book.name;
      next.category = book.category;
      next.description = book.description;
      // A compact preview can reference one Word both in the flat dictionary
      // and in the book. Reuse only a detached, already checked copy with the
      // same original object and owner. Position is a hint, never an identity.
      let position = 0;
      next.words = BackupService.decode<Word>(BackupService.array(book.words, '词书单词'), '词书单词',
        BackupService.wordFields, (word: Word) => {
          let slot = position++;
          if (source && source.words && source.words[slot] !== word) { slot = word.id - 1; }
          const shared = source && input.version >= 3 && source.words && source.words[slot] === word &&
            word.meaning !== '' && word.sourceBookId === next.id && input.words[slot] !== word;
          const normalized = shared ? input.words[slot] : normalize(word);
          addWord(input.version >= 3 ? WordSource.Book : WordSource.Legacy, normalized);
          normalized.sourceBookId = next.id;
          return normalized;
        });
      return next;
    });
    if (output.books.length === 0) { throw new Error('备份中没有词书'); }
    output.settings = BackupService.settings(input.settings);
    output.session = new StudySession();
    if (input.session !== undefined) {
      BackupService.object(input.session, '学习会话');
      const session = input.session;
      BackupService.check('学习会话', [session.index, session.completed, session.startedAt, session.mode]);
      output.session.index = session.index;
      output.session.completed = session.completed;
      output.session.startedAt = session.startedAt;
      output.session.mode = session.mode;
      output.session.items = BackupService.array(session.items, '学习会话单词').map((item: StudyItem) => {
        BackupService.object(item, '会话单词');
        const next = new StudyItem();
        BackupService.check('单词', BackupService.wordFields(item.word));
        next.word = BackupService.word(item.word);
        BackupService.check('会话单词', [item.type]);
        addWord(input.version < 3 ? WordSource.Legacy : WordSource.Session, next.word);
        next.type = item.type;
        return next;
      });
    }
    const sessionLinks = ['session', String(output.books.length)];
    for (const book of output.books) { sessionLinks.push(book.id); }
    sessionLinks.push(output.settings.currentBookId, String(output.session.index), String(output.session.completed));
    for (const item of output.session.items) { sessionLinks.push(item.word.sourceBookId || ''); }
    core.transform('backupLinks', sessionLinks);
    // Only create placeholders for identities not replaced by definitions.
    spellings.length = used;
    const selected = core.backupIndex('words', graph.subarray(0, 2 * used), spellings);
    spellings.length = 0;
    output.words = new Array<Word>(selected);
    for (let i = 0; i < selected; i++) {
      const candidate = candidates[graph[i]];
      if (graph[i] < output.wordIdentities.length) {
        const word = new Word();
        word.id = candidate.id;
        word.word = candidate.word;
        output.words[i] = word;
      } else { output.words[i] = candidate as Word; }
    }
    candidates.length = 0;
    const references = new Set<number>();
    const reference = (id: number): number => { references.add(id); return id; };
    output.progress = BackupService.decode<WordProgress>(BackupService.array(input.progress, '学习进度'), '学习进度',
      (v: WordProgress) => [v.wordId, v.strength, v.level, v.nextReviewAt, v.lastReviewAt, v.reviewCount,
        v.wrongCount, v.favorite, v.isNewWord, BackupService.zero(v.hesitationCount),
        BackupService.zero(v.lastResponseMs), BackupService.zero(v.consecutiveFailures),
        BackupService.zero(v.consecutiveKnown)],
      (value: WordProgress) => {
        const next = new WordProgress();
        next.wordId = reference(value.wordId);
        next.strength = value.strength;
        next.level = value.level;
        next.nextReviewAt = value.nextReviewAt;
        next.lastReviewAt = value.lastReviewAt;
        next.reviewCount = value.reviewCount;
        next.wrongCount = value.wrongCount;
        next.favorite = value.favorite;
        next.isNewWord = value.isNewWord;
        next.hesitationCount = BackupService.zero(value.hesitationCount);
        next.lastResponseMs = BackupService.zero(value.lastResponseMs);
        next.consecutiveFailures = BackupService.zero(value.consecutiveFailures);
        next.consecutiveKnown = BackupService.zero(value.consecutiveKnown);
        return next;
      });
    output.records = BackupService.history(input.records, input.version, references, owned);
    output.plans = BackupService.decode<DailyPlan>(BackupService.array(input.plans, '每日计划'), '每日计划',
      (v: DailyPlan) => [v.date, v.newTarget, v.reviewTarget, v.newDone, v.reviewDone, v.estimatedMinutes, v.budget,
        BackupService.zero(v.backlogCount)],
      (value: DailyPlan) => {
        const next = new DailyPlan();
        next.date = value.date;
        next.newTarget = value.newTarget;
        next.reviewTarget = value.reviewTarget;
        next.newDone = value.newDone;
        next.reviewDone = value.reviewDone;
        next.estimatedMinutes = value.estimatedMinutes;
        next.budget = value.budget;
        next.backlogCount = BackupService.zero(value.backlogCount);
        return next;
      });
    output.days = BackupService.decode<DaySummary>(BackupService.array(input.days, '每日统计'), '每日统计',
      (v: DaySummary) => [v.date, v.newCount, v.reviewCount, v.knownCount, v.durationMs],
      (value: DaySummary) => {
        const next = new DaySummary();
        next.date = value.date;
        next.newCount = value.newCount;
        next.reviewCount = value.reviewCount;
        next.knownCount = value.knownCount;
        next.totalCount = next.newCount + next.reviewCount;
        next.durationMs = value.durationMs;
        return next;
      });
    output.practiceResults = BackupService.decode<PracticeResult>(BackupService.array(input.practiceResults || [], '练习记录'), '练习记录',
      (v: PracticeResult) => [v.id, v.mode, v.total, v.correct, v.durationMs, v.completedAt],
      (value: PracticeResult) => {
        const next = new PracticeResult();
        next.id = value.id;
        next.mode = value.mode;
        next.total = value.total;
        next.correct = value.correct;
        next.durationMs = value.durationMs;
        next.completedAt = value.completedAt;
        return next;
      });
    if (input.version >= 4) {
      output.practiceAttempts = BackupService.decode<PracticeAttempt>(BackupService.array(input.practiceAttempts, '逐词练习'), '逐词练习',
        (v: PracticeAttempt) => [v.id, v.wordId, v.mode, v.correct, v.hinted, v.durationMs, v.recordedAt],
        (value: PracticeAttempt): PracticeAttempt => {
          const next = new PracticeAttempt(); next.id = value.id;
          next.wordId = reference(value.wordId);
          next.mode = value.mode;
          next.correct = value.correct; next.hinted = value.hinted;
          next.durationMs = value.durationMs;
          next.recordedAt = value.recordedAt; return next;
        });
      const articleMap = new Map<number, Article>();
      curatedArticles().forEach((article: Article) => { articleMap.set(article.id, article); });
      output.articles = BackupService.decode<Article>(BackupService.array(input.articles, '文章'), '文章',
        (v: Article) => [v.id, v.title, v.body, v.createdAt],
        (value: Article): Article => {
          const next = new Article(); next.id = value.id;
          next.title = value.title;
          next.body = value.body; next.characterCount = next.body.length;
          next.createdAt = value.createdAt;
          articleMap.set(next.id, next); return next;
        });
      const sources = new Float64Array(1 + articleMap.size);
      sources[0] = articleMap.size;
      let offset = 1;
      articleMap.forEach((_article: Article, id: number) => { sources[offset++] = id; });
      const sentences = BackupService.array(input.sentences, '原句');
      const memoryIds = new Float64Array(sources.length + 3 * sentences.length);
      memoryIds.set(sources);
      const memories: string[] = [];
      output.sentences = BackupService.decode<SentenceMemory>(sentences, '原句',
        (v: SentenceMemory) => [v.id, v.wordId, v.articleId, v.articleTitle, v.paragraphKey, v.sentence, v.note,
          v.createdAt, input.version >= 5 ? v.targetText : '', input.version >= 5 ? v.targetStart : -1,
          input.version >= 5 ? v.recallEnabled : false],
        (value: SentenceMemory): SentenceMemory => {
          const next = new SentenceMemory(); next.id = value.id;
          next.wordId = reference(value.wordId);
          next.articleId = value.articleId;
          next.articleTitle = value.articleTitle;
          next.paragraphKey = value.paragraphKey;
          next.sentence = value.sentence;
          next.note = value.note;
          next.createdAt = value.createdAt;
          if (input.version >= 5) {
            next.targetText = value.targetText;
            next.targetStart = value.targetStart;
            next.recallEnabled = value.recallEnabled;
          }
          memoryIds[offset++] = next.articleId;
          memoryIds[offset++] = next.targetStart;
          memoryIds[offset++] = next.wordId;
          memories.push(next.id, next.paragraphKey, next.sentence, next.targetText || '');
          return next;
        });
      core.backupIndex('sentences', memoryIds, memories);
      if (input.version >= 5) {
        const recalls = ['recalls', String(output.sentences.length)];
        for (const item of output.sentences) { recalls.push(item.id); }
        output.sentenceRecallAttempts = BackupService.decode<SentenceRecallAttempt>(BackupService.array(input.sentenceRecallAttempts, '原句回忆记录'), '原句回忆记录',
          (v: SentenceRecallAttempt) => [v.id, v.sentenceId, v.correct, v.hinted, v.durationMs, v.recordedAt],
          (value: SentenceRecallAttempt): SentenceRecallAttempt => {
            const next = new SentenceRecallAttempt();
            next.id = value.id;
            next.sentenceId = value.sentenceId;
            recalls.push(next.id, next.sentenceId);
            next.correct = value.correct;
            next.hinted = value.hinted;
            next.durationMs = value.durationMs;
            next.recordedAt = value.recordedAt;
            return next;
          });
        core.transform('backupLinks', recalls);
        const pending = BackupService.array(input.pendingWords, '待补充词');
        const draftIds = new Float64Array(sources.length + 2 * pending.length);
        draftIds.set(sources);
        offset = sources.length;
        const drafts: string[] = [];
        output.pendingWords = BackupService.decode<PendingWordDraft>(pending, '待补充词',
          (v: PendingWordDraft) => [v.id, v.spelling, v.sentence, v.articleId, v.articleTitle, v.paragraphKey,
            v.targetText, v.targetStart, v.createdAt],
          (value: PendingWordDraft): PendingWordDraft => {
            const next = new PendingWordDraft();
            next.id = value.id;
            next.spelling = value.spelling.toLowerCase();
            next.sentence = value.sentence;
            next.articleId = value.articleId;
            next.articleTitle = value.articleTitle;
            next.paragraphKey = value.paragraphKey;
            next.targetText = value.targetText;
            next.targetStart = value.targetStart;
            next.createdAt = value.createdAt;
            draftIds[offset++] = next.articleId;
            draftIds[offset++] = next.targetStart;
            drafts.push(next.id, next.spelling, next.paragraphKey, next.sentence, next.targetText);
            return next;
          });
        core.backupIndex('drafts', draftIds, drafts);
      }
      const reading = BackupService.array(input.readingProgress, '阅读进度');
      const readingIds = new Float64Array(reading.length);
      output.readingProgress = reading.map((value: ReadingProgress, index: number): ReadingProgress => {
        BackupService.object(value, '阅读进度');
        BackupService.check('阅读文章', [value.articleId]);
        const next = new ReadingProgress(); next.articleId = value.articleId;
        const article = articleMap.get(next.articleId);
        if (!article) { throw new Error('阅读进度对应的文章不存在'); }
        readingIds[index] = next.articleId;
        BackupService.check('阅读进度', [Math.max(0, articleParagraphs(article.body).length - 1),
          value.paragraphIndex, value.completed, value.updatedAt]);
        next.paragraphIndex = value.paragraphIndex;
        next.completed = value.completed;
        next.answers = BackupService.array(value.answers, '读后答案', article.questions.length)
          .map((answer: number, index: number): number => {
            BackupService.check('读后答案', [article.questions[index].options.length, answer]);
            return answer;
          });
        next.updatedAt = value.updatedAt; return next;
      });
      core.backupIndex('unique', readingIds, ['阅读进度']);
    }
    output.glowRecords = BackupService.decode<GlowRecord>(BackupService.array(input.glowRecords || [], '星光记录'), '星光记录',
      (v: GlowRecord) => [v.date, v.earnedOn, v.reason],
      (value: GlowRecord) => {
        const next = new GlowRecord();
        next.date = value.date;
        next.earnedOn = value.earnedOn;
        next.reason = value.reason;
        return next;
      });
    if (input.version >= 3) {
      output.masteredWords = BackupService.decode<MasteredWord>(BackupService.array(input.masteredWords, '掌握记录'), '掌握记录',
        (v: MasteredWord) => [v.wordId, v.firstMasteredAt],
        (value: MasteredWord) => {
          const next = new MasteredWord();
          next.wordId = reference(value.wordId);
          next.firstMasteredAt = value.firstMasteredAt;
          return next;
        });
    } else {
      // The native engine retains the first mastery across history and progress.
      const ids: string[] = [];
      const times: string[] = [];
      const rows: string[] = [];
      const flush = (): void => {
        const data = core.transform('legacyMastery', rows);
        for (let i = 0; i < data.length; i += 2) {
          ids.push(data[i]);
          times.push(data[i + 1]);
        }
        rows.length = 0;
      };
      for (const record of output.records) {
        rows.push(String(record.wordId), String(record.nextStrength), String(record.reviewAt));
        if (rows.length >= 12000) { flush(); }
      }
      for (const progress of output.progress) {
        rows.push(String(progress.wordId), String(progress.strength), String(progress.lastReviewAt));
        if (rows.length >= 12000) { flush(); }
      }
      if (rows.length > 0) { flush(); }
      for (const index of core.transform('masteryIndices', ids)) {
        const mastered = new MasteredWord();
        mastered.wordId = Number(ids[Number(index)]);
        mastered.firstMasteredAt = Number(times[Number(index)]);
        output.masteredWords.push(mastered);
      }
    }
    if (references.size > 0) {
      const links = new Float64Array(1 + output.words.length + references.size);
      links[0] = output.words.length;
      let offset = 1;
      for (const word of output.words) { links[offset++] = word.id; }
      references.forEach((id: number) => { links[offset++] = id; });
      core.backupIndex('links', links, []);
    }
    return output;
  }

  private static numberField(value: number): number {
    return typeof value === 'number' ? value : Number.NaN;
  }

  private static history(values: ReviewRecord[], version: number, references: Set<number>, owned: boolean): ReviewRecord[] {
    const rows = BackupService.array(values, '回忆记录');
    let sorted = true;
    for (let i = 0; i < rows.length; i++) {
      BackupService.object(rows[i], '回忆记录');
      if (i > 0 && !(rows[i - 1].id <= rows[i].id)) { sorted = false; }
    }
    if (!sorted) { rows.sort((a: ReviewRecord, b: ReviewRecord) => a.id - b.id); }
    const seen = new Set<number>();
    // The native call reads synchronously. Reuse the backing store and expose
    // only the populated prefix on the final page, never stale trailing rows.
    const page = new Float64Array(2 + Math.min(256, rows.length) * 11);
    for (let start = 0; start < rows.length; start += 256) {
      const end = Math.min(start + 256, rows.length);
      const used = 2 + (end - start) * 11;
      const fields = used === page.length ? page : page.subarray(0, used);
      fields[0] = version;
      fields[1] = start === 0 ? 0 : rows[start - 1].id;
      let offset = 2;
      for (let i = start; i < end; i++) {
        const r = rows[i];
        fields[offset++] = BackupService.numberField(r.id);
        fields[offset++] = BackupService.numberField(r.wordId);
        fields[offset++] = BackupService.numberField(r.result);
        fields[offset++] = BackupService.numberField(r.reviewAt);
        fields[offset++] = BackupService.numberField(r.responseMs);
        fields[offset++] = BackupService.numberField(r.previousLevel);
        fields[offset++] = BackupService.numberField(r.nextLevel);
        fields[offset++] = BackupService.numberField(r.previousStrength);
        fields[offset++] = BackupService.numberField(r.nextStrength);
        fields[offset++] = r.itemType === 'new' ? 1 : r.itemType === 'review' ? 2 : r.itemType === undefined ? 0 : -1;
        fields[offset++] = version < 3 && !seen.has(r.wordId) ? 1 : 0;
        if (version < 3) { seen.add(r.wordId); }
      }
      const types = core.history(fields)[0];
      for (let i = start; i < end; i++) {
        const base = 2 + (i - start) * 11;
        references.add(fields[base + 1]);
        if (owned && BackupService.canonical(rows[i], BackupService.HISTORY_KEYS)) {
          rows[i].itemType = types[i - start] === '1' ? 'new' : 'review';
          continue;
        }
        const next: ReviewRecord = {
          id: fields[base], wordId: fields[base + 1], result: fields[base + 2],
          reviewAt: fields[base + 3], responseMs: fields[base + 4],
          itemType: types[i - start] === '1' ? 'new' : 'review',
          previousLevel: fields[base + 5], nextLevel: fields[base + 6],
          previousStrength: fields[base + 7], nextStrength: fields[base + 8]
        };
        rows[i] = next;
      }
    }
    return rows;
  }

  private static settings(value: UserSettings): UserSettings {
    BackupService.object(value, '学习设置');
    const fields: Object[] = [value.onboarded, value.currentBookId, value.dailyNewTarget, value.autoPronounceConfigured,
      value.autoPronounce, value.reminderEnabled, value.reminderHour, value.reminderMinute, value.themeMode, value.learningMode,
      value.foundation, value.examDate, value.spellingRecall, value.hapticsEnabled];
    const data = core.transform('restoreSettings', ['学习设置'].concat(fields.map((item: Object) =>
      item === undefined ? '-' : BackupService.scalar(item))));
    const next = new UserSettings();
    next.onboarded = data[0] === '1';
    next.currentBookId = data[1];
    next.dailyNewTarget = Number(data[2]);
    next.autoPronounceConfigured = data[3] === '1';
    next.autoPronounce = data[4] === '1';
    next.reminderEnabled = data[5] === '1';
    next.reminderHour = Number(data[6]);
    next.reminderMinute = Number(data[7]);
    next.themeMode = data[8];
    next.learningMode = data[9];
    next.foundation = data[10];
    next.examDate = data[11];
    next.spellingRecall = data[12] === '1';
    next.hapticsEnabled = data[13] === '1';
    return next;
  }

  private static wordFields(value: Word): Object[] {
    BackupService.object(value, '单词');
    return [value.id, value.word, value.phonetic, value.meaning, value.example, value.translation,
      value.sourceBookId === undefined ? '' : value.sourceBookId];
  }

  private static word(value: Word): Word {
    return {
      id: value.id, word: value.word, phonetic: value.phonetic, meaning: value.meaning,
      example: value.example, translation: value.translation,
      sourceBookId: value.sourceBookId === undefined ? '' : value.sourceBookId
    };
  }

  private static object(value: Object, label: string): void {
    if (value === null || typeof value !== 'object' || Array.isArray(value)) { throw new Error(`${label}格式不正确`); }
  }

  private static array<T>(value: T[], label: string, limit: number = 0): T[] {
    core.transform('backupCount', [label, String(Array.isArray(value) ? value.length : -1), String(limit)]);
    return value;
  }

  private static scalar(value: Object): string {
    if (typeof value === 'string') { return 's' + value; }
    if (typeof value === 'boolean') { return value ? 'T' : 'F'; }
    if (typeof value === 'number') { return String(value); }
    return '?';
  }

  private static check(label: string, values: Object[]): void {
    core.transform('backupFields', [label].concat(values.map((value: Object) => BackupService.scalar(value))));
  }

  // Only the parsed JSON owns these arrays. Replace each page in place after validation
  // to avoid keeping a second complete copy of the history during restore.
  private static decode<T>(rows: T[], label: string, fields: (item: T) => Object[], convert: (item: T) => T): T[] {
    const keys = [label];
    const numeric = label === '词书单词' || label === '学习进度' || label === '掌握记录' ||
      label === '练习记录' || label === '文章';
    const ids = new Float64Array(numeric ? rows.length : 0);
    for (let start = 0; start < rows.length; start += 256) {
      const end = Math.min(start + 256, rows.length);
      const data = [label];
      for (let i = start; i < end; i++) {
        BackupService.object(rows[i] as Object, label);
        const values = fields(rows[i]);
        if (numeric) { ids[i] = BackupService.numberField(values[0] as number); }
        for (const value of values) { data.push(BackupService.scalar(value)); }
      }
      if (numeric) {
        core.transform('backupFields', data);
      } else {
        for (const key of core.transform('backupRowKeys', data)) { keys.push(key); }
      }
      for (let i = start; i < end; i++) { rows[i] = convert(rows[i]); }
    }
    if (ids.length > 1) { core.backupIndex('unique', ids, [label]); }
    if (keys.length > 2) { core.transform('backupUnique', keys); }
    return rows;
  }

  private static zero(value: number): number { return value === undefined ? 0 : value; }
}
