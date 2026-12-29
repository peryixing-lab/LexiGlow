import * as core from 'liblexiglow.so';
import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { formBindingData, formInfo, formProvider } from '@kit.FormKit';
import { AppSnapshot } from '../model/AppModels';

export class DailyFormData {
  word: string = '每天一点光';
  wordId: number = 0;
  phonetic: string = '';
  meaning: string = '打开词萤，点亮第一个单词';
  progress: string = '开始学习';
  newDone: number = 0;
  newTarget: number = 20;
  dueCount: number = 0;
  estimatedMinutes: number = 3;
  streak: number = 0;
  date: string = '';
}

export class FormService {
  private static readonly NAME: string = 'lexiglow_forms';

  /** @throws { BusinessError } The caller can fall back to a default card or retry the update. */
  private static store(context: common.Context): preferences.Preferences {
    // A widget provider can run in a separate process. Reload its tiny shared snapshot.
    preferences.removePreferencesFromCacheSync(context, FormService.NAME);
    return preferences.getPreferencesSync(context, { name: FormService.NAME });
  }

  static load(context: common.Context): DailyFormData {
    try {
      const serialized = FormService.store(context).getSync('snapshot', '') as string;
      if (serialized.length > 0) {
        return JSON.parse(serialized) as DailyFormData;
      }
    } catch (_error) {}
    return new DailyFormData();
  }

  private static ids(store: preferences.Preferences): string[] {
    try {
      const ids = JSON.parse(store.getSync('formIds', '[]') as string) as string[];
      if (!Array.isArray(ids)) { return []; }
      return core.transform('formIds', ['load', ''].concat(ids.filter((id: string) => typeof id === 'string')));
    } catch (_error) {
      return [];
    }
  }

  static register(context: common.Context, formId: string): void {
    // Reject malformed IDs before opening or evicting the shared Preferences cache.
    if (core.transform('formIds', ['load', '', formId]).length === 0) { return; }
    FormService.changeRegistration(context, formId, true);
  }

  static remove(context: common.Context, formId: string): void {
    FormService.changeRegistration(context, formId, false);
  }

  private static changeRegistration(context: common.Context, formId: string, add: boolean): void {
    try {
      const store = FormService.store(context);
      const ids = FormService.ids(store);
      const changed = core.transform('formIds', [add ? 'add' : 'remove', formId].concat(ids));
      if (changed.length === ids.length) { return; }
      store.putSync('formIds', JSON.stringify(changed));
      store.flushSync();
    } catch (error) {
      console.warn('词萤未能更新卡片编号，将在下次刷新时重新查询系统卡片');
    }
  }

  static binding(context: common.Context): formBindingData.FormBindingData {
    return formBindingData.createFormBindingData(FormService.load(context));
  }

  static async update(snapshot: AppSnapshot, context: common.Context): Promise<void> {
    const data = new DailyFormData();
    const card = core.transform('dailyForm', [snapshot.dailyWord.word, snapshot.dailyWord.meaning,
      String(snapshot.plan.newDone), String(snapshot.plan.newTarget)]);
    data.word = card[0];
    data.wordId = snapshot.dailyWord.id;
    data.phonetic = snapshot.dailyWord.phonetic;
    data.meaning = card[1];
    data.newDone = snapshot.plan.newDone;
    data.newTarget = snapshot.plan.newTarget;
    data.progress = card[2];
    data.dueCount = snapshot.dueCount;
    data.estimatedMinutes = snapshot.plan.estimatedMinutes;
    data.streak = snapshot.stats.streak;
    data.date = snapshot.plan.date;
    let ids: string[] = [];
    let store: preferences.Preferences | undefined = undefined;
    try {
      store = FormService.store(context);
      ids = FormService.ids(store);
      store.putSync('snapshot', JSON.stringify(data));
      store.flushSync();
    } catch (error) {
      console.warn('词萤本地卡片快照更新失败，继续刷新已发布的卡片');
    }
    try {
      // Reconcile with the system after reinstall, migration, or a missed lifecycle callback.
      const running: formInfo.RunningFormInfo[] = await formProvider.getPublishedRunningFormInfos();
      const published = running.map((form: formInfo.RunningFormInfo) => form.formId);
      ids = core.transform('formIds', ['merge', String(ids.length)].concat(ids, published));
      if (store) {
        store.putSync('formIds', JSON.stringify(ids));
        store.flushSync();
      }
    } catch (_error) { console.warn('词萤未能同步系统卡片列表'); }
    const binding = formBindingData.createFormBindingData(data);
    for (const id of ids) {
      try {
        await formProvider.updateForm(id, binding);
      } catch (error) {
        // An unavailable card must never prevent recording a learning result.
        console.warn(`词萤卡片刷新未完成: ${String(error)}`);
      }
    }
  }
}
