import * as core from 'liblexiglow.so';

// Each page owns its picker, lookup and preview as one operation. A late
// completion cannot clear the next operation's busy state or progress.
export class BookImportTask {
  private static active = new WeakMap<Object, BookImportTask>();
  private static tail: Promise<void> = Promise.resolve();
  private notify: (value: string) => void;
  private stopped: boolean = false;
  private ticket: string = '';
  private percent: number = -1;

  private constructor(notify: (value: string) => void) {
    this.notify = notify;
  }

  static begin(owner: Object, notify: (value: string) => void): BookImportTask {
    BookImportTask.cancel(owner);
    const task = new BookImportTask(notify);
    BookImportTask.active.set(owner, task);
    task.progress('准备导入', 0);
    return task;
  }

  static current(owner: Object): BookImportTask | undefined {
    return BookImportTask.active.get(owner);
  }

  static cancel(owner: Object): boolean {
    const task = BookImportTask.current(owner);
    return task ? task.finish(owner) : false;
  }

  finish(owner: Object): boolean {
    if (BookImportTask.current(owner) !== this) { return false; }
    BookImportTask.active.delete(owner);
    this.stopped = true;
    this.releaseWorker();
    this.notify('');
    this.notify = () => {};
    return true;
  }

  // Release the headword index as soon as lookup ends. Further stages
  // acquire a fresh ticket only if they actually submit a native job.
  releaseWorker(): void {
    if (this.ticket.length === 0) { return; }
    core.transform('closeBookTask', [this.ticket]);
    this.ticket = '';
  }

  static standalone(): BookImportTask {
    return new BookImportTask(() => {});
  }

  check(): void {
    if (this.stopped) { throw new Error('已取消导入'); }
  }

  progress(stage: string, percent: number): void {
    this.check();
    const next = Math.min(100, Math.floor(percent));
    if (next <= this.percent) { return; }
    this.percent = next;
    this.notify(stage + ' · ' + next + '%');
    this.check();
  }

  // Bound concurrent native copies. Recheck ownership before allocating
  // native input and after the worker returns, before rebuilding any models.
  static async batch(fields: string[], task?: BookImportTask): Promise<string[]> {
    if (!task) { return core.prepareBook(fields); }
    task.check();
    const job = BookImportTask.tail.then(async (): Promise<string[]> => {
      task.check();
      if (task.ticket.length === 0) { task.ticket = core.transform('openBookTask', [])[0]; }
      const rows = await core.prepareBook(['managed', task.ticket].concat(fields));
      task.check();
      return rows;
    });
    BookImportTask.tail = job.then(() => {}, () => {});
    return job;
  }
}
