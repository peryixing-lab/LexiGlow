import * as core from 'liblexiglow.so';

export function meaningAnswers(meaning: string): string[] {
  return core.transform('senses', [meaning]);
}

export function matchesMeaning(answer: string, meaning: string): boolean {
  return core.transform('meaning', [answer, meaning])[0] === '1';
}
