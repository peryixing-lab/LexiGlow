import { BookImportTask } from './BookImportTask';
import * as core from 'liblexiglow.so';
import { fileIo } from '@kit.CoreFileKit';

/** The caller owns the descriptor and closes it even when stat or read fails.
 * @throws { BusinessError } File access can be revoked during a system picker operation.
 */
export async function readDocument(fd: number, kind: string, task?: BookImportTask): Promise<Uint8Array> {
  task?.check();
  const size = (await fileIo.stat(fd)).size;
  task?.check();
  const plan = core.transform('readPolicy', [kind, String(size)]);
  const bytes = new Uint8Array(size);
  let offset = 0;
  while (offset < size) {
    const chunk = new ArrayBuffer(Math.min(Number(plan[0]), size - offset));
    const count = await fileIo.read(fd, chunk);
    task?.check();
    if (count <= 0) { throw new Error(plan[1]); }
    bytes.set(new Uint8Array(chunk, 0, count), offset);
    offset += count;
    task?.progress('读取词书', 1 + 9 * offset / size);
  }
  return bytes;
}

export function documentType(kind: string, uri: string, bytes: Uint8Array): string[] {
  let name = '';
  try { name = decodeURIComponent(uri.split('/').pop() || ''); } catch (_) {}
  return core.transform('inputDocument', [kind, name, String(bytes[0]), String(bytes[1])]);
}
