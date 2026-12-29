/* Tests actual ArkTS service sources with native Kit mocks. Device/permission tests remain separate. */
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const Module = require('node:module');
const { createNativeAudio, createVoiceResources, createClock, settle } = require('./native-audio-test-harness.cjs');
const nativeZlib = require('node:zlib');
const { execFileSync } = require('node:child_process');
const deveco = process.env.DEVECO_STUDIO_HOME || '/Applications/DevEco-Studio.app/Contents';
const ts = require(process.env.LEXIGLOW_TYPESCRIPT ||
  path.join(deveco, 'plugins/openharmony/ace-server/node_modules/typescript'));
const root = path.resolve(__dirname, '..');

const voiceResources = createVoiceResources();
const nativeAudio = createNativeAudio();
let notificationsEnabled = true;
let nextReminderId = 12;
const reminderRequests = [];
const cancelledReminders = [];
const reminderValues = new Map([['reminderId', 8]]);
const nativeReminders = new Map([[8, { reminderType: 2, notificationId: 1024, hour: 21, minute: 0 }]]);
const nativeExcludeDates = new Map();
let inflateEndCount = 0;
const xmlEventsScript = `import sys,json,xml.etree.ElementTree as ET
root=ET.fromstring(sys.stdin.read())
events=[]
def visit(element,depth):
    tag=element.tag
    namespace,name=(tag[1:].split('}',1) if tag.startswith('{') else ('',tag))
    events.append([2,name,namespace,depth,''])
    if element.text: events.append([4,name,namespace,depth,element.text])
    for child in element:
        visit(child,depth+1)
        if child.tail: events.append([4,name,namespace,depth,child.tail])
    events.append([3,name,namespace,depth,''])
visit(root,1)
print(json.dumps(events,ensure_ascii=False))`;
class MockXmlPullParser {
  constructor(bytes) { this.source = new TextDecoder('utf-8', { fatal: true }).decode(bytes); }
  parseXml(options) {
    assert.equal(options.supportDoctype, false);
    const events = JSON.parse(execFileSync(process.env.LEXIGLOW_PYTHON || 'python3', ['-c', xmlEventsScript], {
      input: this.source, encoding: 'utf8', stdio: ['pipe','pipe','pipe'], maxBuffer: 16 * 1024 * 1024
    }));
    for (const [type, name, namespace, depth, content] of events) {
      const token = { getName: () => name, getNamespace: () => namespace, getDepth: () => depth,
        getText: () => content };
      if (!options.tokenValueCallbackFunction(type, token)) { break; }
    }
  }
}
const kitMocks = {
  '@kit.AbilityKit': {},
  '@kit.BasicServicesKit': {
    zlib: {
      ReturnStatus: { OK: 0, STREAM_END: 1 }, CompressFlushMode: { FINISH: 4 },
      async createZip() {
        let state = {};
        return {
          async inflateInit2(_stream, windowBits) { assert.equal(windowBits, -15); return 0; },
          async inflate(stream, _flush) {
            const bytes = nativeZlib.inflateRawSync(Buffer.from(stream.nextIn), { maxOutputLength: stream.availableOut });
            new Uint8Array(stream.nextOut).set(bytes);
            state = { totalIn: stream.nextIn.byteLength, totalOut: bytes.length };
            return 1;
          },
          async getZStream() { return state; },
          async inflateEnd() { inflateEndCount++; return 0; }
        };
      },
      async createChecksum() { return { async crc32(crc, bytes) { return nativeZlib.crc32(new Uint8Array(bytes), crc); } }; }
    },
    deviceInfo: { apiAvailable: () => false }
  },
  '@kit.ArkTS': {
    util: {
      TextDecoder: { create: (_encoding, options) => ({ decodeToString: bytes =>
        new TextDecoder('utf-8', options).decode(bytes) }) },
      TextEncoder: class { encodeInto(text) { return new TextEncoder().encode(text); } }
    },
    xml: { XmlPullParser: MockXmlPullParser,
      EventType: { START_TAG: 2, END_TAG: 3, TEXT: 4, CDSECT: 5, ENTITY_REFERENCE: 9 } }
  },
  '@kit.CoreFileKit': { fileIo: voiceResources.fileIo },
  '@kit.CoreSpeechKit': { textToSpeech: nativeAudio.tts },
  '@kit.PerformanceAnalysisKit': { hilog: { warn() {}, info() {} } },
  '@kit.ArkData': {
    preferences: { async getPreferences() {
      return {
        async get(key, fallback) { return reminderValues.has(key) ? reminderValues.get(key) : fallback; },
        async put(key, value) { reminderValues.set(key, value); },
        async flush() {}
      };
    } }
  },
  '@kit.NotificationKit': {
    notificationManager: {
      async isNotificationEnabled() { return notificationsEnabled; },
      async requestEnableNotification() {},
      SlotType: { SERVICE_INFORMATION: 2 },
      async cancel() {},
      async getActiveNotifications() { return []; },
      async addSlot(type) { assert.equal(type, 2); }
    }
  },
  '@kit.BackgroundTasksKit': {
    reminderAgentManager: {
      async cancelReminder(id) { cancelledReminders.push(id); nativeReminders.delete(id); nativeExcludeDates.delete(id); },
      async publishReminder(request) {
        reminderRequests.push(request);
        const id = nextReminderId++; nativeReminders.set(id, request); nativeExcludeDates.set(id, []); return id;
      },
      async getExcludeDates(id) { return nativeExcludeDates.get(id) || []; },
      async addExcludeDate(id, date) { nativeExcludeDates.set(id, [...(nativeExcludeDates.get(id) || []), date]); },
      async deleteExcludeDates(id) { nativeExcludeDates.set(id, []); },
      async getAllValidReminders() {
        return [...nativeReminders].map(([reminderId, reminderReq]) => ({ reminderId, reminderReq }));
      },
      ReminderType: { REMINDER_TYPE_CALENDAR: 1, REMINDER_TYPE_ALARM: 2, REMINDER_TYPE_TIMER: 0 },
      ActionButtonType: { ACTION_BUTTON_TYPE_CLOSE: 0 }
    }
  }
};
const originalLoad = Module._load;
const originalEtsLoader = require.extensions['.ets'];
Module._load = function(name, parent, isMain) {
  if (Object.prototype.hasOwnProperty.call(kitMocks, name)) { return kitMocks[name]; }
  return originalLoad.call(this, name, parent, isMain);
};
require.extensions['.ets'] = function(module, filename) {
  const result = ts.transpileModule(fs.readFileSync(filename, 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2021 },
    fileName: filename
  });
  module._compile(result.outputText, filename);
};
const service = name => require(path.join(root, 'entry/src/main/ets/service', `${name}.ets`));
const { TransferService } = service('TransferService');
const { AudioService } = service('AudioService');
const { ReminderService } = service('ReminderService');

