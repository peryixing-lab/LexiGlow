// Differential checks against a read-only original project. No hardware or device APIs are used.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const Module = require('node:module');
const ts = require(process.env.LEXIGLOW_TYPESCRIPT || path.join(
  process.env.DEVECO_STUDIO_HOME || '/Applications/DevEco-Studio.app/Contents',
  'plugins/openharmony/ace-server/node_modules/typescript'));
require('./host-core.cjs');
const directories = [path.resolve(process.argv[2] || '..'), path.resolve(__dirname, '..')];
const pair = name => directories.map(root => require(path.join(root, 'entry/src/main/ets', name + '.ets')));
const load = Module._load;
const realNow = Date.now;
const originalEts = require.extensions['.ets'];
const now = Date.UTC(2026, 11, 26, 19, 10, 7, 347);
let voices = [];
let form;
let pulses = [];
const kits = {
  '@kit.SensorServiceKit': {vibrator: {async startVibration(options, attributes) {
    pulses.push([options,attributes]);
  }}},
  '@kit.ShareKit': {systemShare: {async getSharedData(want) { return {getRecords: () => want.records}; }}},

  '@kit.AbilityKit': {wantAgent: {
    OperationType: {START_ABILITY: 1}, WantAgentFlags: {UPDATE_PRESENT_FLAG: 2}, getWantAgent: async value => value
  }},
  '@kit.LiveViewKit': {liveViewManager: {
    LifeCycleMode: {AUTO_STOP_WHEN_APP_TERMINATE: 3}, CapsuleType: {CAPSULE_TYPE_TIMER: 4}
  }},
  '@kit.ArkData': {preferences: {
    removePreferencesFromCacheSync() { form.opens++; },
    getPreferencesSync() {
      return {
        getSync(key, fallback) { return form.values[key] ?? fallback; },
        putSync(key, value) { form.values[key] = value; },
        flushSync() { form.flushes++; }
      };
    }
  }},
  '@kit.FormKit': {formBindingData: {createFormBindingData: value => JSON.parse(JSON.stringify(value))}, formProvider: {
    getPublishedRunningFormInfos: async () => form.published.map(formId => ({formId})),
    updateForm: async (id, binding) => { form.updates.push([id, binding]); }
  }},
  '@kit.CoreSpeechKit': {textToSpeech: {listVoices: async () => voices}},
  '@kit.PerformanceAnalysisKit': {hilog: {warn() {}}}
};
Module._load = function(name, parent, main) {
  if (name.startsWith('@kit.')) return kits[name] || {};
  return load.call(this, name, parent, main);
};
require.extensions['.ets'] = (module, filename) => {
  const {outputText} = ts.transpileModule(fs.readFileSync(filename, 'utf8'), {
    compilerOptions: {module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2021}
  });
  module._compile(outputText, filename);
};
Date.now = () => now;
async function compareForms() {
  const services = pair('service/FormService').map(m => m.FormService);
  async function run(service, seed, published, empty) {
    form = {values: {formIds: seed}, opens: 0, flushes: 0, published, updates: []};
    const log = [];
    for (const [operation, id] of [['register','9007199254740993'], ['register','04'], ['register','04'],
      ['register',' 5'], ['register',''], ['remove','04'], ['remove','777'], ['register','0']]) {
      service[operation]({},id);
      log.push([form.values.formIds,form.opens,form.flushes]);
    }
    await service.update({
      dailyWord: {word: empty ? '' : 'glow', id: 22, phonetic: 'ɡləʊ', meaning: empty ? '' : '光；发光'},
      plan: {newDone: 7, newTarget: 25, estimatedMinutes: 6, date: '2026-12-27'}, dueCount: 11, stats: {streak: 8}
    }, {});
    return {log, binding: service.binding({}), form};
  }
  let count = 0;
  for (const seed of ['[]','["04","04","1",null,99,"x"]','null','{bad','["9007199254740992"]']) {
    for (const published of [[], ['3','3','2','9007199254740993']]) {
      for (const empty of [false,true]) {
        const [expected,actual] = await sequential(services, s => run(s, seed, published, empty));
        assert.deepEqual(actual, expected);
        count++;
      }
    }
  }
  console.log('PASS',count,'form registration, snapshot, reconciliation and update traces');
}
async function sequential(services, run) {
  return [await run(services[0]), await run(services[1])];
}
async function compareTimers() {
  const clocks = pair('service/LiveStudyService').map(m => new m.LiveStudyService());
  let count = 0;
  for (const durationMs of [0,15000,15001,180000,28800000,40000000]) {
    for (const age of [-1,0,5100,180000,48000000]) {
      for (const [completed,total] of [[-3,-8],[1.75,3.9],[4,3],[0,0]]) {
        for (const paused of [true,false]) for (const ended of [true,false]) {
          const state = {durationMs,startedAt:now-age,completed,total,paused};
          const [expected,actual] = await sequential(clocks, c => c.build(state,ended));
          assert.deepEqual(actual,expected);
          count++;
        }
      }
    }
  }
  console.log('PASS',count,'Live View countdown, title, capsule, pause and expiry payloads');
}
function compareWav() {
  const [original,current] = pair('utils/RecordingWav');
  const pcm = Uint8Array.from({length: 882007},(_,i) => (i*31)%256);
  let count = 0;
  for (const chunks of [[],[pcm.slice(0,3),new Uint8Array(),pcm.slice(3,213)],[pcm.subarray(0,1),pcm.subarray(1)]]) {
    for (const length of [-5,0,1,2,3,72,99,213,881999,882000,882007]) {
      const expected = Buffer.from(original.recordingWav(chunks,length));
      const actual = Buffer.from(current.recordingWav(chunks,length));
      assert.equal(actual.length,expected.length);
      assert.equal(actual.compare(expected,0,44,0,44),0,'WAV header');
      assert.equal(actual.compare(expected),0,'PCM data');
      count++;
    }
  }
  console.log('PASS',count,'byte-for-byte WAV headers and PCM files, including odd sizes and the ten-second limit');
}
async function compareVoices() {
  const engines = pair('service/AudioService').map(m => m.AudioService.getInstance());
  let count = 0;
  for (const language of ['en-US','zh-CN']) {
    for (const a of ['INSTALLED','GA','EOM',undefined,'other']) {
      for (const b of ['INSTALLED','GA','EOM',undefined,'other']) {
        voices = [{language:'fr-FR',person:8,status:'INSTALLED'}, {language,person:1,status:a},
          {language:language.replace('-','_'),person:language === 'en-US' ? 8 : 13,status:b}];
        const [expected,actual] = await sequential(engines, e => e.findVoice(language));
        assert.equal(actual,expected);
        count++;
      }
    }
  }
  console.log('PASS',count,'voice availability and preference decisions');
}
async function compareQueries() {
  const sources = pair('repository/LearningRepository');
  async function trace(Repository, method, args) {
    const log = [];
    const record = (sql, values = []) => log.push([sql, values]);
    const repo = new Repository({getStore: () => ({
      async querySql(sql, values) {
        record(sql,values);
        return { goToFirstRow: () => false, goToNextRow: () => false, close() {} };
      }
    })});
    repo.queryWords = async (sql, values) => { record(sql,values); return [{}]; };
    try { await repo[method](...args); } catch (error) { log.push(error.message); }
    return log;
  }
  let count = 0;
  const check = async (name,...args) => {
    const [expected,actual] = await sequential(sources,s => trace(s.LearningRepository,name,args));
    assert.deepEqual(actual,expected,name + ' ' + JSON.stringify(args));
    count++;
  };
  for (const book of ['',"book'_%"]) {
    for (const query of ['', '  ', 'fa%_\\', '中_文', "O'Neil", '💡']) {
      for (const filter of ['all','favorites','new']) await check('getWords',book,filter,query,50);
      for (const day of ['', '2024-02-29', '2026-02-29']) {
        for (const limit of [0,10.8,Infinity,NaN,120]) await check('getLearnedWords',day,query,-1,limit,book);
      }
    }
    for (const limit of [-1,0,1,5000]) {
      for (const mode of ['getChallengeWords','getSpellingWords']) await check(mode,limit,book);
      for (const mode of ['getNightWords','getAudioWords']) await check(mode,now,limit,book);
      for (const exam of [true,false]) for (const buffered of [true,false]) await check('getDue',now,limit,exam,book,buffered);
      await check('getUnlearned',book,limit);
    }
    await check('getBookWord',book,12);
    await check('getDailyWord',book,33);
    await check('backupBookWords',book);
    await check('countUnlearned',book);
  }
  console.log('PASS',count,'query plans and bound arguments for search, study, practice and backup');
}
async function compareEffects() {
  const timeout = global.setTimeout;
  const storage = global.AppStorage;
  try {
    const haptics = pair('service/HapticService').map(m => m.HapticService);
    global.setTimeout = (fn, ms) => { pulses.push(ms); fn(); };
    const [oldPattern, currentPattern] = await sequential(haptics, h => {
      pulses = [];
      for (const enabled of [false,true]) {
        h.pulse(enabled); h.pulse(enabled,47); h.complete(enabled);
      }
      return pulses;
    });
    assert.deepEqual(currentPattern, oldPattern);
    const services = pair('service/SharedWordService').map(m => m.SharedWordService);
    const action = 'ohos.want.action.sendData';
    const records = [
      {utd:'general.plain-text',content:'   appear'},
      {utd:'general.image',content:'ignored'},
      {utd:'general.text',content:'glow'},
      {utd:'general.markdown',content:'[word](https://example.com)    '}
    ];
    const wants = [{}, {action,records}, {action,records:[]},
      {action,records,parameters:{lexiglowSharedText:' personal '}},
      {parameters:{lexiglowSharedText:'👀   '}},
      {parameters:{lexiglowSharedText:'first ' + 'x'.repeat(4089) + '💡tail'}},
      {action,records:[{utd:'general.text',content:'word   ' + ' '.repeat(4096) + 'b'}]}];
    for (const want of wants) {
      const [before, after] = await sequential(services, async service => {
        const values = new Map();
        global.AppStorage = {get:key => values.get(key),setOrCreate:(key,value) => values.set(key,value)};
        return [await service.textFromWant(want),await service.captureWant(want),[...values]];
      });
      assert.deepEqual(after,before);
    }
    console.log('PASS selection precedence, ShareKit filtering, UTF-16 boundaries and haptic timing');
  } finally {
    global.setTimeout = timeout;
    if (storage === undefined) delete global.AppStorage; else global.AppStorage = storage;
  }
}

