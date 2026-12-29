const assert = require('node:assert/strict');
const path = require('node:path');
const fs = require('node:fs');
const ts = require(process.env.LEXIGLOW_TYPESCRIPT || path.join(
  process.env.DEVECO_STUDIO_HOME || '/Applications/DevEco-Studio.app/Contents',
  'plugins/openharmony/ace-server/node_modules/typescript'));
require.extensions['.ets'] = (module, filename) => {
  const {outputText} = ts.transpileModule(fs.readFileSync(filename, 'utf8'), {
    compilerOptions: {module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2021}
  });
  module._compile(outputText,filename);
};
const source = relative => require(path.join(__dirname,'../entry/src/main/ets',relative+'.ets'));
const {BackupEncoder} = source('service/BackupEncoder');
const app = source('model/AppModels');
const exp = source('model/ExperienceModels');
const {PendingWordDraft} = source('model/PendingWordModels');
const {Article} = source('model/ArticleModels');
const core = require('liblexiglow.so');
let checked = 0;
function verify(backup) {
  const expected = JSON.stringify(backup,null,2);
  const actual = BackupEncoder.encode(backup);
  if (actual !== expected) {
    let i=0;
    while (actual[i] === expected[i]) i++;
    assert.fail('First difference at '+i+'\nactual: '+actual.slice(i-25,i+100)+'\nexpected: '+expected.slice(i-25,i+100));
  }
  checked++;
}
const backup = new app.DataExport();
verify(backup);
const special = '文档🚀,"/\\\n\t\r\u2028\u2029' + Array.from({length:32},(_,i) => String.fromCharCode(i)).join('');
const row = (type,data) => Object.assign(new type(),data);
const word = row(app.Word,{id:1,word:'glow',meaning:special,example:'🙂',sourceBookId:'custom_1'});
backup.settings.foundation = special;
backup.exportedAt = Date.now();
backup.dictionaryVersion = 123;
backup.compact = true;
backup.session.items.push(row(app.StudyItem,{word}));
backup.books.push(row(app.DictionaryBook,{id:'custom_1',category:'custom',name:special,description:special,words:[word]}));
backup.books.push(row(app.DictionaryBook,{id:'cet4',name:'四级'}));
backup.wordIdentities.push(row(app.WordIdentity,{id:1,word:word.word}));
backup.words.push(word);
backup.masteredWords.push(row(app.MasteredWord,{wordId:1,firstMasteredAt:4321}));
backup.progress.push(row(app.WordProgress,{wordId:1,favorite:true,hesitationCount:7,lastResponseMs:800}));
backup.records.push(row(app.ReviewRecord,{id:1,wordId:1,result:2,itemType:'new'}));
backup.plans.push(row(app.DailyPlan,{date:'2026-12-28'}));
backup.days.push(row(app.DaySummary,{date:'2026-12-28',glowing:true}));
backup.practiceResults.push(row(app.PracticeResult,{id:1,mode:'cloze'}));
backup.glowRecords.push(row(app.GlowRecord,{date:'2026-12-27',reason:special}));
backup.practiceAttempts.push(row(exp.PracticeAttempt,{id:special,wordId:1,correct:true,hinted:false}));
backup.sentences.push(row(exp.SentenceMemory,{id:special,wordId:1,note:special,targetStart:4}));
backup.sentenceRecallAttempts.push(row(exp.SentenceRecallAttempt,{id:special,hinted:true}));
backup.pendingWords.push(row(PendingWordDraft,{id:special,sentence:special}));
backup.articles.push(row(Article,{id:1,title:special,body:special,focusHeadwords:['glow']}));
backup.readingProgress.push(row(exp.ReadingProgress,{articleId:1,answers:[-1,2],completed:true}));
verify(backup);
for (const count of [127,128,129,255,256,257,512,513]) {
  backup.records = Array.from({length:count},(_,i)=>row(app.ReviewRecord,{wordId:i+1,reviewAt:12345678900+i}));
  backup.books[0].words = Array(count).fill(word);
  verify(backup);
}
backup.books[0].words = [];
backup.records = Array.from({length:25000},(_,i) => row(app.ReviewRecord,{
  id:i+1,wordId:1,reviewAt:1700000000000+i,result:i%3,previousStrength:i%101,nextStrength:(i+8)%101}));
