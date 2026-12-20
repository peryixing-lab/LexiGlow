import { relationalStore } from '@kit.ArkData';
import { DataExport, DictionaryBook, Word, WordProgress, ReviewRecord, MasteredWord, StudyItem, DailyPlan,
  DaySummary, PracticeResult, GlowRecord } from '../model/AppModels';
import { DatabaseManager, DatabaseTransaction } from './DatabaseManager';
import { ExperienceRepository } from './ExperienceRepository';
import { wordIdentities, writeSession } from './LearningRows';

async function restoreBatch(store: DatabaseTransaction, table: string,
  rows: relationalStore.ValuesBucket[]): Promise<void> {
  for (let offset = 0; offset < rows.length; offset += 500) {
    await store.batchInsert(table, rows.slice(offset, offset + 500));
  }
}

/** The entire replacement, including settings, is one durable transaction. */
export async function restoreLearningBackup(database: DatabaseManager, backup: DataExport): Promise<number> {
  let skipped = 0;
  await database.transaction(async (store: DatabaseTransaction) => {
    const idMap = new Map<number, number>();
    for (const book of backup.books.filter((book: DictionaryBook) => book.category === 'custom')) {
      if (!book.id.startsWith('custom_')) { throw new Error('自定义词书编号有误'); }
      for (const word of book.words) {
        await store.executeSql('INSERT OR IGNORE INTO word(word,phonetic,meaning,example,translation) VALUES(?,?,?,?,?)',
          [word.word.trim().toLowerCase(), word.phonetic, word.meaning, word.example, word.translation]);
      }
    }
    const builtinIds = new Set<number>();
    backup.books.filter((book: DictionaryBook) => book.category !== 'custom').forEach((book: DictionaryBook) => {
      book.words.forEach((word: Word) => { builtinIds.add(word.id); });
    });
    for (const word of backup.words) {
      if (word.meaning.length > 0 && !builtinIds.has(word.id)) {
        await store.executeSql('INSERT OR IGNORE INTO word(word,phonetic,meaning,example,translation) VALUES(?,?,?,?,?)',
          [word.word.trim().toLowerCase(),word.phonetic,word.meaning,word.example,word.translation]);
      }
    }
    const available = await wordIdentities(store);
    for (const word of backup.words) {
      const localId = available.get(word.word.trim().toLowerCase());
      if (localId !== undefined) { idMap.set(word.id, localId); }
      else { skipped++; }
    }
    backup.progress = backup.progress.filter((p: WordProgress) => idMap.has(p.wordId));
    backup.progress.forEach((p: WordProgress) => { p.wordId = idMap.get(p.wordId) || 0; });
    backup.records = backup.records.filter((r: ReviewRecord) => idMap.has(r.wordId));
    backup.records.forEach((r: ReviewRecord) => { r.wordId = idMap.get(r.wordId) || 0; });
    backup.masteredWords = backup.masteredWords.filter((m: MasteredWord) => idMap.has(m.wordId));
    backup.masteredWords.forEach((m: MasteredWord) => { m.wordId = idMap.get(m.wordId) || 0; });
    const oldIndex = backup.session.index;
    backup.session.index = backup.session.items.slice(0, oldIndex).filter((item: StudyItem) => idMap.has(item.word.id)).length;
    backup.session.completed = backup.session.index;
    backup.session.items = backup.session.items.filter((item: StudyItem) => idMap.has(item.word.id));
    backup.session.items.forEach((item: StudyItem) => { item.word.id = idMap.get(item.word.id) || 0; });
    for (const table of ['review_undo', 'study_session', 'review_record', 'word_progress', 'mastered_word',
      'daily_plan', 'daily_summary', 'practice_result', 'daily_glow']) {
      await store.executeSql(`DELETE FROM ${table}`);
    }
    await store.executeSql("DELETE FROM word_book_item WHERE book_id IN(SELECT id FROM word_book WHERE category='custom')");
    await store.executeSql("DELETE FROM word_book WHERE category='custom'");
    for (const book of backup.books.filter((book: DictionaryBook) => book.category === 'custom')) {
      await store.executeSql('INSERT INTO word_book(id,name,category,description) VALUES(?,?,?,?)',
        [book.id, book.name, book.category, book.description]);
      await restoreBatch(store, 'word_book_item', book.words.map((word: Word, index: number): relationalStore.ValuesBucket => {
        return { book_id: book.id, word_id: idMap.get(word.id) || 0, order_index: index, override_word: word.word,
          override_phonetic: word.phonetic, override_meaning: word.meaning, override_example: word.example,
          override_translation: word.translation };
      }));
    }
    await restoreBatch(store, 'word_progress', backup.progress.map((p: WordProgress): relationalStore.ValuesBucket => {
      return { word_id: p.wordId, strength: p.strength, level: p.level, next_review_at: p.nextReviewAt,
        last_review_at: p.lastReviewAt, review_count: p.reviewCount, wrong_count: p.wrongCount,
        favorite: p.favorite ? 1 : 0, is_new_word: p.isNewWord ? 1 : 0, hesitation_count: p.hesitationCount,
        last_response_ms: p.lastResponseMs, consecutive_failures: p.consecutiveFailures, consecutive_known: p.consecutiveKnown };
    }));
    await restoreBatch(store, 'review_record', backup.records.map((r: ReviewRecord): relationalStore.ValuesBucket => {
      return { id: r.id, word_id: r.wordId, result: r.result, review_at: r.reviewAt, response_ms: r.responseMs,
        previous_level: r.previousLevel, next_level: r.nextLevel, previous_strength: r.previousStrength,
        next_strength: r.nextStrength, item_type: r.itemType };
    }));
    await restoreBatch(store, 'mastered_word', backup.masteredWords.map((m: MasteredWord): relationalStore.ValuesBucket => {
      return { word_id: m.wordId, first_mastered_at: m.firstMasteredAt };
    }));
    await restoreBatch(store, 'daily_plan', backup.plans.map((p: DailyPlan): relationalStore.ValuesBucket => {
      return { date: p.date, new_target: p.newTarget, review_target: p.reviewTarget, new_done: p.newDone,
        review_done: p.reviewDone, estimated_minutes: p.estimatedMinutes, budget: p.budget, backlog_count: p.backlogCount };
    }));
    await restoreBatch(store, 'daily_summary', backup.days.map((d: DaySummary): relationalStore.ValuesBucket => {
      return { date: d.date, new_count: d.newCount, review_count: d.reviewCount, known_count: d.knownCount,
        total_count: d.totalCount, duration_ms: d.durationMs };
    }));
    await restoreBatch(store, 'practice_result', backup.practiceResults.map((p: PracticeResult): relationalStore.ValuesBucket => {
      return { id: p.id, mode: p.mode, correct_count: p.correct, total_count: p.total,
        duration_ms: p.durationMs, practiced_at: p.completedAt };
    }));
    await restoreBatch(store, 'daily_glow', backup.glowRecords.map((g: GlowRecord): relationalStore.ValuesBucket => {
      return { date: g.date, earned_on: g.earnedOn, reason: g.reason };
    }));
    await ExperienceRepository.restore(store, backup, idMap);
    await writeSession(store, backup.session);
    await store.executeSql("INSERT OR REPLACE INTO app_meta(key,value) VALUES('user_settings',?)", [JSON.stringify(backup.settings)]);
    await store.executeSql("INSERT OR REPLACE INTO app_meta(key,value) VALUES('learning_semantics_version','2')");
    await store.executeSql("INSERT OR REPLACE INTO app_meta(key,value) VALUES('adaptive_metrics_version','1')");
  }, true);
  return skipped;
}