function compareBackups() {
  const parsers = pair('service/BackupService').map(m => m.BackupService);
  const {DataExport, Word} = pair('model/AppModels')[0];
  const baseline = new DataExport();
  const word = Object.assign(new Word(), {id:1, word:'glow', meaning:'光', sourceBookId:'cet4'});
  baseline.words = [word];
  baseline.books = [{id:'cet4',name:'Book',category:'general',description:'',words:[word]}];
  baseline.session.items = [{word,type:'new'}];
  baseline.articles = [{id:77,title:'Reading',body:'💡 glow.',createdAt:10}];
  const common = {articleId:77,articleTitle:'Reading',paragraphKey:'p1:a',sentence:'💡 glow.',
    targetText:'glow',targetStart:3,createdAt:11};
  baseline.sentences = [{...common,id:'s1',wordId:1,note:'',recallEnabled:true}];
  baseline.pendingWords = [{...common,id:'p1',spelling:'glow'}];
  baseline.sentenceRecallAttempts = [{id:'r1',sentenceId:'s1',hinted:false,correct:true,durationMs:400,recordedAt:12}];
  let count = 0;
  function compare(input,valid) {
    const results = parsers.map(service => {
      try { return {ok:true,data:JSON.parse(JSON.stringify(service.parse(JSON.stringify(input))))}; }
      catch (e) { return {ok:false,error:e.message}; }
    });
    assert.equal(results[0].ok,valid,results[0].error || 'expected an invalid backup');
    assert.deepEqual(results[1],results[0]);
    const {BackupJson}=require(path.join(directories[1],'entry/src/main/ets/service/BackupJson.ets'));
    const json=new BackupJson();
    const text=JSON.stringify(input);
    for (let i=0;i<text.length;i+=173) json.append(text.slice(i,i+173));
    let segmented;
    try { segmented={ok:true,data:JSON.parse(JSON.stringify(parsers[1].preview(json)))}; }
    catch(e) { segmented={ok:false,error:e.message}; }
    assert.deepEqual(segmented,results[0],'segmented backup '+count);
    count++;
  }
  for (let version=1;version<=5;version++) compare({...baseline,version},true);
  for (const alter of [
    d => d.books.push(d.books[0]),
    d => d.settings.currentBookId = 'missing',
    d => d.session.completed = 1,
    d => d.session.items[0].word.sourceBookId = 'missing',
    d => d.sentences[0].wordId = 7,
    d => d.sentences[0].articleId = 78,
    d => d.sentences[0].targetStart = 2,
    d => d.sentences.push({...d.sentences[0],id:'s2'}),
    d => d.sentenceRecallAttempts[0].sentenceId = 's2',
    d => d.sentenceRecallAttempts.push(d.sentenceRecallAttempts[0]),
    d => d.pendingWords[0].articleId = 78,
    d => d.pendingWords[0].targetStart = 1,
    d => d.pendingWords.push({...d.pendingWords[0],id:'p2'}),
    d => d.pendingWords.push(d.pendingWords[0])
  ]) {
    const value = JSON.parse(JSON.stringify(baseline));
    alter(value);
    compare(value,false);
  }
  const app = pair('model/AppModels')[0];
  const rich = JSON.parse(JSON.stringify(baseline));
  rich.progress = [Object.assign(new app.WordProgress(),{wordId:1,reviewCount:1})];
  rich.records = [Object.assign(new app.ReviewRecord(),{id:1,wordId:1,itemType:'new'})];
  rich.plans = [Object.assign(new app.DailyPlan(),{date:'2024-02-29'})];
  rich.days = [Object.assign(new app.DaySummary(),{date:'2026-12-31',reviewCount:2})];
  rich.masteredWords = [{wordId:1,firstMasteredAt:1000}];
  rich.practiceResults = [{id:1,mode:'dictation',total:2,correct:1,durationMs:1,completedAt:2}];
  rich.practiceAttempts = [{id:'a1',wordId:1,mode:'meaning',correct:true,hinted:false,durationMs:5,recordedAt:7}];
  rich.glowRecords = [{date:'2026-12-30',earnedOn:'2026-12-31',reason:'study'}];
  rich.readingProgress = [{articleId:77,paragraphIndex:0,answers:[],completed:false,updatedAt:7}];
  compare(rich,true);
  const at = (d, path) => path.split('.').reduce((v,key)=>v[key],d);
  for (const path of ['settings','session','books.0','words.0','session.items.0','progress.0','records.0',
    'plans.0','days.0','masteredWords.0','practiceResults.0','practiceAttempts.0','glowRecords.0',
    'readingProgress.0','pendingWords.0','sentences.0','articles.0','sentenceRecallAttempts.0']) {
    for (const [key,old] of Object.entries(at(rich,path))) {
      if (typeof old === 'object' || ['totalCount','glowing','autoPronounce'].includes(key)) continue;
      const invalid = typeof old === 'number' ? [0.5, String(old), null, 9007199254740992] :
        typeof old === 'string' ? [false, null, 'bad\0value'] : [0,'true',null];
      for (const value of invalid) {
        const changed = structuredClone(rich);
        at(changed,path)[key] = value;
        try { compare(changed,false); } catch (e) { throw Error(path+'.'+key+' = '+JSON.stringify(value)+' '+e.message); }
      }
    }
  }
  for (const [path,value] of [
    ['settings.reminderHour',24],['settings.reminderMinute',60],['settings.currentBookId','\ufeff\u00a0'],
    ['settings.examDate','💡'.repeat(11)],['books.0.name','x'.repeat(161)],['books.0.description','a\u000bb'],
    ['records.0.result',3],['records.0.nextStrength',101],['records.0.reviewAt',8640000000000001],
    ['progress.0.wrongCount',2],['progress.0.level',101],['practiceAttempts.0.durationMs',3600001],
    ['days.0.knownCount',3],['practiceResults.0.correct',3],['plans.0.date','2025-02-29'],['session.index',251]
  ]) {
    const d = structuredClone(rich);
    at(d,path.slice(0,path.lastIndexOf('.')))[path.split('.').pop()] = value;
    compare(d,false);
  }
  for (const version of [1,2]) {
    const old = structuredClone(rich);
    old.version=version;
    old.records = Array.from({length:513},(_,i)=>({...rich.records[0],id:513-i,itemType:undefined}));
    delete old.settings.autoPronounceConfigured;
    delete old.settings.hapticsEnabled;
    delete old.progress[0].hesitationCount;
    compare(old,true);
  }
  const compact = {...rich,compact:true,wordIdentities:[{id:1,word:' glow '}]};
  compare(compact,true);
  compare({...compact,wordIdentities:[{id:'1',word:'glow'}]},false);
  compare({...compact,settings:{...rich.settings,autoPronounceConfigured:true,autoPronounce:'true'}},false);
  compare({...compact,settings:{...rich.settings,autoPronounceConfigured:false,autoPronounce:'true'}},true);
  const members=Array.from({length:513},(_,i)=>({...word,id:i+1,word:i?'glow'+i:'glow'}));
  for(const version of [1,2,3,4,5]) {
    const nested={...baseline,version,words:members,books:[{...baseline.books[0],words:members}]};
    compare(nested,true);
    for(const change of [{id:1},{id:514},{meaning:''},{word:'glow'},{phonetic:77}]) {
      const bad=structuredClone(nested);
      bad.books[0].words=members.map((w,i)=>i===512?{...w,...change}:w);
      compare(bad,version<3&&change.id===514);
    }
  }
  console.log('PASS',count,'v1–v5 backup conversions, field checks, Unicode lengths and reference diagnostics');
}

