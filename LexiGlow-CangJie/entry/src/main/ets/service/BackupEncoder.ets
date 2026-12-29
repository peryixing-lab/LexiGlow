import { DatabaseRows } from '../repository/DatabaseRows';
import * as core from 'liblexiglow.so';
import { Article } from '../model/ArticleModels';
import { PracticeAttempt, ReadingProgress, SentenceMemory, SentenceRecallAttempt } from '../model/ExperienceModels';
import { PendingWordDraft } from '../model/PendingWordModels';
import { DataExport, DailyPlan, DaySummary, DictionaryBook, GlowRecord, MasteredWord, PracticeResult,
  ReviewRecord, Word, WordIdentity, WordProgress } from '../model/AppModels';
import { planFields, progressFields } from '../repository/LearningRows';

function wordRow(word: Word): string[] {
  return [String(word.id), word.word, word.phonetic, word.meaning, word.example, word.translation, word.sourceBookId];
}

// Keep typical review fragments below 64 KiB in the native runtime.
const PAGE_ROWS: number = 128;

/** Use the original model instances, with a bounded number of records per native call. */
export class BackupEncoder {
  private parts: string[] = [];
  private pages: Map<string, string[]> = new Map<string, string[]>();
  private pageBytes: number = 0;
  private limit: number;

  constructor(limit: number = Number.MAX_SAFE_INTEGER) { this.limit = limit; }

  private page(fields: string[]): string {
    const encoded = core.transform('backupPage', fields);
    this.pageBytes += Number(encoded[1]);
    if (this.pageBytes > this.limit) { throw new Error('学习备份超过 20 MB，暂时无法导出完整备份'); }
    return encoded[0];
  }

  // Read one row ahead so a page ending at exactly the page limit gets the final suffix.
  capture(key: string, rows: DatabaseRows): void {
    const pages: string[] = [];
    let count = 0;
    try {
      let more = rows.goToNextRow();
      while (more) {
        const fields = [key, String(count), '0'];
        do {
          if (key === 'records') {
            fields.push(String(rows.getLong('id')), String(rows.getLong('word_id')), String(rows.getLong('result')),
              String(rows.getLong('review_at')), String(rows.getLong('response_ms')), rows.getString('item_type'),
              String(rows.getLong('previous_level')), String(rows.getLong('next_level')),
              String(rows.getLong('previous_strength')), String(rows.getLong('next_strength')));
          } else if (key === 'practiceAttempts') {
            fields.push(rows.getString(0), String(rows.getLong(1)), rows.getString(2), rows.getLong(3) === 1 ? '1' : '0',
              rows.getLong(4) === 1 ? '1' : '0', String(rows.getLong(5)), String(rows.getLong(6)));
          } else if (key === 'sentenceRecallAttempts') {
            fields.push(rows.getString(0), rows.getString(1), rows.getLong(2) === 1 ? '1' : '0',
              rows.getLong(3) === 1 ? '1' : '0', String(rows.getLong(4)), String(rows.getLong(5)));
          } else { throw new Error('备份数据类型无效'); }
          count++;
          more = rows.goToNextRow();
        } while (more && count % PAGE_ROWS !== 0);
        if (!more) { fields[2] = '1'; }
        pages.push(this.page(fields));
      }
    } finally { rows.close(); }
    this.pages.set(key, pages);
  }

  private rows<T>(key: string, rows: T[], encode: (row: T) => string[]): void {
    for (let offset = 0; offset < rows.length; offset += PAGE_ROWS) {
      const fields = [key, String(offset), offset + PAGE_ROWS >= rows.length ? '1' : '0'];
      const end = Math.min(rows.length, offset + PAGE_ROWS);
      for (let i = offset; i < end; i++) {
        for (const value of encode(rows[i])) { fields.push(value); }
      }
      this.parts.push(this.page(fields));
    }
  }

  private books(books: DictionaryBook[]): void {
    for (let i = 0; i < books.length; i++) {
      const book = books[i];
      this.parts.push(core.transform('backupBook', [String(i), book.id, book.name, book.category, book.description])[0]);
      this.rows('bookWords', book.words, wordRow);
      this.parts.push(']\n    }');
    }
    if (books.length > 0) { this.parts.push('\n  '); }
  }

