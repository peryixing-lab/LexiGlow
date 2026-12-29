import * as core from 'liblexiglow.so';
import { PracticeResult, Word } from '../model/AppModels';

export function practiceWords(words: Word[], mode: string): Word[] {
  const fields = [mode, ''];
  for (const word of words) { fields.push(mode === 'meanings' ? word.meaning : word.word); }
  return core.transform('practicePage', fields).map((index: string) => words[Number(index)]);
}

export function recentPractice(rows: PracticeResult[], mode: string): PracticeResult[] {
  const fields = ['recent', mode];
  for (const row of rows) { fields.push(row.mode); }
  return core.transform('practicePage', fields).map((index: string) => rows[Number(index)]);
}
