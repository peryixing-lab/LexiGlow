import { sessionReviews } from '../service/HomePageState';
import { originalSentenceSelection } from './SentenceRecallUtils';
import * as core from 'liblexiglow.so';
import { PracticeAttempt, PracticeRecommendation, SkillEvidence } from '../model/ExperienceModels';
import { dayStart } from './TimeUtils';
import { StudySession, ReviewRecord } from '../model/AppModels';

export function experienceId(prefix: string): string {
  return `${prefix}_${Date.now()}_${Math.floor(Math.random() * 1000000000)}`;
}

export function practiceLabel(mode: string): string {
  if (mode === 'meaning') { return '认义'; }
  if (mode === 'dictation') { return '听音写词'; }
  if (mode === 'spelling') { return '拼写'; }
  return '语境';
}

const PRACTICE_MODES: string[] = ['dictation', 'spelling', 'cloze', 'meaning'];

// The repository returns at most 1,000 attempts in reverse chronological order.
// Batch them with this session's records to avoid one native call per question.
function practiceSnapshot(attempts: PracticeAttempt[], current: ReviewRecord[], now: number): number[] {
  const rows = new Float64Array((attempts.length + current.length) * 5);
  let i = 0;
  for (const attempt of attempts) {
    const mode = PRACTICE_MODES.indexOf(attempt.mode);
    if (mode < 0) { continue; }
    rows[i++] = attempt.wordId;
    rows[i++] = mode;
    rows[i++] = attempt.correct ? 1 : 0;
    rows[i++] = attempt.hinted ? 1 : 0;
    rows[i++] = now - attempt.recordedAt;
  }
  for (const record of current) {
    rows[i++] = record.wordId;
    rows[i++] = 4;
    rows[i++] = record.result;
    rows[i++] = record.responseMs;
    rows[i++] = 0;
  }
  return core.practice(rows.subarray(0, i));
}

export function skillEvidence(attempts: PracticeAttempt[]): SkillEvidence[] {
  const snapshot = practiceSnapshot(attempts, [], Date.now());
  return ['meaning', 'dictation', 'spelling', 'cloze'].map((mode: string): SkillEvidence => {
    const offset = 3 * PRACTICE_MODES.indexOf(mode);
    const evidence = new SkillEvidence();
    evidence.mode = mode;
    evidence.label = practiceLabel(mode);
    evidence.total = snapshot[offset];
    evidence.correct = snapshot[offset + 1];
    evidence.hinted = snapshot[offset + 2];
    return evidence;
  });
}

export function recommendPractice(attempts: PracticeAttempt[], session: StudySession,
  records: ReviewRecord[], now: number = Date.now()): PracticeRecommendation {
  const recommendation = new PracticeRecommendation();
  const current = sessionReviews(session, records, dayStart(now), now);
  const snapshot = practiceSnapshot(attempts, current, now);
  const mode = snapshot[12];
  if (mode === 4) {
    recommendation.wordIds = snapshot.slice(13);
    recommendation.mode = 'meaning';
    recommendation.title = '把刚才犹豫的词，再回忆一次';
    recommendation.reason = '本轮有 ' + recommendation.wordIds.length + ' 个词需要再巩固，试着写出一个中文意思。';
  } else if (mode >= 0 && mode < PRACTICE_MODES.length) {
    recommendation.wordIds = snapshot.slice(13);
    recommendation.mode = PRACTICE_MODES[mode];
    recommendation.title = '再练一下' + practiceLabel(recommendation.mode);
    recommendation.reason = '这 ' + recommendation.wordIds.length + ' 个词近 7 天在这类练习中至少答错过两次。练习可随时跳过。';
  }
  return recommendation;
}

/** Locate the clicked occurrence in its original line, including repeated words. */
export function originalSentence(body: string, paragraphKey: string, tokenStart: number): string {
  return originalSentenceSelection(body, paragraphKey, tokenStart).sentence;
}
