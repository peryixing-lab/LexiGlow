import * as core from 'liblexiglow.so';
import { DailyPlan } from '../model/AppModels';

function progress(plan: DailyPlan): number[] {
  return core.progress([plan.newTarget, plan.reviewTarget, plan.newDone, plan.reviewDone]);
}

export function dailyPlanProgress(plan: DailyPlan): number {
  return progress(plan)[0];
}

export function isDailyPlanComplete(plan: DailyPlan): boolean {
  return progress(plan)[1] === 1;
}
