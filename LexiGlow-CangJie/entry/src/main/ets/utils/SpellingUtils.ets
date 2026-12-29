import * as core from 'liblexiglow.so';

export function spellingHint(word: string): string {
  return core.transform('spelling', [word, 'hint'])[0];
}

export function spellingMatches(word: string, answer: string): boolean {
  return core.transform('spelling', [word, 'middle', answer])[0] === '1';
}

export function dictationMatches(word: string, answer: string): boolean {
  return core.transform('spelling', [word, 'dictation', answer])[0] === '1';
}

export function shuffledLetters(word: string): string[] {
  return core.transform('spelling', [word, 'letters']);
}
