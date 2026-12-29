import * as core from 'liblexiglow.so';
import { DataExport, DictionaryBook, Word, WordProgress, ReviewRecord, MasteredWord, DailyPlan,
  DaySummary, PracticeResult, GlowRecord } from '../model/AppModels';
import { DatabaseManager, DatabaseTransaction } from './DatabaseManager';
import { ExperienceRepository } from './ExperienceRepository';
import { wordIdentities, planFields } from './LearningRows';

async function restoreDefinitions(store: DatabaseTransaction, words: Word[], origins?: Float64Array): Promise<void> {
  for (let i = 0; i < words.length; i += 256) {
    const fields: string[] = [];
    for (let j = i; j < Math.min(words.length, i + 256); j++) {
      const word = words[j];
      const origin = origins ? (origins[j] === 1 ? 'builtin' : 'extra') : 'custom';
      fields.push(origin, word.word, word.phonetic, word.meaning, word.example, word.translation);
    }
    await store.applyPlan(core.transform('restoreDefinitions', fields));
  }
}

/** The entire replacement, including settings, is one durable transaction. */
export async function restoreLearningBackup(database: DatabaseManager, backup: DataExport): Promise<number> {
  let skipped = 0;
  await database.transaction(async (store: DatabaseTransaction) => {
    const idMap = new Map<number, number>();
    let size = 1 + backup.words.length + backup.books.length;
    for (const book of backup.books) { size += book.words.length; }
    const inventory = new Float64Array(size);
    let offset = 0;
    inventory[offset++] = backup.words.length;
    for (const word of backup.words) { inventory[offset++] = word.id; }
    const categories: string[] = [];
    for (const book of backup.books) {
      categories.push(book.category);
      inventory[offset++] = book.words.length;
      for (const word of book.words) { inventory[offset++] = word.id; }
    }
    const used = core.backupIndex('inventory', inventory, categories);
    const customBooks: DictionaryBook[] = [];
    for (let i = backup.words.length; i < used; i++) { customBooks.push(backup.books[inventory[i]]); }
    const inserts: string[][] = [];
    for (const book of customBooks) {
      inserts.push(core.transform('restoreBook', [book.id, book.name, book.category, book.description]));
      await restoreDefinitions(store, book.words);
    }
    await restoreDefinitions(store, backup.words, inventory);
    const available = await wordIdentities(store);
    // A dictionary can contain 100,000 words. Keep both sides of each ID
    // lookup bounded instead of assembling the entire mapping a second time.
    const pairs = new Float64Array(2 * Math.min(2048, backup.words.length));
    for (let start = 0; start < backup.words.length; start += 2048) {
      const page = backup.words.slice(start, start + 2048);
      const keys = core.transform('identityKeys', page.map((word: Word) => word.word));
      for (let i = 0; i < page.length; i++) {
        pairs[2 * i] = page[i].id;
        pairs[2 * i + 1] = available.get(keys[i]) ?? 0;
      }
      const length = core.backupIndex('map', pairs.subarray(0, 2 * page.length), []);
      skipped += page.length - length / 2;
      for (let i = 0; i < length; i += 2) { idMap.set(pairs[i], pairs[i + 1]); }
    }
    available.clear();
    const localId = (wordId: number): string => {
      const mappedId = idMap.get(wordId);
      return mappedId === undefined ? '' : String(mappedId);
    };
    const session = backup.session;
    const cursor: string[] = [String(session.index), String(session.completed)];
    for (const item of session.items) {
      const id = idMap.get(item.word.id);
      cursor.push(id === undefined ? '' : String(id));
    }
    const restored = core.transform('restoreCursor', cursor);
    const items = session.items;
    session.index = Number(restored[0]);
    session.completed = session.index;
    session.items = [];
    for (let i = 1; i < restored.length; i += 2) {
      const item = items[Number(restored[i])];
      item.word.id = Number(restored[i + 1]);
      session.items.push(item);
    }
    await store.applyPlan(core.transform('restoreWrites', []));
    for (let i = 0; i < customBooks.length; i++) {
      const book = customBooks[i];
      await store.applyPlan(inserts[i]);
      await store.insertRows<Word>('override', book.words, (word: Word, index: number) =>
        [String(idMap.get(word.id) || 0), String(index), word.word, word.phonetic, word.meaning, word.example,
          word.translation], book.id);
    }
    await store.insertMapped<WordProgress>('progress', backup.progress, (p: WordProgress) => localId(p.wordId),
      (p: WordProgress, id: number) => [id, p.strength, p.level, p.nextReviewAt, p.lastReviewAt, p.reviewCount,
        p.wrongCount, p.favorite ? 1 : 0, p.isNewWord ? 1 : 0, p.hesitationCount, p.lastResponseMs,
        p.consecutiveFailures, p.consecutiveKnown]);
    await store.insertMapped<ReviewRecord>('records', backup.records, (r: ReviewRecord) => localId(r.wordId),
      (r: ReviewRecord, id: number) => [r.id, id, r.result, r.reviewAt, r.responseMs, r.itemType,
        r.previousLevel, r.nextLevel, r.previousStrength, r.nextStrength]);
    await store.insertMapped<MasteredWord>('mastered', backup.masteredWords, (m: MasteredWord) => localId(m.wordId),
      (m: MasteredWord, id: number) => [id, m.firstMasteredAt]);
    await store.insertRows<DailyPlan>('plans', backup.plans, planFields);
    await store.insertRows<DaySummary>('days', backup.days, (d: DaySummary) =>
      [d.date, String(d.newCount), String(d.reviewCount), String(d.knownCount), String(d.totalCount), String(d.durationMs)]);
    await store.insertRows<PracticeResult>('practice', backup.practiceResults, (p: PracticeResult) =>
      [String(p.id), p.mode, String(p.correct), String(p.total), String(p.durationMs), String(p.completedAt)]);
    await store.insertRows<GlowRecord>('glow', backup.glowRecords, (g: GlowRecord) => [g.date, g.earnedOn, g.reason]);
    await ExperienceRepository.restore(store, backup, idMap);
    await store.applyPlan(core.transform('restoreWrites',
      [JSON.stringify(backup.session), JSON.stringify(backup.settings)]));
  }, true);
  return skipped;
}