verify(backup);
assert.throws(()=>core.transform('backupPage',['records','0','1','unexpected']),/字段不完整/);
assert.throws(()=>core.transform('backupPage',['unknown','0','1']),/类型无效/);
console.log('PASS',checked,'byte-identical backup serializations including all row types, escaping and 25,000 reviews');

const {BackupService} = source('service/BackupService');
const valid = new app.DataExport();
const glow = row(app.Word,{id:1,word:'glow',meaning:'光'});
valid.words = [glow];
valid.books = [{id:'cet4',name:'Book',category:'general',description:'',words:[glow]}];
const columns = ['id','word_id','result','review_at','response_ms','item_type','previous_level','next_level','previous_strength','next_strength'];
function recordRows(records) {
  let i = -1;
  const fields = records.map(r=>Object.values(r));
  return {closed:false,goToNextRow:()=>++i<records.length,getLong:key=>fields[i][columns.indexOf(key)],
    getString:key=>fields[i][columns.indexOf(key)],close(){this.closed=true;}};
}
for (const n of [0,1,127,128,129,256,257,513]) {
  valid.records = Array.from({length:n},(_,i)=>row(app.ReviewRecord,{id:i+1,wordId:1,result:2,reviewAt:1000+i,itemType:i?'review':'new'}));
  const encoder = new BackupEncoder();
  const cursor = recordRows(valid.records);
  encoder.capture('records',cursor);
  assert(cursor.closed);
  assert.equal(encoder.finish(valid).join(''),JSON.stringify(valid,null,2));
  assert.equal(BackupService.parse(JSON.stringify(valid)).records.length,n);
}
valid.records[256].id=256;
assert.throws(()=>BackupService.parse(JSON.stringify(valid)),/回忆记录有重复项/);
const failedCursor = recordRows(valid.records);
assert.throws(()=>new BackupEncoder(100).capture('records',failedCursor),/超过 20 MB/);
assert(failedCursor.closed);
assert.throws(()=>core.transform('backupFields',['学习设置','T']),/备份字段不完整/);
assert.throws(()=>core.transform('backupFields',['单词身份','s1','sglow']),/单词编号/);
assert.throws(()=>core.transform('backupCount',['回忆记录','300001','0']),/数量过多/);
assert.throws(()=>core.transform('storageRows',['word','','missing']),/字段不完整/);
assert.throws(()=>core.transform('sessionReviews',['1']),/字段/);
for(const retired of ['studyPage','wordPage','profilePage','pronunciationPage','homePage','audioControl','audioStep','audioQueue','audioSetup','recallRemaining']) {
  assert.throws(()=>core.transform(retired,[]),/未知业务操作/);
}
console.log('PASS paged cursor boundaries, duplicate IDs across pages, failed export cleanup and invalid native fields');

valid.records[256].id=257;
valid.records.reverse();
const before=JSON.stringify(valid);
const copy=BackupService.revalidate(valid);
assert.equal(JSON.stringify(valid),before);
assert.equal(copy.records[0].id,1);
copy.records[0].wordId=2;
assert.equal(valid.records.at(-1).wordId,1);
const oldLimit=BackupService.MAX_BYTES;
try {
  BackupService.MAX_BYTES=before.length;
  assert.equal(BackupService.revalidate(valid).records.length,513);
  BackupService.MAX_BYTES=before.length-1;
  assert.throws(()=>BackupService.revalidate(valid),/20 MB/);
} finally { BackupService.MAX_BYTES=oldLimit; }
for (const [key,make,diagnostic] of [
  ['practiceAttempts',id=>({id:String(id),wordId:1,mode:'meaning',correct:true,hinted:false,durationMs:12,recordedAt:1}),/逐词练习有重复项/],
  ['practiceResults',id=>({id,mode:'cloze',total:2,correct:1,durationMs:700,completedAt:1}),/练习记录有重复项/],
  ['progress',id=>row(app.WordProgress,{wordId:id}),/学习进度有重复项/],
  ['masteredWords',id=>({wordId:id,firstMasteredAt:1}),/掌握记录有重复项/]
]) {
  const input=JSON.parse(before);
  input[key]=Array.from({length:257},(_,i)=>make(1+i%256));
  assert.throws(()=>BackupService.revalidate(input),diagnostic);
}
const legacy=JSON.parse(before);
legacy.version=1;
legacy.records=Array.from({length:4100},(_,i)=>({...legacy.records[0],id:i+1,itemType:undefined,
  nextStrength:80,previousLevel:0,reviewAt:i+100}));
