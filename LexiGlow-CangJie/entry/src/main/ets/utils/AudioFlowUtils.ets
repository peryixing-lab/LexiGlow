import * as core from 'liblexiglow.so';
import { Word } from '../model/AppModels';

/** Read one dictionary sense, omitting abbreviated part-of-speech labels. */
export function audioCoreMeaning(meaning: string): string {
  return core.transform('audioMeaning', [meaning])[0];
}

export function audioEnglishExample(example: string): string {
  return core.transform('audioExample', [example])[0];
}

// Snapshot the three inputs. A changed word must be filtered again on replay.
class AudioCue {
  spelling: string;
  rawMeaning: string;
  rawExample: string;
  meaning: string;
  example: string;

  constructor(word: Word, meaning: string, example: string) {
    this.spelling = word.word;
    this.rawMeaning = word.meaning;
    this.rawExample = word.example;
    this.meaning = meaning;
    this.example = example;
  }
}

const cues = new WeakMap<Word, AudioCue>();

function cueFor(word: Word): AudioCue | undefined {
  const cue = cues.get(word);
  return cue && cue.spelling === word.word && cue.rawMeaning === word.meaning &&
    cue.rawExample === word.example ? cue : undefined;
}

export function audioWordMeaning(word: Word): string {
  return cueFor(word)?.meaning ?? audioCoreMeaning(word.meaning);
}

export function audioWordExample(word: Word): string {
  return cueFor(word)?.example ?? audioEnglishExample(word.example);
}

export function copyAudioWord(value: Word): Word {
  const word = new Word();
  word.id = value.id;
  word.word = value.word;
  word.phonetic = value.phonetic;
  word.meaning = value.meaning;
  word.example = value.example;
  word.translation = value.translation;
  word.sourceBookId = value.sourceBookId;
  const cue = cueFor(value);
  if (cue) { cues.set(word, cue); }
  return word;
}

export function audioFlowQueue(words: Word[]): Word[] {
  const queue: Word[] = [];
  for (let start = 0; start < words.length; start += 256) {
    const end = Math.min(start + 256, words.length);
    let ready = true;
    for (let i = start; i < end; i++) {
      if (!cueFor(words[i])) { ready = false; break; }
    }
    if (ready) {
      for (let i = start; i < end; i++) { queue.push(copyAudioWord(words[i])); }
      continue;
    }
    const fields: string[] = [];
    for (let i = start; i < end; i++) {
      fields.push(words[i].word, words[i].meaning, words[i].example);
    }
    const rows = core.transform('audioScript', fields);
    for (let i = 0; i < rows.length; i += 3) {
      const word = copyAudioWord(words[start + Number(rows[i])]);
      cues.set(word, new AudioCue(word, rows[i + 1], rows[i + 2]));
      queue.push(word);
    }
  }
  return queue;
}