async function testImport() {
  const validCases = [
    ['array JSON', '[{"word":"  Glow ","meaning":"光"}]',
      book => assert.equal(book.words[0].word, 'glow')],
    ['named JSON', '{"name":"光词","words":[{"word":"learn","meaning":"学习"}]}',
      book => assert.equal(book.name, '光词')],
    ['BOM CRLF quoted CSV', '\ufeffword,phonetic,meaning,example,translation\r\nglow,,"光,微光","He said ""glow"".\r\nIt shines.",它发光\r\n',
      book => {
        assert.equal(book.words[0].meaning, '光,微光');
        assert.equal(book.words[0].example, 'He said "glow".\r\nIt shines.');
      }],
    ['deduplication', 'word,meaning\nGlow,光\nglow,微光',
      book => assert.equal(book.words.length, 1)],
    ['short CSV', 'word,meaning,example\nshine,发光',
      book => assert.equal(book.words[0].example, '')]
  ];
  for (const [label, input, check] of validCases) {
    check(TransferService.parse(input));
    console.log(`PASS ${label}`);
  }
  const invalidCases = [
    '[]', '{}', '[null]', '[{"word":12,"meaning":"a"}]', '[{"word":"a","meaning":{}}]',
    'word,meaning\na,', 'word,meaning\na,"unterminated', 'word,meaning\na,"glow"oops',
    'word,meaning\na,光,unquoted', 'word,word,meaning\na,a,光', 'word,meaning\n汉字,光',
    '[{"word":"a","meaning":"a"}',
    JSON.stringify(Array.from({ length: 5001 }, () => ({ word: 'a', meaning: 'a' })))
  ];
  for (const input of invalidCases) {
    assert.throws(() => TransferService.parse(input));
  }
  console.log(`PASS ${invalidCases.length} malformed / unsafe / oversized inputs rejected`);
}

