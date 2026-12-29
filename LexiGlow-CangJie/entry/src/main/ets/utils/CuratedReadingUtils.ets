import * as core from 'liblexiglow.so';
import { ReadingRecommendation } from '../model/ArticleModels';

export const READING_LEVELS: string[] = ['全部', '入门', '基础', '进阶'];
export const READING_TOPICS: string[] = ['全部', '生活', '校园', '工作'];

/** Internal editorial groups describe the text, not a measured learner ability. */
export function filterReadingRecommendations(items: ReadingRecommendation[], level: string,
  topic: string): ReadingRecommendation[] {
  const fields: string[] = [level, topic];
  for (const item of items) { fields.push(item.article.level, item.article.topic); }
  return core.transform('readingFilter', fields).map((index: string) => items[Number(index)]);
}

export function readingRecommendationReason(item: ReadingRecommendation): string {
  return core.transform('readingReason', [item.reason, item.completed ? '1' : '0',
    String(item.paragraphIndex), String(item.learnedCount)])[0];
}
