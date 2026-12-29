import { hilog } from '@kit.PerformanceAnalysisKit';
import { BackupExtensionAbility, BundleVersion, fileIo } from '@kit.CoreFileKit';
import { contextConstant } from '@kit.AbilityKit';
import { relationalStore } from '@kit.ArkData';

/** Only the consistent SQLite copy enters the system backup; temporary recordings never do. */
export default class EntryBackupAbility extends BackupExtensionAbility {
  async onBackup(): Promise<void> {
    try {
      this.context.area = contextConstant.AreaMode.EL2;
      const directory = `${this.context.filesDir}/lexiglow_system_backup`;
      if (!fileIo.accessSync(directory)) { fileIo.mkdirSync(directory, true); }
      const store = await relationalStore.getRdbStore(this.context, {
        name: 'ciying.db', securityLevel: relationalStore.SecurityLevel.S1
      });
      try { await store.backup(`${directory}/learning.db`); }
      finally { await store.close(); }
      hilog.info(0x0000, 'LexiGlowBackup', 'consistent learning snapshot prepared');
    } catch (error) {
      hilog.error(0x0000, 'LexiGlowBackup', '系统备份创建失败');
      throw error as Error;
    }
  }

  async onRestore(_bundleVersion: BundleVersion): Promise<void> {
    try {
      this.context.area = contextConstant.AreaMode.EL2;
      const directory = `${this.context.filesDir}/lexiglow_system_backup`;
      if (!fileIo.accessSync(`${directory}/learning.db`)) { throw new Error('系统学习备份缺失'); }
      // Inspect the transported database before replacing the learning store.
      const snapshot = await relationalStore.getRdbStore(this.context, {
        name: 'learning.db', rootDir: directory, securityLevel: relationalStore.SecurityLevel.S1
      });
      try {
        if (snapshot.version < 1 || snapshot.version > 6) { throw new Error('系统备份版本不受支持'); }
        const rows = await snapshot.querySql('PRAGMA quick_check');
        try { if (!rows.goToFirstRow() || rows.getString(0) !== 'ok') { throw new Error('系统备份不完整'); } }
        finally { rows.close(); }
        const required = await snapshot.querySql('SELECT COUNT(*) FROM word_progress');
        required.close();
      } finally { await snapshot.close(); }
      const store = await relationalStore.getRdbStore(this.context, {
        name: 'ciying.db', securityLevel: relationalStore.SecurityLevel.S1
      });
      try { await store.restore(`${directory}/learning.db`); }
      finally { await store.close(); }
      hilog.info(0x0000, 'LexiGlowBackup', 'learning snapshot restored');
    } catch (error) {
      hilog.error(0x0000, 'LexiGlowBackup', '系统备份恢复失败');
      throw error as Error;
    }
  }
}
