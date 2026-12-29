import * as core from 'liblexiglow.so';

/** The page supplies lifecycle events and the current wall clock. */
export class PracticeClock {
  private elapsed: number = 0;
  private runningAt: number = -1;

  private step(action: number, now: number, seconds: number = 0): number[] {
    const state = core.clock([action, this.elapsed, this.runningAt, now, seconds]);
    this.elapsed = state[0];
    this.runningAt = state[1];
    return state;
  }

  reset(): void { this.elapsed = 0; this.runningAt = -1; }
  resume(now: number = Date.now()): void { this.step(1, now); }
  pause(now: number = Date.now()): void { this.step(2, now); }
  duration(now: number = Date.now()): number { return this.step(0, now)[2]; }
  remaining(seconds: number, now: number = Date.now()): number { return this.step(0, now, seconds)[3]; }
}