  private section(key: string, data: DataExport): void {
    const pages = this.pages.get(key);
    if (pages) {
      for (const page of pages) { this.parts.push(page); }
      return;
    }
    switch (key) {
      case 'wordIdentities':
        this.rows(key, data.wordIdentities, (w: WordIdentity) => [String(w.id), w.word]); break;
      case 'words': this.rows(key, data.words, wordRow); break;
      case 'masteredWords':
        this.rows(key, data.masteredWords, (m: MasteredWord) => [String(m.wordId), String(m.firstMasteredAt)]); break;
      case 'books': this.books(data.books); break;
      case 'progress': this.rows<WordProgress>(key, data.progress, progressFields); break;
      case 'records':
        this.rows(key, data.records, (r: ReviewRecord) => [String(r.id), String(r.wordId), String(r.result),
          String(r.reviewAt), String(r.responseMs), r.itemType, String(r.previousLevel), String(r.nextLevel),
          String(r.previousStrength), String(r.nextStrength)]); break;
      case 'plans': this.rows<DailyPlan>(key, data.plans, planFields); break;
      case 'days':
        this.rows(key, data.days, (d: DaySummary) => [d.date, String(d.newCount), String(d.reviewCount),
          String(d.knownCount), String(d.totalCount), String(d.durationMs), d.glowing ? '1' : '0']); break;
      case 'practiceResults':
        this.rows(key, data.practiceResults, (r: PracticeResult) => [String(r.id), r.mode, String(r.correct),
          String(r.total), String(r.durationMs), String(r.completedAt)]); break;
      case 'glowRecords':
        this.rows(key, data.glowRecords, (g: GlowRecord) => [g.date, g.earnedOn, g.reason]); break;
      case 'practiceAttempts':
        this.rows(key, data.practiceAttempts, (a: PracticeAttempt) => [a.id, String(a.wordId), a.mode, a.correct ? '1' : '0',
          a.hinted ? '1' : '0', String(a.durationMs), String(a.recordedAt)]); break;
      case 'sentences':
        this.rows(key, data.sentences, (s: SentenceMemory) => [s.id, String(s.wordId), String(s.articleId),
          s.articleTitle, s.paragraphKey, s.sentence, s.note, String(s.createdAt), s.targetText, String(s.targetStart),
          s.recallEnabled ? '1' : '0']); break;
      case 'sentenceRecallAttempts':
        this.rows(key, data.sentenceRecallAttempts, (a: SentenceRecallAttempt) => [a.id, a.sentenceId,
          a.correct ? '1' : '0', a.hinted ? '1' : '0', String(a.durationMs), String(a.recordedAt)]); break;
      case 'pendingWords':
        this.rows(key, data.pendingWords, (d: PendingWordDraft) => [d.id, d.spelling, d.sentence, String(d.articleId),
          d.articleTitle, d.paragraphKey, d.targetText, String(d.targetStart), String(d.createdAt)]); break;
      case 'articles': this.rows(key, data.articles, (a: Article) => [JSON.stringify(a, null, 2)]); break;
      case 'readingProgress':
        this.rows(key, data.readingProgress, (r: ReadingProgress) => [JSON.stringify(r, null, 2)]); break;
      case 'end': break;
      default: throw new Error('备份数据类型无效');
    }
  }

  static encode(data: DataExport): string {
    return new BackupEncoder().finish(data).join('');
  }

  finish(data: DataExport): string[] {
    const plan = core.transform('backupLayout', [data.format, String(data.version), String(data.dictionaryVersion),
      data.compact ? '1' : '0', String(data.exportedAt), JSON.stringify(data.settings, null, 2),
      JSON.stringify(data.session, null, 2)]);
    for (let i = 0; i < plan.length; i += 2) {
      this.parts.push(plan[i + 1]);
      this.section(plan[i], data);
    }
    return this.parts;
  }
}
