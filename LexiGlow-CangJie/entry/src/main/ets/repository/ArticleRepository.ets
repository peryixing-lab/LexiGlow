import * as core from 'liblexiglow.so';
import { DatabaseRows } from './DatabaseRows';
import { relationalStore } from '@kit.ArkData';
import { Article, ArticleSummary } from '../model/ArticleModels';
import { articleWordCandidates, normalizeArticleBody } from '../utils/ArticleTokenizer';
import { DatabaseManager, DatabaseTransaction } from './DatabaseManager';

/** Shares the learning connection and mutation queue; the 20-article limit is checked inside the write transaction. */
export class ArticleRepository {
  private database: DatabaseManager;
  private candidates: (spelling: string) => string[];
  constructor(database: DatabaseManager, candidates: (spelling: string) => string[] = articleWordCandidates) {
    this.database = database; this.candidates = candidates;
  }

  async list(): Promise<ArticleSummary[]> {
    const rows = await DatabaseRows.query(this.database.getStore(),
      'SELECT id,title,LENGTH(body) AS character_count,created_at FROM article ORDER BY created_at DESC,id DESC LIMIT 20');
    const articles: ArticleSummary[] = [];
    try {
      while (rows.goToNextRow()) {
        const article = new ArticleSummary();
        article.id = rows.getLong(0); article.title = rows.getString(1);
        article.characterCount = rows.getLong(2); article.createdAt = rows.getLong(3);
        articles.push(article);
      }
    } finally { rows.close(); }
    return articles;
  }

  async get(id: number): Promise<Article | undefined> {
    if (!Number.isInteger(id) || id <= 0) { return undefined; }
    const rows = await DatabaseRows.query(this.database.getStore(), 'SELECT id,title,body,created_at FROM article WHERE id=?', [id]);
    try {
      if (!rows.goToFirstRow()) { return undefined; }
      const article = new Article();
      article.id = rows.getLong(0); article.title = rows.getString(1); article.body = rows.getString(2);
      article.characterCount = article.body.length; article.createdAt = rows.getLong(3);
      return article;
    } finally { rows.close(); }
  }

  async save(title: string, body: string, now: number = Date.now()): Promise<number> {
    const content = normalizeArticleBody(body);
    let id = 0;
    await this.database.transaction(async (store: DatabaseTransaction) => {
      const count = await store.querySql('SELECT COUNT(*) FROM article');
      let total = 0;
      try { if (count.goToFirstRow()) { total = count.getLong(0); } }
      finally { count.close(); }
      await store.applyPlan(core.transform('saveArticle', [title, content, String(now), String(total)]));
      const inserted = await store.querySql('SELECT last_insert_rowid()');
      try { if (inserted.goToFirstRow()) { id = inserted.getLong(0); } } finally { inserted.close(); }
    });
    return id;
  }

  async remove(id: number): Promise<void> {
    if (!Number.isInteger(id) || id <= 0) { throw new Error('文章编号无效'); }
    await this.database.transaction(async (store: DatabaseTransaction) => {
      await store.applyPlan(core.transform('removeArticle', [String(id)]));
    });
  }

  async learnedSpellings(spellings: string[]): Promise<string[]> {
    const matched = new Set<string>();
    // Small bounded queries keep all imported/curated inputs below SQLite's parameter limit.
    for (let start = 0; start < spellings.length; start += 80) {
      const chunk = spellings.slice(start, start + 80);
      const forms = chunk.map((word: string) => this.candidates(word));
      const candidates = Array.from(new Set<string>(forms.flat()));
      if (candidates.length === 0) { continue; }
      const rows = await DatabaseRows.query(this.database.getStore(),
        `SELECT w.word FROM word w JOIN word_progress p ON p.word_id=w.id WHERE p.review_count>0 AND w.word COLLATE NOCASE IN (${candidates.map(() => '?').join(',')})`, candidates);
      const fields: string[] = [String(forms.length)];
      for (const options of forms) { fields.push(options.join('\n')); }
      try { while (rows.goToNextRow()) { fields.push(rows.getString(0), '1'); } } finally { rows.close(); }
      const result = core.transform('paragraphMatches', fields);
      for (let i = 0; i < result.length; i += 2) { matched.add(chunk[Number(result[i])]); }
    }
    return Array.from(matched);
  }

  /** One bounded IN query per rendered paragraph, including regular-form candidates. */
  async paragraphStrengths(spellings: string[]): Promise<Map<string, number>> {
    const candidates = new Set<string>();
    const unique = Array.from(new Set<string>(spellings));
    const fields: string[] = [String(unique.length)];
    for (const spelling of unique) {
      const options = this.candidates(spelling);
      fields.push(options.join('\n'));
      for (const candidate of options) { candidates.add(candidate); }
    }
    const strengths = new Map<string, number>();
    const values: relationalStore.ValueType[] = [];
    candidates.forEach((candidate: string) => { values.push(candidate); });
    if (values.length === 0) { return strengths; }
    // Paragraphs are capped at 160 tokens (at most 80 words). Each word has at most 6 candidates.
    if (values.length > 900) { throw new Error('文章段落过长，请重新载入'); }
    const placeholders = values.map(() => '?').join(',');
    const rows = await DatabaseRows.query(this.database.getStore(),
      `SELECT w.word,COALESCE(p.strength,0) FROM word w LEFT JOIN word_progress p ON w.id=p.word_id WHERE w.word COLLATE NOCASE IN (${placeholders})`, values);
    try {
      while (rows.goToNextRow()) { fields.push(rows.getString(0), String(rows.getLong(1))); }
    } finally { rows.close(); }
    const result = core.transform('paragraphMatches', fields);
    for (let i = 0; i < result.length; i += 2) {
      strengths.set(unique[Number(result[i])], Number(result[i + 1]));
    }
    return strengths;
  }
}
