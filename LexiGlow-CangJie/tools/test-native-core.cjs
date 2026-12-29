// Exercise the real native boundary, including rejected input and a full-size batch.
const assert = require('node:assert/strict');
const core = require('liblexiglow.so');
assert.throws(() => core.review([]));
assert.throws(() => core.strength([50, 3]));
assert.throws(() => core.band([Infinity]));
assert.throws(() => core.plan([0, 0, 0, 0, 0, 1.25]));
assert.throws(() => core.session([1, 2, 0, 0, -1, 0]));
assert.throws(() => core.practice(new Float64Array(6)));
assert.throws(() => core.practice(new Float32Array(5)));
assert.throws(() => core.practice(new Float64Array(4097 * 5)));
assert.throws(() => core.practice(new Float64Array([1, 6, 0, 0, 0])));
assert.equal(core.candidates('a\0b'), '');
assert.equal(core.candidates('a'.repeat(81)), '');
assert.equal(core.candidates('running'), 'running\nrunn\nrunne\nrun');
assert.equal(core.practice(new Float64Array())[12], -1);
const rows = new Float64Array(2250 * 5);
for (let i = 0; i < 1000; i++) rows.set([1 + i % 12, i % 4, 0, i % 2, i * 1000], i * 5);
for (let i = 1000; i < 2250; i++) rows.set([i, 4, 2, 3501, 0], i * 5);
assert.deepEqual(core.practice(rows.subarray(0, 5000)).slice(12), [0, 1, 5, 9]);
assert.deepEqual(core.practice(rows).slice(12), [4, 1000, 1001, 1002, 1003, 1004]);
assert.deepEqual(core.practice(rows).slice(0, 6), [10, 0, 0, 10, 0, 10]);
console.log('PASS Cangjie N-API validation and 2,250-row practice batch');

assert.deepEqual(core.clock([2, 10, 30, 100, 90]), [80, -1, 80, 90]);
assert.deepEqual(core.answer([2, 75, 2, 400000]), [0, 1, 1, 300000, 1]);
assert.deepEqual(core.advance([3, 5, 1, 15]), [4, 0, 20]);
assert.throws(() => core.advance([5, 5, 1, 15]));
for (const args of [['missing', []], ['meaning', ['中']], ['lookupResults', ['x']],
  ['wordNote', Array(15).fill('-1')], ['sentenceQueue', ['0','1','2','9007199254740991']],
  ['paragraphMatches',['5','one']], ['statistics', ['2026-01-01','2025-12-29','-1']],
  ['date', ['2026-02-29']], ['date', ['2026-13-02']], ['cleanShared', [17]], ['cloze', ['-1','']]]) {
  assert.throws(() => core.transform(...args));
}
assert.deepEqual(core.transform('cleanShared', ['🚀a\0b中文']), ['🚀a\0b中文']);
assert.throws(() => core.transform('articleBody', ['🚀a\0b中文']), /无法显示/);
assert.deepEqual(core.transform('audioMeaning',['']), ['']);
assert.deepEqual(core.transform('targets', ['🚀词萤 he’s here. He’s back!']),
  ['he’s','5','here','10','He’s','16','back','21']);
const text = Array.from({length: 5000}, (_,i) => 'word' + String.fromCharCode(97 + i % 26) + '\t释义').join('\r\n');
assert.equal(core.transform('parseBook',['text','',text]).length, 131);
assert.throws(() => core.transform('parseBook',['text','',text + '\r\nlast']), /5000/);
console.log('PASS native text schemas, UTF-16 spans, calendar, import limits and session effects');

assert.throws(() => core.transform('backupWords', ['I1','one','I1','two']), /重复编号/);
assert.throws(() => core.transform('backupWords', ['F1','One','F2','one']), /冲突/);
assert.throws(() => core.transform('backupWords', ['I1','one','X1','two']), /不一致/);
assert.throws(() => core.transform('backupWords', ['F1','one','B2','two']), /不存在/);
assert.throws(() => core.transform('backupWords', ['I1','one','S1','two']), /不一致/);
assert.throws(() => core.transform('restoreCursor', ['1','2','9']), /学习位置/);
console.log('PASS compact backup identities and invalid restore positions');

// Exercise the maximum number of word identities accepted by BackupService.
const count = 100000;
const identities = [];
const local = [String(count)];
const imported = [];
for (let id = 1; id <= count; id++) {
  identities.push('I' + id, 'word' + id);
  local.push('word' + id, String(id + 10));
  imported.push(String(id), 'Word' + id);
}
const chosen = core.transform('backupWords', identities);
assert.equal(chosen.length, count);
assert.equal(chosen.at(-1), '99999');
const mapping = core.transform('restoreIds', local.concat(imported));
assert.equal(mapping[0], '0');
assert.equal(mapping.length, 2 * count + 1);
assert.equal(mapping.at(-1), '100010');
console.log('PASS 100,000 backup identities and local ID mappings');

const historyPage = new Float64Array([1,0,1,2,0,10,20,0,1,0,3,0,1,2,2,1,20,30,0,1,0,3,0,0]);
assert.deepEqual(core.history(historyPage),['12']);
assert.throws(()=>core.history(new Float32Array(13)));
assert.throws(()=>core.history(new Float64Array(12)));
assert.throws(()=>core.history(new Float64Array(2829)));
for (const bad of [NaN,Infinity,-1,3,0.1]) {
  const page = historyPage.slice();
  page[4]=bad;
  assert.throws(()=>core.history(page),/回忆结果/);
}
