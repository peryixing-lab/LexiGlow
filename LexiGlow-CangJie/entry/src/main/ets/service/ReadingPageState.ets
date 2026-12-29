import * as core from 'liblexiglow.so';
import { Article } from '../model/ArticleModels';
import { SentenceMemory } from '../model/ExperienceModels';
import { PendingWordDraft } from '../model/PendingWordModels';
import { OriginalSentenceSelection, SentenceRecallTarget } from '../utils/SentenceRecallUtils';
import { experienceId } from '../utils/ExperienceUtils';

export function readingStep(action: string, values: string[]): string[] {
  return core.transform('readingPage', [action].concat(values));
}

export function pendingSelection(article: Article, key: string, spelling: string,
  selection: OriginalSentenceSelection): PendingWordDraft {
  const draft = new PendingWordDraft();
  draft.id = experienceId('pending');
  draft.spelling = spelling;
  draft.sentence = selection.sentence;
  draft.targetText = selection.targetText;
  draft.targetStart = selection.targetStart;
  draft.articleId = article.id;
  draft.articleTitle = article.title;
  draft.paragraphKey = key;
  draft.createdAt = Date.now();
  return draft;
}

export class LinkedSentence {
  memory: SentenceMemory;
  saved: boolean;
  constructor(memory: SentenceMemory, saved: boolean) {
    this.memory = memory;
    this.saved = saved;
  }
}

export function linkSentence(article: Article, key: string, wordId: number,
  selection: OriginalSentenceSelection, memories: SentenceMemory[]): LinkedSentence {
  const fields = ['link', String(article.id), key, selection.sentence];
  for (const item of memories) { fields.push(String(item.articleId), item.paragraphKey, item.sentence); }
  const index = Number(core.transform('readingPage', fields)[0]);
  const memory = index >= 0 ? memories[index] : new SentenceMemory();
  if (index < 0) {
    memory.id = experienceId('sentence');
    memory.wordId = wordId;
    memory.articleId = article.id;
    memory.articleTitle = article.title;
    memory.paragraphKey = key;
    memory.sentence = selection.sentence;
    memory.createdAt = Date.now();
  }
  memory.targetText = selection.targetText;
  memory.targetStart = selection.targetStart;
  return new LinkedSentence(memory, index >= 0);
}

export function noteRows(memories: SentenceMemory[], query: string, source: string,
  practice: boolean = false): SentenceMemory[] {
  if (!practice && !query.trim() && !source) { return memories.slice(); }
  const fields = [practice ? 'practice' : 'filter', query.trim(), source];
  for (const item of memories) {
    fields.push(item.articleTitle, item.sentence, item.note, item.targetText, String(item.targetStart));
  }
  return core.transform('readingPage', fields).map((row: string) => memories[Number(row)]);
}

export function noteChoices(sentence: string, query: string): SentenceRecallTarget[] {
  const rows = readingStep('choices', [sentence, query.trim()]);
  const result: SentenceRecallTarget[] = [];
  for (let i = 0; i < rows.length; i += 2) {
    result.push(new SentenceRecallTarget(rows[i], Number(rows[i + 1])));
  }
  return result;
}

export function noteTarget(item: SentenceMemory, target?: SentenceRecallTarget): SentenceMemory {
  const copy = JSON.parse(JSON.stringify(item)) as SentenceMemory;
  if (target) {
    copy.targetText = target.text;
    copy.targetStart = target.start;
    copy.recallEnabled = true;
  } else {
    copy.recallEnabled = !item.recallEnabled;
  }
  return copy;
}
