import { DailyPlan, DaySummary, ReviewRecord, StudySession, Word, WordProgress } from '../model/AppModels';
import { DatabaseRows } from './DatabaseRows';
import { DatabaseTransaction } from './DatabaseManager';

export async function wordIdentities(store: DatabaseTransaction): Promise<Map<string, number>> {
  const identities = new Map<string, number>();
  const rows = await store.querySql('SELECT id,word FROM word');
  try {
    while (rows.goToNextRow()) {
      identities.set(rows.getString(1).trim().toLowerCase(), rows.getLong(0));
    }
  } finally {
    rows.close();
  }
  return identities;
}

export async function writeSession(store: DatabaseTransaction, session: StudySession): Promise<void> {
  await store.executeSql('INSERT OR REPLACE INTO study_session(id,payload) VALUES(1,?)', [JSON.stringify(session)]);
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