async function compareBackupWrites() {
  // File picker and fileIo stay simulated. Only the migrated side receives
  // fragments, including a multibyte string at the exact 20 MiB boundary.
  const {createHash} = require('node:crypto');
  const oldKit = kits['@kit.ArkTS'], oldFile = kits['@kit.CoreFileKit'];
  const encoder = new TextEncoder();
  kits['@kit.ArkTS'] = {util:{TextEncoder:class { encodeInto(s) { return encoder.encode(s); } }}};
  let events, mode, hash, written;
  kits['@kit.CoreFileKit'] = {
    picker:{DocumentSaveOptions:class {},DocumentViewPicker:class {
      async save(options) {
        events.push(['save',options.newFileNames,options.fileSuffixChoices]);
        return mode==='cancel'?[]:['test.json'];
      }
    }},
    fileIo:{OpenMode:{READ_WRITE:1,CREATE:2,TRUNC:4},
      async open(uri,flags){events.push(['open',uri,flags]);return {fd:3};},
      async write(fd,buffer) {
        if (mode==='zero') return 0;
        if (mode==='failed') throw Error('full');
        const n=mode==='short'?Math.min(buffer.byteLength,7):buffer.byteLength;
        hash.update(new Uint8Array(buffer,0,n));written+=n;return n;
      },
      async close(){events.push(['close']);if(mode==='close') throw Error('close failed');}
    }
  };
  try {
    const services=pair('service/TransferService');
    const block='💡'.repeat(16384);
    const small=['{\n','"text": "光💡"',', "list": [',']\n','}'];
    for (const scenario of ['cancel','short','failed','close','zero','limit','over']) {
      const parts=scenario==='limit'||scenario==='over'?Array(320).fill(block):small;
      if (scenario==='over') parts.push('x');
      mode=scenario;
      const run=async index=>{
        events=[];hash=createHash('sha256');written=0;
        let outcome;
        try {outcome=await services[index].TransferService.exportFile({},index?parts:parts.join(''));}
        catch(e){outcome=e.message;}
        return {outcome,events,written,digest:hash.digest('hex')};
      };
      const before=await run(0), after=await run(1);
      assert.deepEqual(after,before,scenario);
      if (scenario==='limit') assert.equal(after.written,20*1024*1024);
      if (scenario==='over') assert.equal(after.events.length,0);
    }
    console.log('PASS 7 paired save scenarios including multibyte 20 MiB boundary, cancellations, short writes, write and close errors');
  } finally {
    kits['@kit.ArkTS']=oldKit;
    kits['@kit.CoreFileKit']=oldFile;
  }
}

