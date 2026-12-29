// Optional differential test. Only this tool reads the original project.
const assert = require('node:assert/strict');
const path = require('node:path');
const fs = require('node:fs');
const ts = require(process.env.LEXIGLOW_TYPESCRIPT ||
  '/Applications/DevEco-Studio.app/Contents/plugins/openharmony/ace-server/node_modules/typescript');
require('./host-core.cjs');
require.extensions['.ets'] = (module, filename) => {
  const result = ts.transpileModule(fs.readFileSync(filename, 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2021 }
  });
  module._compile(result.outputText, filename);
};

const root = path.resolve(__dirname, '..');
const original = path.resolve(process.argv[2] || path.join(root, '..'));
const from = (base, filename) => require(path.join(base, 'entry/src/main/ets', filename + '.ets'));
const pair = file => [from(original, file), from(root, file)];
const [old, current] = pair('service/ReviewScheduler');
const [before, after] = pair('utils/ArticleTokenizer');
const [legacy, migrated] = pair('utils/ExperienceUtils');
const { WordProgress, DailyPlan } = from(root, 'model/AppModels');
const now = new Date(2026, 10, 18, 12).getTime();
const json = value => JSON.parse(JSON.stringify(value));
let reviews = 0;
for (const result of [0, 1, 2]) {
  for (const ms of [NaN, Infinity, -1, 0, 3500, 3501, 4000.9, 4001, 300000, 600000]) {
    for (const level of [0, 1, 2, 3, 4, 5, 6, 18]) {
      for (const strength of [0, 19, 24, 50, 74, 95, 100]) {
        for (const gap of [0, 14 * 86400000 - 1, 14 * 86400000]) {
          const p = Object.assign(new WordProgress(), { wordId: 123, strength, level,
            consecutiveKnown: 2, consecutiveFailures: result === 2 ? 0 : 1, lastReviewAt: now - gap,
            reviewCount: 30, hesitationCount: 2, wrongCount: 7, favorite: true, isNewWord: true });
          const prior = json(p);
          assert.deepEqual(json(current.scheduleReview(p, result, now, ms)), json(old.scheduleReview(p, result, now, ms)));
          assert.deepEqual(json(p), prior);
          reviews++;
        }
      }
    }
  }
}
const entries = JSON.parse(fs.readFileSync(path.join(root,
  'entry/src/main/resources/rawfile/dictionary/lookup-v1.json'))).entries;
const forms = new Set(["it's", 'runner’s', '中文', "bad''term", 'x'.repeat(81), 'a\0b', 'HAPPILY']);
for (const {word, exchange} of entries) {
  forms.add(word);
  for (const part of exchange.split('/')) {
    for (const form of (part.split(':')[1] || '').split(',')) if (form) forms.add(form);
  }
}
for (const form of forms) assert.deepEqual(after.articleWordCandidates(form), before.articleWordCandidates(form), form);
const modes = ['meaning', 'cloze', 'dictation', 'spelling'];
for (let seed = 0; seed < 100; seed++) {
  const attempts = Array.from({length: 10 * seed}, (_, i) => ({
    wordId: (17 * i + seed) % 21 + 1, mode: modes[(seed + i) % 4], correct: i % 5 < 3,
    hinted: i % 6 === 0, recordedAt: now - i * 3600000
  }));
  const session = { startedAt: now - 10000, index: seed % 3, items: [{word:{id: 1}}, {word:{id: 2}}] };
  const records = [{wordId: 2, result: 2, reviewAt: now - 10, responseMs: 3501}];
  const args = [attempts, session, records, now];
  assert.deepEqual(json(legacy.recommendPractice(...args)), json(migrated.recommendPractice(...args)));
  assert.deepEqual(json(legacy.skillEvidence(attempts)), json(migrated.skillEvidence(attempts)));
  const plan = Object.assign(new DailyPlan(), { newDone: seed, reviewDone: seed, backlogCount: 114 });
  current.updatePlan(plan, 101 - seed, 3, 20);
  assert.equal(plan.reviewTarget, Math.max(seed, old.dailyReviewQuota(114, 'normal')));
  assert.equal(plan.newTarget, Math.max(seed, Math.min(20, seed + 3)));
}
console.log('PASS', reviews, 'review comparisons,', forms.size, 'distinct word forms, 100 practice and plan scenarios');

