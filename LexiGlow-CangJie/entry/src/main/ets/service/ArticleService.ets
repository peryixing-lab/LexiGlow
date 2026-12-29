import * as core from 'liblexiglow.so';
import { curatedArticles } from '../data/CuratedArticles';
import { articleParagraphs } from '../utils/ArticleTokenizer';
import { ExperienceService } from './ExperienceService';
import { common } from '@kit.AbilityKit';
import { Article, ArticleSummary, ReadingRecommendation } from '../model/ArticleModels';
import { Word } from '../model/AppModels';
import { DatabaseManager } from '../repository/DatabaseManager';
import { ArticleRepository } from '../repository/ArticleRepository';
import { readingRecommendationReason } from '../utils/CuratedReadingUtils';
import { LearningService } from './LearningService';

export class ArticleService {
  private static instance: ArticleService = new ArticleService();
  private repository: ArticleRepository | undefined = undefined;
  static getInstance(): ArticleService { return ArticleService.instance; }

  initialize(_context: common.Context, database: DatabaseManager): void {
    this.repository = new ArticleRepository(database,
      (spelling: string): string[] => LearningService.getInstance().lookupSpellings(spelling));
  }

  private getRepository(): ArticleRepository {
    if (!this.repository) { throw new Error('文章库尚未初始化，请重新打开词萤'); }
    return this.repository;
  }

  list(): Promise<ArticleSummary[]> { return this.getRepository().list(); }
  async get(id: number): Promise<Article | undefined> {
    return id < 0 ? curatedArticles().find((article: Article) => article.id === id) : this.getRepository().get(id);
  }

  async recommendations(): Promise<ReadingRecommendation[]> {
    const result: ReadingRecommendation[] = [];
    const rank: string[] = [];
    for (const article of curatedArticles()) {
      const recommendation = new ReadingRecommendation(); recommendation.article = article;
      const words = core.transform('readingWords', [article.body]);
      const learned = await this.getRepository().learnedSpellings(words);
      const summary = core.transform('readingSummary', [String(words.length)].concat(words, learned));
      recommendation.totalWords = words.length;
      recommendation.learnedCount = learned.length;
      recommendation.coverage = Number(summary[0]);
      recommendation.focusWords = summary.slice(1);
      const progress = await ExperienceService.getInstance().reading(article.id);
      recommendation.completed = progress.completed; recommendation.paragraphIndex = progress.paragraphIndex;
      recommendation.reason = readingRecommendationReason(recommendation);
      rank.push(String(article.id), article.level, article.topic, progress.completed ? '1' : '0',
        String(progress.paragraphIndex), summary[0], String(progress.updatedAt));
      result.push(recommendation);
    }
    return core.transform('readingOrder', rank).map((index: string) => result[Number(index)]);
  }

  async savePosition(articleId: number, paragraphIndex: number): Promise<void> {
    const article = await this.get(articleId); if (!article) { return; }
    const last = articleParagraphs(article.body).length - 1;
    await ExperienceService.getInstance().savePosition(articleId, Math.max(0, Math.min(last, paragraphIndex)));
  }
  save(title: string, body: string): Promise<number> { return this.getRepository().save(title, body); }
  remove(id: number): Promise<void> { return this.getRepository().remove(id); }
  paragraphStrengths(spellings: string[]): Promise<Map<string, number>> {
    return this.getRepository().paragraphStrengths(spellings);
  }

  async lookup(spelling: string): Promise<Word | undefined> {
    return (await this.lookupCandidates(spelling))[0];
  }

  lookupCandidates(spelling: string): Promise<Word[]> {
    return LearningService.getInstance().lookupCandidates(spelling);
  }

}