// Both previews and programmatic restores must reject malformed fields before
// consulting installation-local settings or opening the replacement transaction.
async function compareDamagedHistory() {
  const [oldApp] = pair('model/AppModels');
  const backup = new oldApp.DataExport();
  const word = Object.assign(new oldApp.Word(),{id:1,word:'glow',meaning:'光',sourceBookId:'cet4'});
  backup.words=[word];
  backup.books=[{id:'cet4',name:'Book',category:'general',description:'',words:[word]}];
  const history = Array.from({length:50000},(_,i) => Object.assign(new oldApp.ReviewRecord(), {
    id:1+(7919*i)%50000,wordId:1,result:i%3,previousLevel:2,nextLevel:3,reviewAt:1700000000000+i,responseMs:420
  }));
  const services=pair('service/LearningService');
  const cases = [
    [50000,'reviewAt',8640000000000001,'回忆时间数值不正确'],
    [49999,'result','2','回忆结果数值不正确'],
    [257,'id',256,'回忆记录有重复项'],
    [257,'wordId',2,'备份缺少学习记录对应的单词，无法完整恢复；请在原设备重新导出'],
    [256,'itemType',null,'记录类型不支持'],
    [1,'previousStrength',1.5,'原记忆强度数值不正确']
  ];
  for (const [id,key,value,message] of cases) {
    backup.records=history.map(row=>row.id===id?{...row,[key]:value}:row);
    const text=JSON.stringify(backup);
    for (const {BackupService} of pair('service/BackupService')) {
      assert.throws(()=>BackupService.parse(text),error=>error.message===message);
    }
    const {BackupJson}=require(path.join(directories[1],'entry/src/main/ets/service/BackupJson.ets'));
    const preview=new BackupJson();
    for (let i=0;i<text.length;i+=65536) preview.append(text.slice(i,i+65536));
    assert.throws(()=>pair('service/BackupService')[1].BackupService.preview(preview),err=>err.message===message);
    for (const m of services) {
      const touched=[];
      const service=Object.assign(Object.create(m.LearningService.prototype),{
        getSettings(){touched.push('settings');throw Error('settings touched');},
        repository:{getBooks(){touched.push('database');},restoreBackup(){touched.push('restore');}}
      });
      await assert.rejects(service.restoreDataNow(backup),error=>error.message===message);
      assert.deepEqual(touched,[]);
      assert.equal(JSON.stringify(backup)===text,true,'validation mutated the caller');
    }
  }
  console.log('PASS',cases.length,'damaged 50,000-row histories rejected identically before settings or database access');
}