const repaired=BackupService.revalidate(legacy);
assert.deepEqual(repaired.masteredWords.map(m=>m.firstMasteredAt),[100]);
assert.equal(repaired.records[4096].itemType,'review');
assert.throws(()=>core.transform('restoreInventory',['1','1','book','3','1']),/词书单词/);
assert.throws(()=>core.transform('mappedStorage',['progress','-2']),/单词编号/);
assert.deepEqual(core.transform('mappedStorage',['mastered','3','','4']).slice(4),['0','3','2','4']);
console.log('PASS isolated restore copy, exact length boundary, cross-page duplicate diagnostics and legacy first mastery');

// Test the exact serialized limit when identities, words, nested books and
// history are all paged, including the same array referenced by two books.
const repeated=Array.from({length:513},(_,i)=>row(app.Word,{id:i+1,word:'word'+i,meaning:'光 "\\💡',sourceBookId:'cet4'}));
const nested=row(app.DataExport,{compact:true,words:repeated,wordIdentities:repeated.map(({id,word})=>({id,word})),
  books:['cet4','custom_1'].map(id=>({id,name:'Book',category:'custom',description:'',words:repeated})),records:valid.records});
const nestedText=JSON.stringify(nested);
const sharedBook=BackupService.parse(JSON.stringify({...nested,words:[],books:[nested.books[0]]}));
assert.equal(sharedBook.words[345],sharedBook.books[0].words[345]);
const privateBook=BackupService.revalidate(sharedBook);
assert.equal(privateBook.words[345],privateBook.books[0].words[345]);
assert.notEqual(privateBook.words[345],sharedBook.words[345]);
privateBook.words[345].id=42;
assert.equal(sharedBook.books[0].words[345].id,346);
const override=JSON.parse(JSON.stringify(sharedBook));
override.books[0].words[345].meaning='override';
const separated=BackupService.revalidate(override);
assert.notEqual(separated.words[345],separated.books[0].words[345]);
assert.equal(separated.books[0].words[345].meaning,'override');
const canonical=BackupService.parse(nestedText);
const foreign=JSON.parse(nestedText);
for(const rows of [foreign.words,foreign.books[1].words,foreign.wordIdentities,foreign.records]) {
  rows[0].extra='must be removed';
  rows[1]=Object.fromEntries(Object.entries(rows[1]).reverse());
}
const rebuilt=BackupService.parse(JSON.stringify(foreign));
assert.equal(JSON.stringify(rebuilt),JSON.stringify(canonical),'unexpected or reordered fields must be normalized');
const detached=BackupService.revalidate(canonical);
for(const key of ['words','wordIdentities','records']) assert.notEqual(detached[key][0],canonical[key][0]);
assert.notEqual(detached.books[1].words[0],canonical.books[1].words[0]);
assert.deepEqual(detached,canonical);
console.log('PASS canonical preview, foreign field removal and isolated commit including nested words');
try {
  BackupService.MAX_BYTES=nestedText.length;
  const rechecked=BackupService.revalidate(nested);
  assert.deepEqual(rechecked,BackupService.parse(nestedText));
  rechecked.words[0].meaning='changed';rechecked.books[1].words[0].word='changed';rechecked.wordIdentities[0].id=8;
  assert.equal(JSON.stringify(nested),nestedText);
  BackupService.MAX_BYTES--;
  assert.throws(()=>BackupService.revalidate(nested),/20 MB/);
} finally {BackupService.MAX_BYTES=oldLimit;}
const brokenBook=JSON.parse(nestedText);
brokenBook.books[1].words[512].id=1;
assert.throws(()=>BackupService.revalidate(brokenBook),/词书中含重复/);
assert.equal(brokenBook.books[1].words[0].sourceBookId,'cet4');
console.log('PASS nested book revalidation preserves caller, shared arrays, exact JSON length and duplicate diagnostics');
