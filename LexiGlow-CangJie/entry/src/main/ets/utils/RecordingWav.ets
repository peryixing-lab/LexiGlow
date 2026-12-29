import * as core from 'liblexiglow.so';

const limits = core.transform('recordingLimits', []);
export const RECORDING_SAMPLE_RATE: number = Number(limits[0]);
export const RECORDING_LIMIT_MS: number = Number(limits[1]);
export const RECORDING_MAX_BYTES: number = Number(limits[2]);
export const RECORDING_MIN_BYTES: number = Number(limits[3]);

export function recordingWav(chunks: Uint8Array[], byteLength: number): ArrayBuffer {
  const header = core.transform('wavHeader', [String(Math.floor(byteLength))]);
  const bytes = new Uint8Array(44 + Number(header[44]));
  for (let i = 0; i < 44; i++) { bytes[i] = Number(header[i]); }
  let offset = 44;
  for (const chunk of chunks) {
    const count = Math.min(chunk.length, bytes.length - offset);
    if (count === 0 && offset === bytes.length) { break; }
    bytes.set(chunk.subarray(0, count), offset);
    offset += count;
  }
  return bytes.buffer;
}
