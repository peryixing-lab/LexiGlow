import * as core from 'liblexiglow.so';
import { StudySession, ReviewRecord } from '../model/AppModels';

export function historyWords(session: StudySession): string[] {
  const ids: string[] = [];
  for (const item of session.items.slice(0, session.index)) { ids.push(String(item.word.id)); }
  return ids;
}

export function sessionReviews(session: StudySession, records: ReviewRecord[], day: number, now: number): ReviewRecord[] {
  const ids = historyWords(session);
  const fields = [String(day), String(session.startedAt), String(now), String(ids.length)].concat(ids);
  for (const row of records) { fields.push(String(row.wordId), String(row.reviewAt)); }
  return core.transform('sessionReviews', fields).map((index: string) => records[Number(index)]);
}