async function comparePractice() {
  await require('./compare-practice.cjs').comparePractice(ts,directories);
}

async function compareBookTasks() {
  const [old,now]=pair('service/TransferService').map(m=>m.TransferService);
  const books=pair('service/LearningService').map(m=>m.LearningService.prototype);
  const word=i=>'term'+String.fromCharCode(97+i%26,97+Math.floor(i/26)%26,97+Math.floor(i/676));
  const list=Array.from({length:5000},(_,i)=>({word:word(i),meaning:'意思 '+i,example:'example '+i}));
  const files=['', 'a','Glow 光\nGLOW 再次','glow\t光\nmoon\t月亮','word,meaning\nglow,"光,亮"',
    'word,meaning\nglow,','\ufeff[{"word":"Glow","meaning":"光"}]', '{','{}','[null]','[{"word":"hi","meaning":3}]',
    '{"format":"ciying-learning-backup","words":[]}',JSON.stringify({name:' 月光 ',words:list}),
    JSON.stringify([...list,list[0]]),list.map(w=>w.word).join('\n'),
    'word,meaning\n'+list.map(w=>w.word+','+w.meaning).join('\n')];
  const run=async fn=>{try{return JSON.stringify(await fn());}catch(e){return 'Error '+e.message;}};
  for(const [i,source] of files.entries()) {
    const before=await run(()=>old.parse(source,' 样本 '));
    const after=await run(()=>now.parseAsync(source,' 样本 '));
    assert.ok(before===after,'import fixture '+i+' differs '+before.slice(0,80)+' / '+after.slice(0,80));
  }
  // queryWords returns Word instances, including empty optional text fields.
  const {Word}=pair('model/AppModels')[0];
  const dictionary=[...list,...Array.from({length:12000},(_,i)=>({word:'other'+i,meaning:'其他'})),
    {word:'  TERMAAA ',meaning:'最后一个',phonetic:'a',translation:'末'}].map(row=>Object.assign(new Word(),row));
  let queries=0, closed=0, visited=0;
  const repository=new (pair('repository/LearningRepository')[1].LearningRepository)({getStore:()=>({
    async querySql(sql){
      assert.match(sql,/AS dictionary_size FROM word ORDER BY id/);
      queries++;
      let row=-1;
      const names=['id','word','phonetic','meaning','example','translation','dictionary_size'];
      return {columnNames:names,getColumnIndex:key=>names.indexOf(key),
        goToNextRow(){if(++row>=dictionary.length)return false;visited++;return true;},
        getLong:i=>i===6?dictionary.length:row+1,getString:i=>dictionary[row][names[i]],close(){closed++;}};
    }
  })});
  for(const length of [0,1,511,512,513,5000,50000,50001]) {
    const items=Array.from({length},(_,i)=>({word:' '+word(i%5100).toUpperCase()+' ',meaning:i%3?' 自带 ':' ',
      example:i%5?'':'例句',phonetic:i%2?null:'a',translation:''}));
    const original=JSON.stringify(items);
    const results=[];
    for (const service of books) {
      const repo=service===books[0]?{queryWords:async()=>dictionary}:repository;
      results.push(await run(()=>service.resolveImportWords.call({repository:repo},items)));
      assert.ok(JSON.stringify(items)===original);
    }
    if (results[0]!==results[1]) {
      const a=JSON.parse(results[0]),b=JSON.parse(results[1]);
      assert.equal(b.length,a.length);
      const i=a.findIndex((entry,j)=>JSON.stringify(entry)!==JSON.stringify(b[j]));
      assert.deepEqual(b[i],a[i],'definition resolution differs at length '+length+', offset '+i);
      assert.fail('unexplained import result mismatch');
    }
  }
  const service=(name)=>require(path.join(directories[1],'entry/src/main/ets/service/'+name+'.ets'));
  const {BookImportTask}=service('BookImportTask');
  const {preparePreview,previewRows}=service('LibraryPageState');
  const owner={}, log=[];
  const task=BookImportTask.begin(owner,v=>log.push(v));
  const complete=await now.parseAsync(files.at(-1),'完整词书');
  const priorQueries=queries;
  const explicit=await books[1].resolveImportWords.call({repository},complete.words);
  assert.equal(explicit.length,5000);
  assert.equal(queries,priorQueries,'no dictionary I/O for complete definitions');
  const parsed=await now.parseAsync(files.at(-2),'批量',task);
  const ready=await books[1].resolveImportWords.call({repository},parsed.words,task);
  await preparePreview(ready,task);
  assert.equal(ready.length,5000);
  assert.equal(previewRows(ready)[0],'0');
  const percentages=log.map(value=>Number(value.match(/(\d+)%$/)[1]));
  assert.equal(percentages[0],0);
  assert.equal(percentages.at(-1),100);
  assert.ok(percentages.every((v,i)=>!i||v>percentages[i-1]));
  assert.equal(log.filter(x=>x.startsWith('匹配本地词典')).length,5);
  assert.equal(log.filter(x=>x.startsWith('补充释义')).length,10);
  assert.ok(task.finish(owner));
  const stopped=BookImportTask.begin(owner,v=>{if(v.startsWith('补充释义')) BookImportTask.cancel(owner);});
  await assert.rejects(books[1].resolveImportWords.call({repository},parsed.words,stopped),/取消/);
  assert.equal(BookImportTask.current(owner),undefined);
  visited=0;
  const cancelled=BookImportTask.begin(owner,v=>{if(v.startsWith('匹配本地词典')) BookImportTask.cancel(owner);});
  await assert.rejects(books[1].resolveImportWords.call({repository},parsed.words,cancelled),/取消/);
  assert.equal(visited,4096);
  assert.equal(queries,closed,'all dictionary cursors closed');
  const live=BookImportTask.begin(owner,()=>{});
  const running=BookImportTask.batch(['preview',...Array(50000).fill('光')],live);
  await Promise.resolve();
  const queued=BookImportTask.batch(['unknown'],live);
  const replacement=BookImportTask.begin(owner,()=>{});
  assert.deepEqual(await Promise.all([running,queued].map(p=>p.catch(e=>e.message))),['已取消导入','已取消导入']);
  assert.equal(live.finish(owner),false);
  await assert.rejects(BookImportTask.batch(['unknown'],replacement),/未知词书任务/);
  assert.deepEqual(await BookImportTask.batch(['preview','光',''],replacement),['1','1']);
  assert.ok(replacement.finish(owner));
  console.log('PASS monotonic progress 0-100%, 5 dictionary pages, 10 definition batches, supersession, cancel and queue recovery');
  console.log('PASS',files.length,'paired book files and 8 dictionary resolution sizes up to 50,001, cross-page precedence and immutable inputs');
}