// The reference app is 2.0.0. Check release identifiers, footer and policy wording explicitly.
const release = { versionName: '2.0.1', versionCode: 200620001 };
let identical = 0;
function checkSource(relative) {
  const source = path.join(original, relative);
  if (fs.statSync(source).isDirectory()) {
    for (const child of fs.readdirSync(source)) if (!child.startsWith('.')) checkSource(path.join(relative, child));
    return;
  }
  if (relative === 'entry/src/main/ets/pages/PrivacyPolicyText.ets') {
    const expected = fs.readFileSync(source, 'utf8')
      .replace('词萤 2.0.0 未申请互联网访问权限', '词萤当前版本未申请互联网访问权限');
    assert.equal(fs.readFileSync(path.join(root, relative), 'utf8'), expected, relative);
    console.log('PASS', relative, 'version-independent policy wording');
    return;
  }
  // test-launch-routes exercises the new state and both prompts. Compare the remaining code unchanged.
  if (relative === 'entry/src/main/ets/entryability/PrivacyGate.ets') {
    const expected = fs.readFileSync(source, 'utf8').replace(
      /    let accepted = false;[\s\S]*?    if \(accepted\) \{/,
      '    if (privacyConsentState(context) === PrivacyConsentState.Accepted) {');
    const actual = fs.readFileSync(path.join(root, relative), 'utf8')
      .replace(/export enum PrivacyConsentState \{[\s\S]*?(?=export async function acceptPrivacyPolicy)/, '');
    assert.equal(actual, expected, relative);
    console.log('PASS', relative, 'unchanged snapshot, consent persistence and launch lifecycle');
    return;
  }
  if (relative === 'entry/src/main/ets/pages/PrivacyConsent.ets') {
    const firstVisit = fs.readFileSync(path.join(root, relative), 'utf8')
      .replace('acceptPrivacyPolicy, privacyConsentState, PrivacyConsentState', 'acceptPrivacyPolicy')
      .replace('  @Local policyUpdated: boolean = false;\n', '')
      .replace(/  aboutToAppear\(\): void \{[\s\S]*?\n  \}\n\n/, '')
      .replace(/Text\(this\.policyUpdated \? '[^']+' :\s*/g, 'Text(');
    assert.equal(firstVisit, fs.readFileSync(source, 'utf8'), relative);
    console.log('PASS', relative, 'unchanged first visit, layout, reader and controls');
    return;
  }
  if (relative === 'AppScope/app.json5' || relative === 'entry/src/main/ets/pages/ProfilePage.ets') {
    const previous = fs.readFileSync(source, 'utf8');
    const expected = relative === 'AppScope/app.json5'
      ? previous.replace('"versionName": "2.0.0"', '"versionName": "' + release.versionName + '"')
        .replace('"versionCode": 200620000', '"versionCode": ' + release.versionCode)
      : previous.replace('词萤 LexiGlow  2.0.0', '词萤 LexiGlow  ' + release.versionName);
    assert.equal(fs.readFileSync(path.join(root, relative), 'utf8'), expected, relative);
    console.log('PASS', relative, 'release', release.versionName);
    return;
  }
  if (relative.startsWith('entry/src/main/ets/pages/') && require('./compare-practice.cjs').compareSource(
      relative,fs.readFileSync(source,'utf8'),fs.readFileSync(path.join(root,relative),'utf8'))) return;
  if ((relative.startsWith('entry/src/main/ets/pages/') || relative.endsWith('/components/ReadingRecallPanel.ets')) &&
      require('./compare-pages.cjs').compareSource(
      relative,fs.readFileSync(source,'utf8'),fs.readFileSync(path.join(root,relative),'utf8'))) return;
  assert(fs.readFileSync(source).equals(fs.readFileSync(path.join(root, relative))), relative);
  identical++;
}
for (const relative of ['AppScope', 'entry/src/main/resources', 'entry/src/main/module.json5',
  ...['components', 'pages', 'widget', 'data', 'model', 'entryability', 'selectionability', 'shareability']
    .map(name => 'entry/src/main/ets/' + name)]) checkSource(relative);
console.log('PASS', identical, 'unchanged UI, resources, manifests, ability, data and model files');

const [recallOld, recallNew] = pair('utils/SentenceRecallUtils');
const articles = from(original, 'data/CuratedArticles').curatedArticles();
const bodies = [...articles.map(a => a.body), '💡\n\n  你好  It’s a pen. It’s not mine!\n  中文，foo-bar.  ',
  "😃".repeat(1800) + " She’d said, 'yes'.", 'a '.repeat(30000), '中'.repeat(60000), 'x'.repeat(60000)];
let selected = 0;
for (const body of bodies) {
  const paragraphs = before.articleParagraphs(body);
  assert.deepEqual(json(after.articleParagraphs(body)), json(paragraphs));
  assert.deepEqual(json(after.tokenizeArticleText(body)), json(before.tokenizeArticleText(body)));
  if (body.length > 5000) continue;
  for (const {key, tokens} of paragraphs) {
    for (const token of tokens.filter(t => t.spelling)) {
      const args = [body, key, token.start];
      const selection = recallOld.originalSentenceSelection(...args);
      assert.deepEqual(json(recallNew.originalSentenceSelection(...args)), json(selection));
      assert.equal(recallNew.maskedMemorySentence(selection), recallOld.maskedMemorySentence(selection));
      selected++;
    }
  }
}
console.log('PASS', bodies.length, 'article layouts,', selected, 'original selections and masks');

// Keep first occurrence on equal timestamps; ignore records beyond the device clock.
const history = Array.from({length: 5000}, (_, i) => ({
  sentenceId: String(i), recordedAt: now - 4 * 86400000, correct: true, hinted: i % 2 === 0
}));
const memories = history.map(({sentenceId}, i) => ({ id: sentenceId, sentence: 'some words', targetText: 'words',
  targetStart: 5, createdAt: now - 10 * 86400000 + i, recallEnabled: true }));
const largeHistory = Array.from({length: 300000}, (_,i) => history[i % history.length]);
largeHistory[largeHistory.length - 3] = {...history[0], recordedAt: now};
largeHistory[largeHistory.length - 2] = {...history[4], recordedAt: now + 3600000};
largeHistory[largeHistory.length - 1] = {...history[2], recordedAt: now - 86400000, correct: false};
for (const tz of ['Asia/Shanghai', 'America/New_York']) {
  process.env.TZ = tz;
  assert.deepEqual(recallNew.recommendedSentenceMemories(memories, largeHistory, now),
    recallOld.recommendedSentenceMemories(memories, largeHistory, now));
}
console.log('PASS 300,000 recall attempts, 5,000 memories, two time zones');
const [meaningOld, meaningNew] = pair('utils/MeaningMatcher');
const [audioOld, audioNew] = pair('utils/AudioFlowUtils');
const audioRows=Array.from({length:513},(_,i)=>({...entries[i],id:i+1,word:i%67?'glow':'123',
  meaning:i%29?'v. 发光；照亮':' ',example:[' Glow. ','月亮。','a'.repeat(501),'sun 💡'][i%4]}));
const oldQueue=audioOld.audioFlowQueue(audioRows);
const audioCore=require('liblexiglow.so'), transform=audioCore.transform, calls=[];
audioCore.transform=(action,fields)=>{calls.push([action,fields.length]);return transform(action,fields);};
const newQueue=audioNew.audioFlowQueue(audioRows);
assert.deepEqual(json(newQueue),json(oldQueue));
for(const item of audioNew.audioFlowQueue(newQueue)) {
  const copy=audioNew.copyAudioWord(item);
  assert.equal(audioNew.audioWordMeaning(copy),audioOld.audioCoreMeaning(item.meaning));
  assert.equal(audioNew.audioWordExample(copy),audioOld.audioEnglishExample(item.example));
}
audioCore.transform=transform;
assert.deepEqual(calls,[['audioScript',768],['audioScript',768],['audioScript',3]],
  'replay and snapshot reads must reuse the three initial batches');
newQueue[0].word='123'; newQueue[1].meaning=''; newQueue[2].example=' Changed ';
const changed=audioNew.audioFlowQueue(newQueue);
assert.deepEqual(json(changed),json(audioOld.audioFlowQueue(newQueue)));
assert.equal(audioNew.audioWordExample(changed[0]),'Changed');
assert.throws(()=>require('liblexiglow.so').transform('audioScript',['missing']));
console.log('PASS 513 batched audio cues, replay, mutated queue and malformed input');
for (const {word, meaning} of entries) {
  assert.deepEqual(meaningNew.meaningAnswers(meaning), meaningOld.meaningAnswers(meaning), word);
  assert.equal(audioNew.audioCoreMeaning(meaning), audioOld.audioCoreMeaning(meaning), word);
}
console.log('PASS', entries.length, 'meaning and audio comparisons');

// Supply only device resource decoding. Both dictionary services do their own indexing.
const Module = require('node:module');
const load = Module._load;
Module._load = function (name, parent, main) {
  if (name === '@kit.ArkTS') return { util: { TextDecoder: { create: () => ({ decodeToString: data => data }) } } };
  if (name.startsWith('@kit.')) return {};
  return load.call(this, name, parent, main);
};
function compareNotes() {
  const [before, after] = pair('service/LexiNoteBridgeService').map(m => m.LexiNoteBridgeService);
  const check = (method, ...args) => {
    const expected = before[method](...args);
    assert.deepEqual(json(after[method](...args)), json(expected), method);
    return expected;
  };
  const date = '2026-10-25';
  const word = {word: '  Glow  ', phonetic: '|glow|', meaning: 'n. 光芒\r\nv. 发光|发热',
    example: ' The stars glow. ', translation: ' 星星在闪亮。 '};
  const progress = {strength: 54, reviewCount: 4};
  const sentence = {sentence: "Glow and glow. It's a night-time adventure.", articleTitle: '夜空 "Sky"', articleId: -7, note: ' 含义 '};
  const rich = {prefix:'pre',root:'root',suffix:'ing',analysis:'试验',collocations:['a','b'], familyWords:[{word}],
    confusingWords:[{word,note:'区分'},{word,note:''},{note:'空'}]};
  const notes = [
    check('buildWordNoteMarkdown', word, progress, rich, date),
    check('buildWordNoteMarkdown', word, progress, undefined, date),
    check('buildSentenceNoteMarkdown', sentence, 'glow', date),
    check('buildSentenceNoteMarkdown', {...sentence,articleId:0}, '', date),
    check('buildSentenceCollectionMarkdown', Array(51).fill(sentence), date),
    check('buildMistakeBookMarkdown', Array(51).fill({word, wrongCount:2, strength:34}), date),
    '# [[Test|标题]]\n\n> [!TIP] Hello [[world]] and [[day|night]].\n- [x] **done**\n\n~~~\nskip\n~~~\n`code`',
    '\ufeff---\r\ntitle: "English \\"reading\\""\n...\n## Test\n|:---|---|\n![pic](abc) [URL](abc)',
  ];
  for (const note of notes) {
    check('extractFrontmatterTitle', note, 'Test.md');
    check('extractArticleFromMarkdown', note, 'Test.md');
  }
  for (const name of ['../abc.txt', '__纸张:*??|.md', '.md', '---', '💡note.markdown']) check('sanitizeFileName', name);
  console.log('PASS LexiNote Markdown exports, imports, front matter and filenames');
}
compareNotes();
async function compareServices() {
  const [left, right] = pair('service/OfflineDictionaryService').map(m => new m.OfflineDictionaryService());
  const context = {resourceManager: {getRawFileContent: async () => JSON.stringify({version: 1, entries})}};
  for (const service of [left, right]) await service.initialize(context);
  for (const form of forms) assert.deepEqual(right.headwords(form), left.headwords(form), form);
  console.log('PASS', forms.size, 'dictionary lookups including irregular forms and homographs');
}
compareServices().catch(error => { console.error(error); process.exitCode = 1; });
