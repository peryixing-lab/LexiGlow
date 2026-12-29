import * as core from 'liblexiglow.so';
import { wantAgent } from '@kit.AbilityKit';
import { liveViewManager } from '@kit.LiveViewKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

// Enable only after Huawei approves the app's TIMER scenario and its signed Profile contains the entitlement.
// TIMER is restricted to tool apps. An educational app must obtain approval for its actual focus-timer use case.
const TIMER_ENTITLEMENT_APPROVED: boolean = false;

export class StudyLiveState {
  startedAt: number = 0;
  durationMs: number = 180000;
  completed: number = 0;
  total: number = 0;
  paused: boolean = false;
}

/** Real Live View lifecycle, disabled until its app entitlement is approved. Core learning stays offline. */
export class LiveStudyService {
  private static instance: LiveStudyService = new LiveStudyService();
  private id: number = 0;
  private sequence: number = 0;
  private active: boolean = false;
  private lastState: StudyLiveState = new StudyLiveState();
  private operations: Promise<void> = Promise.resolve();

  static getInstance(): LiveStudyService { return LiveStudyService.instance; }

  private async available(): Promise<boolean> {
    if (!TIMER_ENTITLEMENT_APPROVED || !canIUse('SystemCapability.LiveView.LiveViewService')) { return false; }
    try { return await liveViewManager.isLiveViewEnabled(); }
    catch (error) { return false; }
  }

  private enqueue(operation: () => Promise<boolean>): Promise<boolean> {
    const result = this.operations.then(operation, operation);
    this.operations = result.then(() => {}, () => {});
    return result;
  }

  /** @throws { BusinessError } The queued operation handles a missing launch agent. */
  private async build(state: StudyLiveState, ended: boolean): Promise<liveViewManager.LiveView> {
    const display = core.transform('liveStudy', [String(state.durationMs), String(Date.now()),
      String(state.startedAt), String(state.total), String(state.completed), state.paused ? '1' : '0', ended ? '1' : '0']);
    const remaining = Number(display[0]);
    const clickAction = await wantAgent.getWantAgent({
      wants: [{ bundleName: 'com.lovexjy.lexiglow', abilityName: 'EntryAbility', parameters: { route: 'quick' } }],
      actionType: wantAgent.OperationType.START_ABILITY,
      requestCode: 2601,
      actionFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
    });
    return {
      id: this.id,
      event: 'TIMER',
      sequence: ++this.sequence,
      isMute: true,
      lifeCycleMode: liveViewManager.LifeCycleMode.AUTO_STOP_WHEN_APP_TERMINATE,
      timer: { time: remaining, isCountdown: true, isPaused: display[2] === '1' },
      liveViewData: {
        primary: {
          title: display[4],
          content: [{ text: display[5] + ' · ' }, { text: display[6] }],
          keepTime: 0,
          clickAction: clickAction,
          aliveTime: Number(display[1])
        },
        capsule: {
          type: liveViewManager.CapsuleType.CAPSULE_TYPE_TIMER,
          status: Number(display[3]),
          content: display[5],
          backgroundColor: '#FF6E6130',
          time: remaining,
          isCountdown: true,
          isPaused: display[2] === '1'
        }
      }
    };
  }

  private command(action: string, state: StudyLiveState): string {
    return core.transform('liveCommand', [action, this.active ? '1' : '0', String(state.startedAt)])[0];
  }

  private accept(action: string, code: number, state: StudyLiveState): boolean {
    const result = core.transform('liveResult', [action, String(code)]);
    this.active = result[1] === '1';
    if (result[2] === '1') { this.lastState = state; }
    return result[0] === '1';
  }

  start(state: StudyLiveState): Promise<boolean> {
    return this.enqueue(async (): Promise<boolean> => {
      if (this.command('start', state) === 'ignore' || !await this.available()) { return false; }
      this.id = Math.floor(Date.now() % 2147483647);
      this.sequence = 0;
      const result = await liveViewManager.startLiveView(await this.build(state, false));
      return this.accept('start', result.resultCode, state);
    }).catch((): boolean => {
      hilog.warn(0x0000, 'Ciying', 'Live study timer could not start');
      return false;
    });
  }

  update(state: StudyLiveState): Promise<boolean> {
    return this.enqueue(async (): Promise<boolean> => {
      if (this.command('update', state) === 'ignore' || !await this.available()) { return false; }
      const result = await liveViewManager.updateLiveView(await this.build(state, false));
      return this.accept('update', result.resultCode, state);
    }).catch((): boolean => { return false; });
  }

  stop(): Promise<boolean> {
    return this.enqueue(async (): Promise<boolean> => {
      if (this.command('stop', this.lastState) === 'ignore') { return false; }
      try {
        const result = await liveViewManager.stopLiveView(await this.build(this.lastState, true));
        return this.accept('stop', result.resultCode, this.lastState);
      } finally {
        this.active = false;
      }
    }).catch((): boolean => { return false; });
  }
}
