import { Word } from '../model/AppModels';
import * as core from 'liblexiglow.so';

/** An independent recall exercise. It never writes progress, review history, or daily counts. */
export class ChallengeService {
  private words: Word[] = [];
  private index: number = 0;
  private correctCount: number = 0;
  private answered: boolean = false;
  private lastResult: boolean = false;

  start(words: Word[]): void {
    const fields: string[] = [];
    for (const word of words) {
      fields.push(Number.isInteger(word.id) && word.id > 0 ? String(word.id) : '', word.word, word.meaning);
    }
    this.words = core.transform('challengeWords', fields).map((i: string): Word => this.copyWord(words[Number(i)]));
    this.index = 0;
    this.correctCount = 0;
    this.answered = false;
    this.lastResult = false;
  }

  currentWord(): Word | undefined {
    return this.index < this.words.length ? this.copyWord(this.words[this.index]) : undefined;
  }

  getIndex(): number {
    return this.index;
  }

  getTotal(): number {
    return this.words.length;
  }

  getCorrectCount(): number {
    return this.correctCount;
  }

  isAnswered(): boolean {
    return this.answered;
  }

  private advance(action: string, answer: string): void {
    const state = core.transform('challengeStep', [action, String(this.words.length), String(this.index),
      String(this.correctCount), this.answered ? '1' : '0', this.lastResult ? '1' : '0',
      answer, this.words[this.index]?.meaning ?? '']);
    this.index = Number(state[0]);
    this.correctCount = Number(state[1]);
    this.answered = state[2] === '1';
    this.lastResult = state[3] === '1';
  }

  submit(answer: string): boolean {
    this.advance('submit', answer);
    return this.lastResult;
  }

  next(): void { this.advance('next', ''); }

  isComplete(): boolean {
    return this.index >= this.words.length;
  }

  getLastResult(): boolean {
    return this.lastResult;
  }

  private copyWord(source: Word): Word {
    const word = new Word();
    word.id = source.id;
    word.word = source.word;
    word.phonetic = source.phonetic;
    word.meaning = source.meaning;
    word.example = source.example;
    word.translation = source.translation;
    word.sourceBookId = source.sourceBookId;
    return word;
  }
}
