import { SentenceMemory, SentenceRecallAttempt } from '../model/ExperienceModels';
import * as core from 'liblexiglow.so';

export class SentenceRecallTarget {
  text: string = '';
  start: number = -1;
  constructor(text: string, start: number) { this.text = text; this.start = start; }
}

export class OriginalSentenceSelection {
  sentence: string = '';
  targetText: string = '';
  targetStart: number = -1;
}

/** UTF-16 offsets match ArticleToken.start and string.slice, including repeated words. */
export function originalSentenceSelection(body: string, paragraphKey: string, tokenStart: number): OriginalSentenceSelection {
  const selection = new OriginalSentenceSelection();
  const line = body.split('\n')[Number(paragraphKey.split(':')[0])] || '';
  const data = core.transform('sentence', [line, String(tokenStart)]);
  selection.sentence = data[2] + line.slice(Number(data[0]), Number(data[1])).trim() + data[3];
  selection.targetText = data[4];
  selection.targetStart = Number(data[5]);
  return selection;
}

export function sentenceTargetChoices(sentence: string): SentenceRecallTarget[] {
  const data = core.transform('targets', [sentence]);
  const result: SentenceRecallTarget[] = [];
  for (let i = 0; i < data.length; i += 2) {
    result.push(new SentenceRecallTarget(data[i], Number(data[i + 1])));
  }
  return result;
}

function targetFields(item: SentenceMemory): string[] {
  return [item.sentence, item.targetText || '', String(item.targetStart)];
}

export function hasSentenceTarget(item: SentenceMemory): boolean {
  return core.transform('validTarget', targetFields(item))[0] === '1';
}

export function maskedMemorySentence(item: SentenceMemory): string {
  const spans = core.transform('mask', targetFields(item));
  let offset = 0;
  let result = '';
  for (const span of spans) {
    const start = Number(span);
    result += item.sentence.slice(offset, start) + '_____';
    offset = start + item.targetText.length;
  }
  return result + item.sentence.slice(offset);
}

export function sentenceRecallMatches(target: string, answer: string): boolean {
  return core.transform('recallMatches', [target, answer])[0] === '1';
}

function localDay(ms: number): string {
  const date = new Date(ms);
  return String(Date.UTC(date.getFullYear(), date.getMonth(), date.getDate()) / 86400000);
}

export function recommendedSentenceMemories(memories: SentenceMemory[], attempts: SentenceRecallAttempt[],
  now: number = Date.now(), limit: number = 5): SentenceMemory[] {
  // Keep one record per sentence across batch boundaries. The collection
  // holds at most 5,000 sentences, while history can contain 300,000 rows.
  const batchSize = 8192;
  let latest: SentenceRecallAttempt[] = [];
  for (let offset = 0; offset < attempts.length; offset += batchSize) {
    const chunk = latest.concat(attempts.slice(offset, offset + batchSize));
    const batch: string[] = [String(now)];
    for (const item of chunk) { batch.push(item.sentenceId, String(item.recordedAt)); }
    latest = core.transform('recentRecalls', batch).map((position: string) => chunk[Number(position)]);
  }
  const rows: string[] = [String(now), localDay(now), String(Math.floor(limit)), String(latest.length)];
  for (const attempt of latest) {
    rows.push(attempt.sentenceId, String(attempt.recordedAt), localDay(attempt.recordedAt),
      attempt.correct ? '1' : '0', attempt.hinted ? '1' : '0');
  }
  // Preserve the platform's localeCompare tie-break without changing the input array.
  const ordered = memories.slice().sort((a: SentenceMemory, b: SentenceMemory) => a.id.localeCompare(b.id));
  for (const item of ordered) {
    rows.push(item.id, String(item.createdAt), localDay(item.createdAt), item.recallEnabled ? '1' : '0',
      item.sentence, item.targetText || '', String(item.targetStart));
  }
  return core.transform('sentenceQueue', rows).map((index: string) => ordered[Number(index)]);
}