async function compareCatalog() {
  const {DatabaseSync} = require('node:sqlite');
  const {writableStore}=require('./stress-backup.cjs');
  const schema=require('liblexiglow.so').transform('upgradeStore',['0']);
  const services=pair('service/LearningService');
  const word=(word,meaning='光')=>({word,meaning,phonetic:'/x/',example:'example',translation:'例句'});
  const words=Array.from({length:2051},(_,i)=>word('entry'+i,'释义'+i));
  words.splice(501,0,word(' ENTRY0 ','duplicate'),word('Entry500'),word("don't"),word('don’t'));
  const book={id:'a',category:'exam',name:'考试',description:'',words};
  const other={id:'b',category:'custom',name:'自定义',description:'',words:[word(' ENTRY0 ','自定义释义'),word('fork')]};
  const snapshot=db=>['word','word_book','word_book_item','app_meta'].map(table=>
    db.prepare('SELECT * FROM '+table+' ORDER BY rowid').all());
  const run=async index=>{
    const db=new DatabaseSync(':memory:');
    try {
      for(let i=0;i<schema.length;i+=2) db.exec(schema[i]);
      db.exec("PRAGMA foreign_keys=ON; INSERT INTO word VALUES(200,'preexisting','','','','');");
      const {repos,stats}=writableStore(db,pair);
      const repo=repos[index],states=[];
      const input=structuredClone({version:2,books:[book,other]});
      await repo.importCatalog(input);
      states.push(snapshot(db));
      await repo.importCatalog(input);
      states.push(snapshot(db));
      db.exec("DELETE FROM word_book_item WHERE book_id='a' AND order_index=10");
      await repo.importCatalog(input);
      states.push(snapshot(db));
      await repo.importCatalog({...input,version:1});
      states.push(snapshot(db));
      await repo.insertBook({...book,words:[word('entry0'),word('newword')]});
      states.push(snapshot(db));
      assert.deepEqual(input,{version:2,books:[book,other]});
      assert.deepEqual(states[1],states[0]);
      assert.deepEqual(states[3],states[2]);
      assert.deepEqual(db.prepare('PRAGMA foreign_key_check').all(),[]);
      return {states,stats};
    } finally { db.close(); }
  };
  const old=await run(0), current=await run(1);
  assert.deepEqual(current.states,old.states);
  assert(current.stats.scans<old.stats.scans);
  const inputs=[words,[],[word(' ')],[word('x','')],[word('x','光'.repeat(4001))],
    [word('x','💡'.repeat(2000))],[{...word('x'),phonetic:null}],
    [...words.slice(0,1024),{...word('a'),translation:3}]];
  for (const items of inputs) {
    const result=await Promise.all(services.map(async m=>{
      try {await m.LearningService.prototype.validateWords(items);return 'valid';}
      catch(e){return e.message;}
    }));
    assert.equal(result[1],result[0]);
  }
  console.log('PASS 5 paired catalog snapshots and',inputs.length,'preflight cases, full identity scans',
    old.stats.scans,'to',current.stats.scans,'with',current.stats.refreshes,'incremental reads');
}

async function comparePages() {
  await require('./compare-pages.cjs').comparePages(ts,directories);
}

