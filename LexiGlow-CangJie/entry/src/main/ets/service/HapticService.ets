import * as core from 'liblexiglow.so';
import { vibrator } from '@kit.SensorServiceKit';

/** Hardware and capability failures must never prevent a learning action. */
export class HapticService {
  private static vibrate(duration: number): void {
    try {
      vibrator.startVibration({ type: 'time', duration: duration }, { usage: 'touch' }).catch(() => {});
    } catch {}
  }

  private static play(enabled: boolean, event: string, duration: number): void {
    try {
      const pattern = core.transform('hapticPattern', [enabled ? '1' : '0', event, String(duration)]);
      for (let i = 0; i < pattern.length; i += 2) {
        const offset = Number(pattern[i]);
        const length = Number(pattern[i + 1]);
        if (offset === 0) { HapticService.vibrate(length); }
        else { setTimeout(() => HapticService.vibrate(length), offset); }
      }
    } catch {}
  }

  static pulse(enabled: boolean, duration: number = 15): void {
    HapticService.play(enabled, 'pulse', duration);
  }

  static complete(enabled: boolean): void {
    HapticService.play(enabled, 'complete', 0);
  }
}
