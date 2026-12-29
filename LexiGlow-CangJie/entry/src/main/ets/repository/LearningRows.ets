import * as core from 'liblexiglow.so';
import { DailyPlan, DaySummary, ReviewUndo, ReviewRecord, StudySession, Word, WordProgress } from '../model/AppModels';
import { DatabaseRows } from './DatabaseRows';
import { DatabaseTransaction } from './DatabaseManager';

export async function dictionaryRows(store: DatabaseTransaction, key: string, arg: string = ''): Promise<DatabaseRows> {
  return store.queryPlan(core.transform('dictionaryRead', [key, arg]));
}

export async function wordIdentities(store: DatabaseTransaction): Promise<Map<string, number>> {
  const identities = new Map<string, number>();
  await loadIdentities(store, identities);
  return identities;
}

export async function loadIdentities(store: DatabaseTransaction, identities: Map<string, number>,
  after?: number): Promise<number> {
  const rows = after === undefined ? await dictionaryRows(store, 'all') :
    await dictionaryRows(store, 'added', String(after));
  let last = after ?? 0;
  const words: string[] = [];
  const ids: number[] = [];
  const flush = (): void => {
    const keys = core.transform('identityKeys', words);
    for (let i = 0; i < keys.length; i++) { identities.set(keys[i], ids[i]); }
    words.length = 0;
    ids.length = 0;
  };
  try {
    while (rows.goToNextRow()) {
      words.push(rows.getString(1));
      const id = rows.getLong(0);
      last = Math.max(last, id);
      ids.push(id);
      if (ids.length === 2048) { flush(); }
    }
    if (ids.length > 0) { flush(); }
  } finally {
    rows.close();
  }
  return last;
}

export function progressFields(p: WordProgress): string[] {
  return [String(p.wordId), String(p.strength), String(p.level), String(p.nextReviewAt), String(p.lastReviewAt),
    String(p.reviewCount), String(p.wrongCount), p.favorite ? '1' : '0', p.isNewWord ? '1' : '0',
    String(p.hesitationCount), String(p.lastResponseMs), String(p.consecutiveFailures), String(p.consecutiveKnown)];
}

export function planFields(p: DailyPlan): string[] {
  return [p.date, String(p.newTarget), String(p.reviewTarget), String(p.newDone), String(p.reviewDone),
    String(p.estimatedMinutes), p.budget, String(p.backlogCount)];
}

export function undoFields(undo: ReviewUndo): string[] {
  const d = undo.day;
  const g = undo.glow;
  const fields: string[] = [String(undo.recordId), String(undo.wordId), undo.date, undo.glowDate,
    undo.mastered ? '1' : '0', undo.sessionExists ? JSON.stringify(undo.session) : ''];
  return fields.concat(undo.progress ? progressFields(undo.progress) : new Array<string>(13).fill(''),
    undo.plan ? planFields(undo.plan) : new Array<string>(8).fill(''),
    d ? [d.date, String(d.newCount), String(d.reviewCount), String(d.knownCount), String(d.totalCount),
      String(d.durationMs)] : new Array<string>(6).fill(''), g ? [g.date, g.earnedOn, g.reason] : ['', '', '']);
}

export function readWord(rows: DatabaseRows): Word {
  const word = new Word();
  word.id = rows.getLong('id');
  word.word = rows.getString('word');
  word.phonetic = rows.getString('phonetic');
  word.meaning = rows.getString('meaning');
  word.example = rows.getString('example');
  word.translation = rows.getString('translation');
  const sourceColumn = rows.columnNames.indexOf('source_book_id');
  if (sourceColumn >= 0) {
    word.sourceBookId = rows.getString(sourceColumn);
  }
  return word;
}

export function readProgress(rows: DatabaseRows): WordProgress {
  const progress = new WordProgress();
  progress.wordId = rows.getLong('word_id');
  progress.strength = rows.getLong('strength');
  progress.level = rows.getLong('level');
  progress.nextReviewAt = rows.getLong('next_review_at');
  progress.lastReviewAt = rows.getLong('last_review_at');
  progress.reviewCount = rows.getLong('review_count');
  progress.wrongCount = rows.getLong('wrong_count');
  progress.favorite = rows.getLong('favorite') === 1;
  progress.isNewWord = rows.getLong('is_new_word') === 1;
  progress.hesitationCount = rows.getLong('hesitation_count');
  progress.lastResponseMs = rows.getLong('last_response_ms');
  progress.consecutiveFailures = rows.getLong('consecutive_failures');
  progress.consecutiveKnown = rows.getLong('consecutive_known');
  return progress;
}

export function readDay(rows: DatabaseRows): DaySummary {
  const day = new DaySummary();
  day.date = rows.getString('date');
  day.newCount = rows.getLong('new_count');
  day.reviewCount = rows.getLong('review_count');
  day.knownCount = rows.getLong('known_count');
  day.totalCount = rows.getLong('total_count');
  day.durationMs = rows.getLong('duration_ms');
  return day;
}

export function readPlan(rows: DatabaseRows): DailyPlan {
  const plan = new DailyPlan();
  plan.date = rows.getString('date');
  plan.newTarget = rows.getLong('new_target');
  plan.reviewTarget = rows.getLong('review_target');
  plan.newDone = rows.getLong('new_done');
  plan.reviewDone = rows.getLong('review_done');
  plan.estimatedMinutes = rows.getLong('estimated_minutes');
  plan.budget = rows.getString('budget');
  plan.backlogCount = rows.getLong('backlog_count');
  return plan;
}

export function readRecord(rows: DatabaseRows): ReviewRecord {
  const record = new ReviewRecord();
  record.itemType = rows.getString('item_type');
  record.id = rows.getLong('id');
  record.wordId = rows.getLong('word_id');
  record.result = rows.getLong('result');
  record.reviewAt = rows.getLong('review_at');
  record.responseMs = rows.getLong('response_ms');
  record.previousLevel = rows.getLong('previous_level');
  record.nextLevel = rows.getLong('next_level');
  record.previousStrength = rows.getLong('previous_strength');
  record.nextStrength = rows.getLong('next_strength');
  return record;
}