async function compareStudy() {
  await require('./compare-study.cjs').compareStudy(ts,directories);
}

async function stressImport() {
  await require('./stress-import.cjs')(pair);
}

async function stressRestore() {
  await require('./stress-backup.cjs')(pair,kits,true);
}

async function stressBackup() {
  await require('./stress-backup.cjs')(pair,kits);
}

async function compareReports() {
  const {DatabaseSync} = require('node:sqlite');
  const db = new DatabaseSync(':memory:');
  const originalZone = process.env.TZ;
  const core = require('liblexiglow.so');
  let checks = 0;
  try {
    const schema = core.transform('upgradeStore',['0']);
    for (let i=0;i<schema.length;i+=2) {
      assert.equal(schema[i+1],'');
      db.exec(schema[i]);
    }
    let reads=0,closed=0;
    const store = {async querySql(sql, args=[]) {
      reads++;
      const query = db.prepare(sql);
      const names = query.columns().map(c => c.name);
      query.setReturnArrays(true);
      const rows = query.all(...args);
      let index = -1;
      return {
        columnNames:names,
        getColumnIndex:name => names.indexOf(name),
        goToFirstRow() { index=0; return index<rows.length; },
        goToNextRow() { return ++index<rows.length; },
        getLong:i => Number(rows[index][i] ?? 0), getDouble:i => Number(rows[index][i] ?? 0),
        getString:i => String(rows[index][i] ?? ''), close() { closed++; }
      };
    }};
    const managers = pair('repository/DatabaseManager').map(m => ({
      getStore:() => store, transaction:async action => action(new m.DatabaseTransaction(store))
    }));
    const repos = pair('repository/LearningRepository').map((m,i) => new m.LearningRepository(managers[i]));
    const model = pair('model/AppModels');
    const services = pair('service/LearningService').map((m,i) => Object.assign(Object.create(m.LearningService.prototype), {
      database:managers[i],repository:repos[i],getSettings:() => new model[i].UserSettings(),
      getSession:() => new model[i].StudySession()
    }));
    const compare = async (method,...args) => {
      const [before,after] = await sequential(repos,repo => repo[method](...args));
      assert.deepEqual(JSON.parse(JSON.stringify(after)),JSON.parse(JSON.stringify(before)),method+' '+args.join(' '));
      checks++;
    };
    await compare('getStatistics',now);
    db.exec("WITH RECURSIVE days(d,n) AS (VALUES('2024-02-29',1) UNION ALL SELECT date(d,'-1 day'),n+1 FROM days WHERE n<400) " +
      "INSERT INTO daily_summary SELECT d,2,2,1,4,900 FROM days; " +
      "INSERT INTO daily_glow VALUES('2024-03-01','2024-03-02','review_complete'),('2022-12-01','2022-12-02','extra_five_new')");
    const march=new Date(2024,2,1,12).getTime();
    reads=closed=0;
    const expected=await repos[0].getStatistics(march);
    assert.equal(expected.streak,400);
    assert.equal(reads,9);
    assert.equal(closed,reads);
    reads=closed=0;
    const actual=await repos[1].getStatistics(march);
    assert.deepEqual(JSON.parse(JSON.stringify(actual)),JSON.parse(JSON.stringify(expected)));
    assert.equal(reads,1);
    assert.equal(closed,reads);
    await compare('getStatistics',new Date(2024,2,2,12).getTime());
    db.exec("DELETE FROM daily_summary; DELETE FROM daily_glow");
    console.log('PASS statistics 9 reads to 1, leap day, 400 active days, inactive glow and historical markers');
    db.exec("INSERT INTO word_book VALUES('cet4','四级','builtin',''); INSERT INTO word_book VALUES('custom_1','💡','custom','');");
    const word = db.prepare("INSERT INTO word(id,word,phonetic,meaning,example,translation) VALUES(?,?,'',?,'','')");
    const progress = db.prepare('INSERT INTO word_progress(word_id,strength,review_count,wrong_count,last_review_at,next_review_at) VALUES(?,?,?,?,?,?)');
    const mastery = db.prepare('INSERT INTO mastered_word VALUES(?,?)');
    const review = db.prepare("INSERT INTO review_record(word_id,result,review_at,response_ms,previous_level,next_level,previous_strength,next_strength,item_type) VALUES(?,2,?,1200,0,1,0,?,?)");
    const day = db.prepare('INSERT INTO daily_summary VALUES(?,2,4,3,6,1200)');
    const strengths = [0,1,24,25,26,49,50,74,75,76,99,100];
    for (let i=1;i<=600;i++) {
      const strength = strengths[i%strengths.length];
      const timestamp = Date.UTC(2026,2,8,4,59,59,999)+i*60000;
      word.run(i,'word'+i,'光 "月" 📖 '+i);
      progress.run(i,strength,i%8===0?0:1,i%5,timestamp,timestamp+3600000);
      if (strength>=75) mastery.run(i,now-(i%16)*86400000);
      review.run(i,timestamp,strength,i%6===0?'review':'new');
      db.prepare('INSERT INTO word_book_item(book_id,word_id,order_index) VALUES(?,?,?)').run(i%3===0?'custom_1':'cet4',i,i);
    }
    for (const key of ['2026-12-24','2026-12-25','2026-12-27','2026-03-08','2026-11-01']) day.run(key);
    db.exec("INSERT INTO daily_glow VALUES('2026-12-26','2026-12-27','active'); INSERT INTO article(title,body,created_at) VALUES('🌟','abc',18000)");
    for (const zone of ['Asia/Shanghai','America/New_York']) {
      process.env.TZ = zone;
      for (const date of [now,Date.UTC(2026,2,8,7),Date.UTC(2026,10,1,6),Date.UTC(2026,11,27,17)]) {
        await compare('getStatistics',date);
        await compare('countDue',date);
      }
      await compare('getLearnedDates');
      for (const key of ['2026-03-07','2026-03-08','']) await compare('getLearnedWords',key);
    }
    for (const limit of [0,1,10.8,101,99999]) {
      await compare('getMistakes',3,limit);
      await compare('getConstellationWords',limit);
      await compare('getPracticeResults',limit);
    }
    for (const name of ['getBooks','getDays','getGlowRecords','allPlans','allRecords','allProgress','allWords',
      'allMasteredWords','backupNonBuiltinWords']) await compare(name);
    await compare('getHistory',77);
    const [originalText,currentText] = await sequential(services,service => service.exportDataNow());
    assert.equal(Buffer.compare(Buffer.from(originalText),Buffer.from(currentText)),0,'full backup differs');
    // Include a word with a long history, tied timestamps, missing IDs,
    // duplicate requests and a batch boundary. Compare every projected field.
    for (let i=0;i<5000;i++) review.run(77,now-Math.floor(i/9),i%101,'review');
    for (const n of [0,1,5,249,250,251,501]) {
      const ids=Array.from({length:n},(_,i)=>i%9===0?77:i%11===0?8080:i+1);
      reads=closed=0;
      const before=[];
      for (const id of ids) before.push(...await services[0].getHistory(id));
      assert.equal(reads,n);
      reads=closed=0;
      const after=await services[1].getSessionHistory(ids.map(String));
      assert.deepEqual(JSON.parse(JSON.stringify(after)),JSON.parse(JSON.stringify(before)));
      assert.equal(reads,Math.ceil(n/250));
      assert.equal(closed,reads);
    }
    const [sql,types,...args]=core.transform('reportQuery',['sessionHistory','77','9','77']);
    assert.equal(types,'iii');
    const plan=db.prepare('EXPLAIN QUERY PLAN '+sql).all(...args.map(Number)).map(row=>row.detail);
    assert.ok(plan.some(s=>s.includes('idx_record_word_time')),plan.join(' '));
    assert.ok(plan.some(s=>s.includes('INTEGER PRIMARY KEY')),plan.join(' '));
    assert.throws(()=>core.transform('reportQuery',['sessionHistory']));
    assert.throws(()=>core.transform('reportQuery',['sessionHistory',...Array(251).fill('1')]));
    console.log('PASS session history 250 reads to 1, 7 sizes up to 501, correct ordering, duplicates, ties and indexed top five');
    console.log('PASS',checks,'SQLite reporting and export reads across two time zones, identical',Buffer.byteLength(originalText),'byte v5 export');
  } finally {
    db.close();
    if (originalZone === undefined) delete process.env.TZ; else process.env.TZ = originalZone;
  }
}

