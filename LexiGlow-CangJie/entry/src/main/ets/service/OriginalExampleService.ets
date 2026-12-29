import * as core from 'liblexiglow.so';
import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { Word } from '../model/AppModels';

export class OriginalExample {
  headword: string = '';
  example: string = '';
  translation: string = '';
}

class OriginalExamplePack {
  version: number = 1;
  license: string = '';
  examples: OriginalExample[] = [];
}

/** Authored local material supplements missing examples without overwriting imported content. */
export class OriginalExampleService {
  private static examples?: Map<string, OriginalExample>;
  private static loading?: Promise<Map<string, OriginalExample>>;

  private static async load(context: common.Context): Promise<Map<string, OriginalExample>> {
    if (OriginalExampleService.examples) { return OriginalExampleService.examples; }
    if (OriginalExampleService.loading) { return OriginalExampleService.loading; }
    const loading = OriginalExampleService.read(context);
    OriginalExampleService.loading = loading;
    try {
      const examples = await loading;
      OriginalExampleService.examples = examples;
      return examples;
    } finally { OriginalExampleService.loading = undefined; }
  }

  private static async read(context: common.Context): Promise<Map<string, OriginalExample>> {
    let bytes: Uint8Array;
    try { bytes = await context.resourceManager.getRawFileContent('examples/original-examples-v1.json'); }
    catch (error) { throw new Error('无法读取原创例句资源'); }
    const pack = JSON.parse(util.TextDecoder.create('utf-8', { fatal: true }).decodeToString(bytes)) as OriginalExamplePack;
    if (pack.version !== 1 || !Array.isArray(pack.examples)) { throw new Error('原创例句包格式错误'); }
    const examples = new Map<string, OriginalExample>();
    const fields: string[] = [];
    for (const example of pack.examples) {
      if (typeof example.headword !== 'string' || typeof example.example !== 'string' ||
        typeof example.translation !== 'string') { fields.push('', '', ''); continue; }
      fields.push(example.headword, example.example, example.translation);
    }
    const keys = core.transform('exampleKeys', fields);
    for (let i = 0; i < keys.length; i += 2) {
      examples.set(keys[i + 1], pack.examples[Number(keys[i])]);
    }
    return examples;
  }

  static async supplement(context: common.Context, words: Word[]): Promise<Word[]> {
    const examples = await OriginalExampleService.load(context);
    const result = words.slice();
    const fields: string[] = [];
    for (const source of words) { fields.push(source.word, source.example, source.translation); }
    const missing = core.transform('missingExamples', fields);
    for (let i = 0; i < missing.length; i += 2) {
      const index = Number(missing[i]);
      const source = words[index];
      const example = examples.get(missing[i + 1]);
      if (!example) { continue; }
      const word = new Word();
      word.id = source.id; word.word = source.word; word.meaning = source.meaning;
      word.phonetic = source.phonetic; word.sourceBookId = source.sourceBookId;
      word.example = example.example; word.translation = example.translation;
      result[index] = word;
    }
    return result;
  }
}
