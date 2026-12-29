import * as core from 'liblexiglow.so';
import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { LookupDictionaryPack } from '../model/LookupDictionaryModels';

/** The source's exchange index produces candidates, never a claim about a sentence's meaning. */
export class OfflineDictionaryService {
  private pack: LookupDictionaryPack | undefined = undefined;
  private direct: Map<string, string> = new Map<string, string>();
  private roots: Map<string, string> = new Map<string, string>();

  async initialize(context: common.Context): Promise<LookupDictionaryPack> {
    if (this.pack) { return this.pack; }
    let bytes: Uint8Array;
    try { bytes = await context.resourceManager.getRawFileContent('dictionary/lookup-v1.json'); }
    catch (error) { throw new Error('无法读取查询词典资源'); }
    const pack = JSON.parse(util.TextDecoder.create('utf-8', { fatal: true }).decodeToString(bytes)) as LookupDictionaryPack;
    const data = core.transform('dictionary', OfflineDictionaryService.fields(pack));
    for (let i = 0; i < data.length; i += 3) {
      this.direct.set(data[i], data[i + 1]);
      if (data[i + 2]) { this.roots.set(data[i], data[i + 2]); }
    }
    this.pack = pack;
    return pack;
  }

  static validate(pack: LookupDictionaryPack): void {
    core.transform('validateDictionary', OfflineDictionaryService.fields(pack));
  }

  private static fields(pack: LookupDictionaryPack): string[] {
    core.transform('dictionaryHeader', ['lookup', typeof pack.version === 'number' ? String(pack.version) : '',
      Array.isArray(pack.entries) ? String(pack.entries.length) : '-1']);
    const fields: string[] = [];
    for (const entry of pack.entries) {
      if (typeof entry.word !== 'string' || typeof entry.meaning !== 'string' ||
        typeof entry.phonetic !== 'string' || typeof entry.exchange !== 'string') {
        throw new Error('离线查询词条格式不正确');
      }
      fields.push(entry.word, entry.meaning, entry.phonetic, entry.exchange);
    }
    return fields;
  }

  headwords(spelling: string): string[] {
    const keys = core.transform('lookupKeys', [spelling]);
    const fields: string[] = [];
    for (let i = 0; i < keys.length; i++) {
      const index = i === 0 ? this.direct : this.roots;
      fields.push(keys[i], index.get(keys[i]) || '');
    }
    return core.transform('lookupResults', fields);
  }
}
