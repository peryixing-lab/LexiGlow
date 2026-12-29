import * as core from 'liblexiglow.so';
import { DailyPlan, PlanAdvice, ReviewResult, WordProgress } from '../model/AppModels';
import { dayStart } from '../utils/TimeUtils';

export function baseIntervalMinutes(level: number): number {
  return core.interval([Math.floor(level)])[0];
}

// Keep the RDB identity and user flags on the host. Scheduling is pure Cangjie.
export function scheduleReview(previous: WordProgress, result: ReviewResult, now: number,
  responseMs: number = 0): WordProgress {
  const ms = Number.isFinite(responseMs) ? Math.trunc(responseMs) : 0;
  const fields = core.review([previous.strength, previous.level, previous.lastReviewAt,
    previous.reviewCount, previous.wrongCount, previous.hesitationCount, previous.consecutiveFailures,
    previous.consecutiveKnown, result, now, Math.min(Number.MAX_SAFE_INTEGER, Math.max(Number.MIN_SAFE_INTEGER, ms))]);
  const next = new WordProgress();
  next.wordId = previous.wordId;
  next.favorite = previous.favorite;
  next.isNewWord = previous.isNewWord;
  next.strength = fields[0];
  next.level = fields[1];
  next.lastReviewAt = fields[2];
  next.reviewCount = fields[3];
  next.wrongCount = fields[4];
  next.hesitationCount = fields[5];
  next.consecutiveFailures = fields[6];
  next.consecutiveKnown = fields[7];
  next.nextReviewAt = fields[8];
  next.lastResponseMs = fields[9];
  return next;
}

export function dailyReviewQuota(backlog: number, budget: string): number {
  return core.quota([backlog, budget === 'busy' ? 1 : (budget === 'free' ? 2 : 0)])[0];
}

export function updatePlan(plan: DailyPlan, due: number, available: number, dailyTarget: number): void {
  const fields = core.plan([plan.newDone, plan.reviewDone, plan.backlogCount, due, available, dailyTarget]);
  plan.newTarget = fields[0];
  plan.reviewTarget = fields[1];
  plan.backlogCount = fields[2];
  plan.estimatedMinutes = fields[3];
}

export class SessionLimits {
  review: number;
  fresh: number;
  mistakes: number;

  static modeCode(mode: string): number {
    return Number(core.transform('startStudy', [mode, '', '0', '0'])[0]);
  }

  constructor(plan: DailyPlan, code: number, hasDue: boolean) {
    const fields = core.session([plan.newTarget, plan.reviewTarget, plan.newDone, plan.reviewDone, code, hasDue ? 1 : 0]);
    this.review = fields[0];
    this.fresh = fields[1];
    this.mistakes = fields[2];
  }
}

// Local calendar handling and display copy stay on HarmonyOS.
export function examPlanAdvice(examDate: string, remainingWords: number, dailyTarget: number,
  now: number = Date.now()): PlanAdvice {
  const advice = new PlanAdvice();
  const match = /^(\d{4})-(\d{2})-(\d{2})$/.exec(examDate);
  if (!match) { return advice; }
  const date = new Date(Number(match[1]), Number(match[2]) - 1, Number(match[3]));
  if (date.getFullYear() !== Number(match[1]) || date.getMonth() !== Number(match[2]) - 1 ||
    date.getDate() !== Number(match[3])) { return advice; }
  const days = Math.round((date.getTime() - dayStart(now)) / 86400000);
  advice.daysRemaining = days;
  if (days < 0) {
    advice.message = '目标日期已过，可以按自己的节奏继续巩固。';
    return advice;
  }
  const fields = core.exam([days, remainingWords, dailyTarget]);
  advice.suggestedNewTarget = fields[0];
  advice.mode = ['stable', 'accelerated', 'sprint'][fields[1]];
  advice.message = advice.mode === 'sprint' ? '冲刺建议：优先巩固弱词，再安排可承受的新词量。' :
    (advice.mode === 'accelerated' ? '加速建议：有空时适当增加新词，并保留复习时间。' : '平稳建议：保持当前节奏，逐日巩固。');
  return advice;
}