function zipFixture(entries) {
  const localParts = [], centralParts = [];
  let offset = 0;
  for (const [name, source, stored = false] of entries) {
    const filename = Buffer.from(name);
    const plain = Buffer.from(source);
    const compressed = stored ? plain : nativeZlib.deflateRawSync(plain);
    const method = stored ? 0 : 8;
    const crc = nativeZlib.crc32(plain);
    const local = Buffer.alloc(30);
    local.writeUInt32LE(0x04034B50, 0); local.writeUInt16LE(20, 4); local.writeUInt16LE(method, 8);
    local.writeUInt32LE(crc, 14); local.writeUInt32LE(compressed.length, 18);
    local.writeUInt32LE(plain.length, 22); local.writeUInt16LE(filename.length, 26);
    const central = Buffer.alloc(46);
    central.writeUInt32LE(0x02014B50, 0); central.writeUInt16LE(20, 4); central.writeUInt16LE(20, 6);
    central.writeUInt16LE(method, 10); central.writeUInt32LE(crc, 16);
    central.writeUInt32LE(compressed.length, 20); central.writeUInt32LE(plain.length, 24);
    central.writeUInt16LE(filename.length, 28); central.writeUInt32LE(offset, 42);
    localParts.push(local, filename, compressed); centralParts.push(central, filename);
    offset += local.length + filename.length + compressed.length;
  }
  const directory = Buffer.concat(centralParts);
  const end = Buffer.alloc(22);
  end.writeUInt32LE(0x06054B50, 0); end.writeUInt16LE(entries.length, 8); end.writeUInt16LE(entries.length, 10);
  end.writeUInt32LE(directory.length, 12); end.writeUInt32LE(offset, 16);
  return new Uint8Array(Buffer.concat([...localParts, directory, end]));
}

