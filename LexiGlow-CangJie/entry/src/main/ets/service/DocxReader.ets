import * as core from 'liblexiglow.so';
import { util, xml } from '@kit.ArkTS';
import { zlib } from '@kit.BasicServicesKit';

class DocumentText {
  private state: string[];
  private events: string[] = [];
  private output: string[] = [];
  private failure?: Error;

  constructor(source: string) {
    this.state = core.transform('checkDocument', [source]);
  }

  accept(event: xml.EventType, value: xml.ParseInfo): boolean {
    if (this.failure) { return false; }
    const depth = String(value.getDepth());
    if (event === xml.EventType.START_TAG || event === xml.EventType.END_TAG) {
      this.events.push(depth, event === xml.EventType.START_TAG ? 'start' : 'end',
        value.getNamespace() || '', value.getName() || '');
    } else if (event === xml.EventType.TEXT || event === xml.EventType.CDSECT || event === xml.EventType.ENTITY_REFERENCE) {
      this.events.push(depth, 'text', '', value.getText() || '');
    } else {
      this.events.push(depth, 'other', '', '');
    }
    if (this.events.length === 4096) {
      try { this.flush('page'); }
      catch (error) { this.failure = error as Error; return false; }
    }
    return true;
  }

  private flush(mode: string): void {
    const result = core.transform('documentText', [mode].concat(this.state, this.events));
    this.state = result.slice(0, 8);
    this.events = [];
    for (let i = 8; i < result.length; i++) { this.output.push(result[i]); }
  }

  finish(): string {
    if (this.failure) { throw this.failure; }
    this.flush('finish');
    return this.output.join('\n');
  }
}

/** Extracts only Word's main XML into a bounded buffer; no archive path is written to disk. */
export class DocxReader {
  static async read(bytes: Uint8Array): Promise<string> {
    const entry = core.docx(bytes);
    const start = Number(entry[0]);
    const compressedSize = Number(entry[1]);
    const size = Number(entry[2]);
    const compressed = bytes.slice(start, start + compressedSize);
    let document: Uint8Array;
    if (entry[3] === '0') {
      document = compressed;
    } else {
      const zip = await zlib.createZip();
      const output = new ArrayBuffer(size + 1);
      const stream: zlib.ZStream = {
        nextIn: compressed.buffer,
        availableIn: compressed.length,
        nextOut: output,
        availableOut: output.byteLength
      };
      let initialized = false;
      try {
        if (await zip.inflateInit2(stream, -15) !== zlib.ReturnStatus.OK) {
          throw new Error('DOCX 解压初始化失败');
        }
        initialized = true;
        const status = await zip.inflate(stream, zlib.CompressFlushMode.FINISH);
        const result = await zip.getZStream();
        if (status !== zlib.ReturnStatus.STREAM_END || result.totalOut !== size ||
          result.totalIn !== compressedSize) {
          throw new Error('DOCX 正文超过限制或压缩数据损坏');
        }
        document = new Uint8Array(output, 0, size);
      } catch (_error) {
        throw new Error('DOCX 正文无法解压，文件可能损坏或超过大小限制');
      } finally {
        if (initialized) {
          try { await zip.inflateEnd({}); } catch (_error) {}
        }
      }
    }
    const checksum = await zlib.createChecksum();
    const actualCrc = await checksum.crc32(0, document.slice().buffer);
    if ((actualCrc >>> 0) !== Number(entry[4])) { throw new Error('DOCX 正文校验失败，请重新保存文件'); }
    return DocxReader.documentText(document);
  }

  private static documentText(document: Uint8Array): string {
    const source = util.TextDecoder.create('utf-8', { fatal: true }).decodeToString(document);
    const text = new DocumentText(source);
    const xmlBuffer = new ArrayBuffer(document.byteLength);
    new Uint8Array(xmlBuffer).set(document);
    const parser = new xml.XmlPullParser(xmlBuffer, 'utf-8');
    const options: xml.ParseOptions = {
      supportDoctype: false,
      ignoreNameSpace: false,
      tokenValueCallbackFunction: (event: xml.EventType, value: xml.ParseInfo): boolean => text.accept(event, value)
    };
    try { parser.parseXml(options); }
    catch (_error) { throw new Error('DOCX 正文 XML 格式有误'); }
    return text.finish();
  }
}