async function compareLiveCommands() {
  const modules = pair('service/LiveStudyService');
  const run = async m => {
    const service = new m.LiveStudyService();
    const log = [];
    let available = true;
    let outcome = 0;
    // Exercise the lifecycle with a local stub only. The production entitlement stays disabled.
    service.available = async () => available;
    const kit = kits['@kit.LiveViewKit'].liveViewManager;
    for (const action of ['start','update','stop']) {
      kit[action+'LiveView'] = async view => {
        log.push([action,view]);
        if (outcome === 'reject') throw new Error('simulated platform rejection');
        return {resultCode:outcome};
      };
    }
    const state = {startedAt:now-3000,total:40,completed:2,paused:false,durationMs:180000};
    const invoke = async (action,input=state) => {
      const result = await service[action](input);
      log.push([result,service.active,service.sequence,service.lastState.completed]);
    };
    await invoke('stop'); await invoke('update'); await invoke('start',{...state,startedAt:0});
    available=false; await invoke('start'); available=true;
    outcome=1; await invoke('start'); outcome=0;
    await Promise.all([invoke('start'),invoke('start'),invoke('update',{...state,completed:6})]);
    outcome=1; await invoke('update',{...state,completed:12}); outcome='reject';
    await invoke('update'); await invoke('stop'); outcome=0;
    await invoke('start'); available=false; await invoke('update'); await invoke('stop');
    return log;
  };
  const [before,after] = await sequential(modules,run);
  assert.deepEqual(after,before);
  console.log('PASS Live View start/update/stop serialization, unavailable devices, rejections and recovery');
}

(async () => {
  const checks = [compareForms,compareTimers,compareWav,compareVoices,compareQueries,compareEffects,compareBackups,compareReports,compareLiveCommands,compareStudy,comparePractice,comparePages,compareCatalog,compareBookTasks];
  const requested = process.argv.slice(3);
  if (requested.includes('stressRestore')) checks.push(stressRestore);
  if (requested.includes('stressBackup')) checks.push(stressBackup);
  if (requested.includes('stressImport')) checks.push(stressImport);
  if (requested.includes('compareDamagedHistory')) checks.push(compareDamagedHistory);
  if (requested.includes('compareBackupWrites')) checks.push(compareBackupWrites);
  for (const test of checks) {
    if (requested.length && !requested.includes(test.name)) continue;
    try { await test(); } catch (error) { console.error(test.name, error); process.exitCode = 1; }
  }
})().finally(() => {
  Module._load = load;
  require.extensions['.ets'] = originalEts;
  Date.now = realNow;
});
