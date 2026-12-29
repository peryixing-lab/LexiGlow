import * as core from 'liblexiglow.so';
import { ReviewResult } from '../model/AppModels';

export function strengthAfterResult(previousStrength: number, result: ReviewResult): number {
  return core.strength([previousStrength, result])[0];
}

const BANDS: string[] = ['陌生', '模糊', '熟悉', '掌握'];

export function strengthName(strength: number): string {
  return BANDS[core.band([Math.floor(strength)])[0]];
}
