import * as core from 'liblexiglow.so';
import { Word } from '../model/AppModels';

export class ClozeOption {
  wordId: number = 0;
  text: string = '';
}

export class ClozeQuestion {
  word: Word = new Word();
  sentence: string = '';
  originalSentence: string = '';
  translation: string = '';
  options: ClozeOption[] = [];
  correctId: number = 0;
}

export function clozeContainsWord(headword: string, sentence: string): boolean {
  return core.transform('containsCloze', [headword, sentence])[0] === '1';
}

function questions(words: Word[], limit: number, preferredIds: number[]): ClozeQuestion[] {
  const rows: string[] = [String(limit), preferredIds.join(',')];
  for (const word of words) {
    rows.push(Number.isInteger(word.id) && word.id > 0 ? String(word.id) : '',
      word.word, word.meaning, word.example, word.translation);
  }
  const data = core.transform('cloze', rows);
  const result: ClozeQuestion[] = [];
  for (let i = 0; i < data.length; i += 10) {
    const question = new ClozeQuestion();
    const word = words[Number(data[i])];
    question.word = word;
    question.correctId = word.id;
    question.originalSentence = word.example;
    question.translation = word.translation;
    question.sentence = data[i + 1];
    for (let j = i + 2; j < i + 10; j += 2) {
      const option = new ClozeOption();
      option.wordId = Number(data[j]);
      option.text = data[j + 1];
      question.options.push(option);
    }
    result.push(question);
  }
  return result;
}

export function buildClozeQuestion(target: Word, learnedWords: Word[]): ClozeQuestion | undefined {
  return questions([target].concat(learnedWords), -1, [])[0];
}

export function buildClozeRound(learnedWords: Word[], limit: number = 10, preferredIds: number[] = []): ClozeQuestion[] {
  return questions(learnedWords, Math.max(1, Math.min(20, Math.floor(limit))), preferredIds);
}