async function documentBoundaries(reference) {
  const core = require('liblexiglow.so');
  const current = service('DocxReader').DocxReader;
  const baseline = reference && require(path.resolve(reference,'entry/src/main/ets/service/DocxReader.ets')).DocxReader;
  const transitional = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';
  const strict = 'http://purl.oclc.org/ooxml/wordprocessingml/main';
  const wrap = (body,ns=transitional) => '<w:document xmlns:w="'+ns+'"><w:body>'+body+'</w:body></w:document>';
  const make = (body,stored=false) => zipFixture([['[Content_Types].xml','<Types/>'],['word/document.xml',body,stored]]);
  const run = async (reader,bytes) => {
    try { return {value:await reader.read(bytes)}; }
    catch (e) { return {error:e.message}; }
  };
  let count=0;
  const check = async (bytes,expected) => {
    const result = await run(current,bytes);
    if (baseline) assert.deepEqual(result,await run(baseline,bytes));
    if (typeof expected === 'string') assert.equal(result.value,expected);
    else assert.match(result.error,expected);
    count++;
  };
  const para = s => '<w:p><w:r><w:t>'+s+'</w:t></w:r></w:p>';
  const cell = s => '<w:tc>'+s+'</w:tc>';
  const longText = '<w:p>'+'<w:r><w:t>🌟光</w:t></w:r>'.repeat(1025)+'</w:p>';
  const table = '<w:tbl><w:tr>'+cell('')+cell(longText+para('glow'))+cell(para('  Shine  '))+'</w:tr></w:tbl>';
  for (const stored of [true,false]) {
    const data = make(wrap(table,strict),stored);
    const padded = new Uint8Array(data.length+37);
    padded.set(data,17);
    await check(padded.subarray(17,17+data.length),'\t'+'🌟光'.repeat(1025)+' glow\tShine');
    await check(make(wrap(para('a &amp; b').repeat(600)),stored),Array(600).fill('a & b').join('\n'));
    await check(make(wrap('<w:p><w:t>one</w:t><w:tab/><w:t>two</w:t><w:br/><w:t>three</w:t></w:p>'),stored),'one\ttwo\nthree');
  }
  await check(make(wrap(para('x'),'urn:unrelated')),/层级过深或格式/);
  await check(make(wrap('<w:r>'.repeat(103)+'</w:r>'.repeat(103))),/层级过深/);
  await check(make(wrap(para('x').repeat(10001))),/层级过深/);
  await check(make(wrap('<w:p>')),/XML 格式/);
  await check(make('<!ENTITY msg "x">'+wrap(para('x'))),/不允许/);
  await check(zipFixture([['[Content_Types].xml','x'],['word/document.xml','x'],['word/document.xml','x']]),/不安全/);
  await check(zipFixture([['[Content_Types].xml','x'],['word/document.xml','x'],['nested/./data','x']]),/不安全/);
  await check(zipFixture([['[Content_Types].xml','x'],['word/document.xml','x'],['/outside','x']]),/不安全/);
  await check(zipFixture([['word/document.xml','x']]),/缺少/);
  await check(new Uint8Array(22),/单卷/);
  const archive = make(wrap(para('light')),true);
  const end = archive.length-22;
  const view = new DataView(archive.buffer);
  const first = view.getUint32(end+16,true);
  const second = first + 46 + view.getUint16(first+28,true);
  const local = view.getUint32(second+42,true);
  for (const [offset,value,pattern] of [[end+6,1,/单卷/],[end+8,0,/目录过大/],[first,0,/目录损坏/],
    [second+8,1,/不支持/],[second+10,99,/不支持/],[second+41,0xa0,/不安全/],
    [local,0,/目录损坏/],[local+6,1,/数据与目录/],[local+30,99,/数据与目录/],
    [local+14,archive[local+14]^1,/正文校验/]]) {
    const altered = archive.slice();
    altered[offset]=value;
    await check(altered,pattern);
  }
  const descriptor = archive.slice();
  descriptor[second+8]=8; descriptor[local+6]=8;
  descriptor.fill(0,local+14,local+26);
  await check(descriptor,'light');
  assert.throws(() => core.docx(new Uint16Array(30)), /byte array/);
  assert.throws(() => core.docx(new Uint8Array(5242881)), /5 MB/);
  console.log('PASS',count,'DOCX edge cases'+(baseline?' matched the original reader':'')+', including cross-page rows, typed-array offsets and invalid archives');
}

