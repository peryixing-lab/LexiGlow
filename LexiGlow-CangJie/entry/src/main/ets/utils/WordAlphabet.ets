import * as core from 'liblexiglow.so';
import { Word } from '../model/AppModels';

export const WORD_ALPHABET: string[] = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ'.split('');

export class AlphabetWordRow {
  key: string = '';
  letter: string = '';
  firstInLetter: boolean = false;
  words: Word[] = [];
}

export class AlphabetWordIndex {
  rows: AlphabetWordRow[] = [];
  firstRows: Map<string, number> = new Map<string, number>();
  letters: string[] = WORD_ALPHABET.slice();
}

export function wordInitial(spelling: string): string {
  return core.transform('wordInitial', [spelling])[0];
}

export function buildWordAlphabet(words: Word[], columns: number = 1): AlphabetWordIndex {
  const index = new AlphabetWordIndex();
  const fields: string[] = [String(Number.isFinite(columns) ? Math.floor(columns) : 1)];
  for (const word of words) { fields.push(word.word, String(word.id)); }
  const rows = core.transform('alphabet', fields);
  for (let i = 0; i < rows.length; i += 2) {
    const row = new AlphabetWordRow();
    row.key = rows[i];
    row.letter = row.key.charAt(0);
    row.firstInLetter = !index.firstRows.has(row.letter);
    if (row.firstInLetter) { index.firstRows.set(row.letter, index.rows.length); }
    row.words = rows[i + 1].split(',').map((position: string) => words[Number(position)]);
    index.rows.push(row);
  }
  if (index.firstRows.has('#')) { index.letters.push('#'); }
  return index;
}

export function alphabetRowForLetter(index: AlphabetWordIndex, letter: string): number {
  const fields: string[] = [String(index.letters.indexOf(letter))];
  for (const item of index.letters) {
    const row = index.firstRows.get(item);
    fields.push(row === undefined ? '' : String(row));
  }
  return Number(core.transform('nearestRow', fields)[0]);
}
