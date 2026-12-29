import * as core from 'liblexiglow.so';
import { describe, expect, it } from '@ohos/hypium';
import { ReviewResult, WordProgress } from '../../../main/ets/model/AppModels';
import { scheduleReview } from '../../../main/ets/service/ReviewScheduler';
import { articleWordCandidates } from '../../../main/ets/utils/ArticleTokenizer';
import { skillEvidence } from '../../../main/ets/utils/ExperienceUtils';

export default function lexiCoreTest(): void {
  describe('LexiCoreTest', () => {
    it('loadAndRunPackagedCangjieLibrary', 0, () => {
      const next = scheduleReview(new WordProgress(), ReviewResult.KNOW, 1000, 4100);
      expect(next.strength).assertEqual(8);
      expect(next.nextReviewAt).assertEqual(1000 + 1152 * 60000);
      expect(articleWordCandidates('running').includes('run')).assertTrue();
      expect(skillEvidence([])[0].total).assertEqual(0);
      expect(core.transform('meaning', ['严肃', 'adj. 严肃的；认真的'])[0]).assertEqual('1');
      expect(core.transform('targets', ['🌟中文 glow'])[1]).assertEqual('5');
      expect(core.transform('parseBook', ['text', '词书', 'word,meaning\nlight,光'])[3]).assertEqual('光');
      expect(core.clock([0, 150, 1000, 1600, 3])[2]).assertEqual(750);
    });
    it('transactionAndSystemPlans', 0, () => {
      expect(core.transform('transactionPlan', ['1']).join(',')).assertEqual('backup,begin,work,commit,rollback,restore');
      expect(core.transform('upgradeStore', ['6']).length).assertEqual(0);
      expect(core.transform('formIds', ['merge', '1', '9007199254740992', '9007199254740993'])[1])
        .assertEqual('9007199254740993');
      expect(core.transform('liveStudy', ['180000', '5100', '100', '9', '1', '1', '0'])[0]).assertEqual('175000');
      expect(core.transform('wavHeader', ['882001'])[44]).assertEqual('882000');
      expect(core.transform('shareSource', ['1', 'ohos.want.action.sendData'])[0]).assertEqual('selection');
      expect(core.transform('backupLinks', ['recalls', '1', 's1', 'a1', 's1']).length).assertEqual(0);
    });
    it('audioAndDataConversion', 0, () => {
      expect(core.transform('audioScript', ['glow', 'v. 发光', 'Glow.'])[1]).assertEqual('发光');
      expect(core.transform('storageRows', ['lookup', '', 'glow', '光', '/g/'])[6]).assertEqual('/g/');
      expect(core.transform('backupFields', ['每日统计', 's2024-02-29', '1', '2', '2', '5']).length).assertEqual(0);
      expect(core.history(new Float64Array([2, 0, 1, 2, 0, 5, 6, 0, 1, 0, 1, 0, 1]))[0]).assertEqual('1');
    });
    it('practiceAndRestoreProjections', 0, () => {
      expect(core.transform('practicePage', ['spellingWords', '', 'hi', 'glow'])[0]).assertEqual('1');
      expect(core.transform('restoreInventory', ['1', '3', 'custom', '1', '3'])[0]).assertEqual('extra');
      expect(core.transform('bookCount', ['Moon', 'moon', 'Glow'])[0]).assertEqual('2');
    });
    it('previewReadingAndHome', 0, () => {
      const scan = core.transform('backupScan', ['0', '0', '-1', '-1', '{"💡":[1,2]}']);
      expect(scan[5]).assertEqual('6');
      expect(scan[7]).assertEqual('10');
      expect(core.transform('readingPage', ['person', 'Anne’s', 'Anne'])[0]).assertEqual('Anne');
      expect(core.transform('sessionReviews', ['1', '1', '9', '1', '2', '2', '5'])[0]).assertEqual('0');
    });
    it('libraryAndBookPages', 0, () => {
      const scan = core.transform('backupScan', ['0', '0', '-1', '-1', '{"books":[{"words":[1]}]}']);
      expect(scan[6]).assertEqual('innerOpen');
      expect(scan[8]).assertEqual('innerClose');
      expect(core.transform('reportQuery', ['sessionHistory', '9', '1', '9'])[1]).assertEqual('iii');
      expect(core.transform('libraryPage', ['preview', '亮', ''])[0]).assertEqual('1');
      expect(core.transform('dictionaryRead', ['import', ''])[0].includes('dictionary_size')).assertTrue();
    });
    it('numericBackupAndBookWork', 0, async () => {
      const words = new Float64Array([0, 9, 4, 9]);
      expect(core.backupIndex('words', words, ['Glow', 'glow'])).assertEqual(1);
      expect(words[0]).assertEqual(1);
      expect(core.backupIndex('links', new Float64Array([1, 9, 9]), [])).assertEqual(0);
      const fields = await core.prepareBook(['parseBook', 'text', 'Book', 'Glow 光']);
      expect(fields[1]).assertEqual('glow');
      const id = core.transform('openBookTask', [])[0];
      try {
        await core.prepareBook(['managed', id, 'heads', 'GLOW']);
        const pairs = await core.prepareBook(['managed', id, 'lookupPage', 'moon', 'glow']);
        expect(pairs[1]).assertEqual('1');
      } finally {
        core.transform('closeBookTask', [id]);
      }
      expect(core.transform('audioScript', ['glow', '光', '双语 Glow'])[2]).assertEqual('');
    });
    it('reportsDocumentsAndLifecycle', 0, () => {
      expect(core.transform('learnedGroups', ['0', '', '2026-12-28', '2026-12-28'])[1]).assertEqual('2');
      expect(core.transform('captureResult', ['1', '1', '1', '88200'])[0]).assertEqual('discard');
      expect(core.transform('liveCommand', ['update', '0', '10'])[0]).assertEqual('ignore');
      expect(core.transform('backupPage', ['wordIdentities', '0', '1', '10', 'glow'])[0].includes('glow')).assertTrue();
      let rejected = false;
      try { core.docx(new Uint8Array(22)); }
      catch (error) { rejected = (error as Error).message.includes('DOCX'); }
      expect(rejected).assertTrue();
    });
  });
}