async function testTextAndDocx() {
  const plain = TransferService.parse('\ufeffglow\t光\r\nretain\r\ntake off   起飞\nshine：发光\nlearn: 学习');
  assert.deepEqual(plain.words.map(word => [word.word, word.meaning]), [
    ['glow', '光'], ['retain', ''], ['take off', '起飞'], ['shine', '发光'], ['learn', '学习']
  ]);
  const tabs = TransferService.parse('单词\t音标\t中文释义\t例句\t译文\nglow\t/gloʊ/\t光\tIt glows.\t它发光。');
  assert.equal(tabs.words[0].example, 'It glows.');
  assert.equal(tabs.words[0].translation, '它发光。');
  assert.throws(() => TransferService.parse('This is an ordinary English paragraph without punctuation'));
  assert.throws(() => TransferService.parse('word,meaning\nglow,'));
  console.log('PASS TXT BOM/CRLF, tabs, Chinese definitions, phrases, colon, word-only lookup and Chinese headers');

  const namespace = 'http://schemas.openxmlformats.org/wordprocessingml/2006/main';
  const paragraph = text => `<w:p><w:r><w:t>${text}</w:t></w:r></w:p>`;
  const cell = text => `<w:tc>${paragraph(text)}</w:tc>`;
  const content = `<w:document xmlns:w="${namespace}"><w:body>` +
    paragraph('词书标题') + paragraph('This ordinary English paragraph should be ignored') + paragraph('retain') +
    `<w:tbl><w:tr>${['单词','音标','中文释义','例句','译文'].map(cell).join('')}</w:tr>` +
    `<w:tr><w:tc><w:p><w:r><w:t>gl</w:t></w:r><w:r><w:t>ow</w:t></w:r></w:p></w:tc>` +
    cell('/gloʊ/') + cell('光 &lt;亮&gt;') + cell('He said &quot;glow&quot;, then smiled.') + cell('他笑了。') +
    '</w:tr></w:tbl></w:body></w:document>';
  const manifest = '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/></Types>';
  for (const stored of [false, true]) {
    const fixture = zipFixture([['[Content_Types].xml',manifest],['word/document.xml',content,stored]]);
    const book = await TransferService.parseDocx(fixture, '真实 DOCX 测试');
    assert.equal(book.name, '真实 DOCX 测试');
    assert.deepEqual(book.words.map(word => word.word), ['retain','glow']);
    assert.equal(book.words[0].meaning, '');
    assert.equal(book.words[1].meaning, '光 <亮>');
    assert.equal(book.words[1].example, 'He said "glow", then smiled.');
  }
  assert(inflateEndCount >= 1);
  await assert.rejects(TransferService.parseDocx(zipFixture([
    ['[Content_Types].xml',manifest],['word/document.xml',content],['../escape.txt','bad']
  ])), /不安全/);
  await assert.rejects(TransferService.parseDocx(zipFixture([
    ['[Content_Types].xml',manifest],['word/document.xml','<!DOCTYPE x [<!ENTITY evil SYSTEM "file:///private/secrets">]><x/>']
  ])), /DTD/);
  await assert.rejects(TransferService.parseDocx(zipFixture([
    ['[Content_Types].xml',manifest],['word/document.xml','x'.repeat(4 * 1024 * 1024 + 1)]
  ])), /4 MB/);
  const broken = zipFixture([['[Content_Types].xml',manifest],['word/document.xml',content,true]]);
  const bodyOffset = Buffer.from(broken).indexOf(Buffer.from(content));
  broken[bodyOffset] ^= 1;
  await assert.rejects(TransferService.parseDocx(broken), /校验/);
  await assert.rejects(TransferService.parseDocx(new Uint8Array([1,2,3])), /DOCX/);
  console.log('PASS DOCX ZIP stored/deflate extraction, split runs, tables, decoded entities, skipped prose, CRC, traversal/DTD/size rejection');

  for (const format of ['json','csv','txt']) {
    const original = tabs.words;
    original[0].meaning = '光, "微光"';
    const exported = TransferService.formatBook('自定义词书', original, format);
    const imported = TransferService.parse(exported);
    assert.equal(imported.words[0].word, original[0].word);
    assert.equal(imported.words[0].meaning, original[0].meaning);
    assert.equal(imported.words[0].phonetic, original[0].phonetic);
    assert.equal(imported.words[0].example, original[0].example);
  }
  console.log('PASS JSON / CSV / TXT book export and re-import');
}

async function testAudio() {
  const clock = createClock(), audio = AudioService.getInstance();
  audio.initialize(voiceResources.context);
  try {
    assert.equal(await audio.getEnglishVoiceStatus(), 'installed');
    let finished = false;
    let playback = audio.speak('glow').then(() => { finished = true; }); await settle();
    const english = nativeAudio.engines[0];
    assert.equal(english.params.language, 'en-US'); assert.equal(english.params.person, 8);
    assert.equal(english.params.online, 1);
    assert.equal(nativeAudio.spoken.at(-1).options.extraParams.soundChannel, 12);
    await nativeAudio.complete(clock, undefined, 0); assert.equal(finished, false);
    await nativeAudio.complete(clock); await playback;
    playback = audio.speak('shine'); await settle(); audio.stop(); await playback;
    assert.equal(english.active, false);
    playback = audio.speak('learn');
    const failure = assert.rejects(playback, error => error.message.includes('1002300005') &&
      error.message.includes('System voice unavailable'));
    await settle();
    english.listener.onError(nativeAudio.spoken.at(-1).options.requestId, 1002300005, 'System voice unavailable');
    await failure; assert.equal(english.shutdowns, 1);
    assert.equal(nativeAudio.downloads.length, 0);

    finished = false;
    playback = audio.speak('微光', 'zh-CN').then(() => { finished = true; }); await settle();
    const chinese = nativeAudio.engines.at(-1), request = nativeAudio.spoken.at(-1);
    assert.equal(chinese.params.language, 'zh-CN'); assert.equal(chinese.params.online, 1);
    assert.equal(chinese.params.extraParams.isBackStage, true);
    chinese.listener.onComplete(request.options.requestId, { type: 0 }); await settle(); assert.equal(finished, false);
    chinese.listener.onComplete(request.options.requestId, { type: 1 }); await playback;
    audio.release(); await settle();
    assert.ok(nativeAudio.engines.every(engine => engine.shutdowns === 1));
    assert.equal(clock.timers.size, 0);
    await assert.rejects(audio.speak(''), /为空/);
    console.log('PASS Core Speech English and Chinese, audible type 0/1 completion, cancellation, error detail and cleanup');
  } finally { audio.destroy(); await settle(); clock.restore(); }
}

