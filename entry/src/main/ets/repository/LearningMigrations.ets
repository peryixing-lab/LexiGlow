import { WordProgress, ReviewRecord, ReviewResult } from '../model/AppModels';
import { strengthAfterResult } from '../utils/MemoryUtils';
import { DatabaseManager, DatabaseTransaction } from './DatabaseManager';
import { readRecord, readProgress } from './LearningRows';

/** Restore the product-plan strength rules and totals without changing the saved schedule. */
export async function migrateLearningSemantics(database: DatabaseManager): Promise<void> {
  await database.transaction(async (store: DatabaseTransaction) => {
    const versionRows = await store.querySql("SELECT value FROM app_meta WHERE key='learning_semantics_version'");
    let migrated = false;
    try {
      migrated = versionRows.goToFirstRow() && Number(versionRows.getString(0)) >= 2;
    } finally {
      versionRows.close();
    }
    if (migrated) {
      return;
    }

    const records: ReviewRecord[] = [];
    const rows = await store.querySql('SELECT * FROM review_record ORDER BY id ASC');
    try {
      while (rows.goToNextRow()) {
        records.push(readRecord(rows));
      }
    } finally {
      rows.close();
    }

    const progress: WordProgress[] = [];
    const progressRows = await store.querySql('SELECT * FROM word_progress');
    try {
      while (progressRows.goToNextRow()) {
        progress.push(readProgress(progressRows));
      }
    } finally {
      progressRows.close();
    }

    // A partial or inconsistent history cannot reconstruct the current strength safely.
    const recordCounts = new Map<number, number>();
    const originalStrengths = new Map<number, number>();
    const brokenWords = new Set<number>();
    for (const record of records) {
      // A newer +8 response-time event must never be replayed under the legacy +12 rule.
      if (record.result === ReviewResult.KNOW && record.responseMs > 4000 &&
        record.nextStrength === Math.min(100, record.previousStrength + 8)) {
        brokenWords.add(record.wordId);
      }
      const previousStrength = originalStrengths.get(record.wordId);
      const validResult = record.result === ReviewResult.FORGET || record.result === ReviewResult.FUZZY ||
        record.result === ReviewResult.KNOW;
      let validTransition = false;
      if (validResult) {
        const plannedStrength = strengthAfterResult(record.previousStrength, record.result);
        const legacyStrength = record.result === ReviewResult.KNOW ?
          Math.min(100, Math.max(50, record.previousStrength + 12)) :
          (record.result === ReviewResult.FUZZY ? Math.min(100, Math.max(25, record.previousStrength + 5)) :
            Math.max(0, record.previousStrength - 20));
        validTransition = record.nextStrength === plannedStrength || record.nextStrength === legacyStrength;
      }
      if (!validTransition || record.previousStrength < 0 || record.previousStrength > 100 ||
        record.nextStrength < 0 || record.nextStrength > 100 ||
        (previousStrength === undefined ? record.previousStrength !== 0 :
          record.previousStrength !== previousStrength)) {
        brokenWords.add(record.wordId);
      }
      recordCounts.set(record.wordId, (recordCounts.get(record.wordId) || 0) + 1);
      originalStrengths.set(record.wordId, record.nextStrength);
    }
    const validWords = new Set<number>();
    for (const saved of progress) {
      const recordCount = recordCounts.get(saved.wordId);
      if (recordCount !== undefined && recordCount === saved.reviewCount &&
        !brokenWords.has(saved.wordId) && originalStrengths.get(saved.wordId) === saved.strength) {
        validWords.add(saved.wordId);
      }
    }

    const strengths = new Map<number, number>();
    const firstMasteredAt = new Map<number, number>();
    for (const record of records) {
      if (!validWords.has(record.wordId)) {
        continue;
      }
      const saved = strengths.get(record.wordId);
      const previousStrength = saved === undefined ? record.previousStrength : saved;
      const nextStrength = strengthAfterResult(previousStrength, record.result);
      if (record.previousStrength !== previousStrength || record.nextStrength !== nextStrength) {
        await store.executeSql('UPDATE review_record SET previous_strength=?,next_strength=? WHERE id=?',
          [previousStrength, nextStrength, record.id]);
      }
      strengths.set(record.wordId, nextStrength);
      if (nextStrength >= 75 && !firstMasteredAt.has(record.wordId)) {
        firstMasteredAt.set(record.wordId, record.reviewAt);
      }
    }
    for (const saved of progress) {
      const strength = strengths.get(saved.wordId);
      if (strength !== undefined && saved.strength !== strength) {
        await store.executeSql('UPDATE word_progress SET strength=? WHERE word_id=?', [strength, saved.wordId]);
      }
    }
    // The floor-based version could create an early or entirely incorrect mastery event.
    // Complete histories let us replace its date exactly, or remove a mastery never earned.
    for (const wordId of validWords.keys()) {
      const masteredAt = firstMasteredAt.get(wordId);
      if (masteredAt !== undefined) {
        await store.executeSql('INSERT INTO mastered_word(word_id,first_mastered_at) VALUES(?,?) ON CONFLICT(word_id) DO UPDATE SET first_mastered_at=excluded.first_mastered_at',
          [wordId, masteredAt]);
      } else {
        await store.executeSql('DELETE FROM mastered_word WHERE word_id=?', [wordId]);
      }
    }
    await store.executeSql('UPDATE daily_summary SET total_count=new_count+review_count');
    await store.executeSql('INSERT OR REPLACE INTO app_meta(key,value) VALUES(?,?)',
      ['learning_semantics_version', '2']);
  });
}

/** Reconstruct only new counters; existing intervals, strength, and raw review records are untouched. */
export async function migrateAdaptiveMetrics(database: DatabaseManager): Promise<void> {
  await database.transaction(async (store: DatabaseTransaction) => {
    const meta = await store.querySql("SELECT value FROM app_meta WHERE key='adaptive_metrics_version'");
    let complete = false;
    try {
      complete = meta.goToFirstRow() && meta.getString(0) === '1';
    } finally {
      meta.close();
    }
    if (complete) {
      return;
    }
    const metrics = new Map<number, WordProgress>();
    const rows = await store.querySql('SELECT word_id,result,response_ms FROM review_record ORDER BY id');
    try {
      while (rows.goToNextRow()) {
        const wordId = rows.getLong(0);
        const metric = metrics.get(wordId) || new WordProgress();
        const result = rows.getLong(1);
        metric.lastResponseMs = Math.max(0, rows.getLong(2));
        metric.consecutiveKnown = result === ReviewResult.KNOW ? metric.consecutiveKnown + 1 : 0;
        metric.consecutiveFailures = result === ReviewResult.KNOW ? 0 : metric.consecutiveFailures + 1;
        if (metric.lastResponseMs > 3500 || metric.consecutiveFailures >= 2) {
          metric.hesitationCount += 1;
        }
        metrics.set(wordId, metric);
      }
    } finally {
      rows.close();
    }
    for (const wordId of metrics.keys()) {
      const metric = metrics.get(wordId);
      if (!metric) {
        continue;
      }
      await store.executeSql('UPDATE word_progress SET hesitation_count=?,last_response_ms=?,consecutive_failures=?,consecutive_known=? WHERE word_id=?',
        [metric.hesitationCount, metric.lastResponseMs, metric.consecutiveFailures, metric.consecutiveKnown, wordId]);
    }
    await store.executeSql('INSERT OR REPLACE INTO app_meta(key,value) VALUES(?,?)', ['adaptive_metrics_version', '1']);
  });
}
