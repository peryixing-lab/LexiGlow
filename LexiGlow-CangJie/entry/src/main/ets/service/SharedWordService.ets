import * as core from 'liblexiglow.so';
import { Want } from '@kit.AbilityKit';
import { systemShare } from '@kit.ShareKit';

/** Receives selected/shared text. Saving words remains an explicit action in the UI. */
export class SharedWordService {
  private static requestRevision: number = 0;

  static cleanTextForWords(text: string): string {
    return core.transform('cleanShared', [text || ''])[0];
  }

  static wordsFromText(text: string): string[] {
    return core.transform('sharedWords', [text || '']);
  }

  private static publish(bounded: string): boolean {
    if (SharedWordService.wordsFromText(bounded).length === 0) { return false; }
    AppStorage.setOrCreate('lexiglowSharedText', bounded);
    const revision = AppStorage.get<number>('lexiglowSharedRevision') || 0;
    AppStorage.setOrCreate('lexiglowSharedRevision', revision + 1);
    return true;
  }

  private static source(want: Want): string[] {
    return core.transform('shareSource', [typeof want.parameters?.lexiglowSharedText === 'string' ? '1' : '0',
      want.action || '']);
  }

  /** @throws { BusinessError } ShareKit may reject an invalid or expired sharing request. */
  static async textFromWant(want: Want): Promise<string> {
    const source = SharedWordService.source(want);
    if (source[0] === 'ignore') { return ''; }
    const selected = want.parameters?.lexiglowSharedText;
    if (source[0] === 'selection' && typeof selected === 'string') { return selected.trim().slice(0, Number(source[1])); }
    return SharedWordService.readRecords(want, Number(source[1]));
  }

  /** @throws { BusinessError } The caller handles inaccessible or expired ShareKit data. */
  private static async readRecords(want: Want, limit: number): Promise<string> {
    const shared = await systemShare.getSharedData(want);
    const contents: string[] = [];
    const records = shared.getRecords();
    const types: string[] = [];
    for (const record of records) { types.push(record.utd || ''); }
    for (const index of core.transform('sharedRecords', types)) {
      const content = records[Number(index)].content;
      if (content) { contents.push(content); }
    }
    return contents.join('\n').trim().slice(0, limit);
  }

  static async captureWant(want: Want): Promise<boolean> {
    const request = ++SharedWordService.requestRevision;
    // Private parameter supplied by the PC/2in1 selection extension; never a write command.
    const source = SharedWordService.source(want);
    const selected = want.parameters?.lexiglowSharedText;
    const limit = Number(source[1]);
    if (source[0] === 'selection' && typeof selected === 'string') {
      return SharedWordService.publish(selected.trim().slice(0, limit));
    }
    if (source[0] === 'ignore') { return false; }
    try {
      const text = await SharedWordService.readRecords(want, limit);
      if (request !== SharedWordService.requestRevision) { return false; }
      return SharedWordService.publish(text.trim());
    } catch (_) {
      // A malformed/non-ShareKit Want must not cause a database write or read the clipboard.
      return false;
    }
  }
}