async function testReminder() {
  const context = { abilityInfo: { bundleName: 'com.lovexjy.lexiglow' } };
  await ReminderService.configure(context, true, 21, 0);
  assert.deepEqual(reminderRequests[0].daysOfWeek, [1, 2, 3, 4, 5, 6, 7]);
  assert.equal(reminderRequests[0].wantAgent.parameters.route, 'today');
  assert.equal(reminderRequests[0].slotType, 2);
  assert.equal(reminderRequests[0].notificationId, 1024);
  assert.equal(reminderRequests[0].reminderType, 1);
  assert.equal(reminderRequests[0].dateTime.hour, 21);
  assert.equal(reminderRequests[0].dateTime.minute, 0);
  assert.equal(reminderRequests[0].content, '今天的任务还没完成哦，赶紧来学习吧');
  assert.equal(reminderRequests[0].expiredContent, reminderRequests[0].content);
  assert.deepEqual(cancelledReminders, [8]);
  assert.equal(nativeReminders.size, 1); assert.ok(!nativeReminders.has(8)); assert.ok(nativeReminders.has(12));
  assert.equal(reminderValues.get('reminderId'), 12);
  await ReminderService.configure(context, false, 21, 0);
  assert.deepEqual(cancelledReminders, [8, 12]);
  assert.equal(reminderValues.get('reminderId'), -1);
  notificationsEnabled = false;
  await assert.rejects(ReminderService.configure(context, true, 21, 0), /通知/);
  assert.equal(reminderRequests.length, 1);
  await assert.rejects(ReminderService.configure(context, true, 99, 0), /有效/);
  console.log('PASS conditional daily calendar, safe replacement/cancel, exact copy, route, denied notifications and invalid time');
}

function testFormSchema() {
  const Ajv = require(path.join(deveco, 'tools/hvigor/hvigor-ohos-plugin/node_modules/ajv'));
  const ajv = new Ajv({ strict: false });
  const schema = JSON.parse(fs.readFileSync(
    path.join(deveco, 'sdk/default/openharmony/toolchains/modulecheck/forms.json'), 'utf8'));
  const definitions = JSON.parse(fs.readFileSync(
    path.join(root, 'entry/src/main/resources/base/profile/form_config.json'), 'utf8'));
  const validate = ajv.compile(schema);
  assert(validate(definitions), JSON.stringify(validate.errors));
  console.log('PASS both form definitions validate against the installed Huawei SDK schema');
}

(async () => {
  if (process.argv[2] === '--compare-docx') {
    assert.ok(process.argv[3], 'Original project directory is required');
    await documentBoundaries(process.argv[3]);
    return;
  }
  await documentBoundaries();
  await testImport();
  await testTextAndDocx();
  await testAudio();
  await testReminder();
  testFormSchema();
  console.log('All platform service checks passed. Native Kit availability and permissions require device validation.');
})().catch(error => {
  console.error(error);
  process.exitCode = 1;
}).finally(() => {
  AudioService.getInstance().release();
  Module._load = originalLoad;
  if (originalEtsLoader) { require.extensions['.ets'] = originalEtsLoader; }
  else { delete require.extensions['.ets']; }
});
