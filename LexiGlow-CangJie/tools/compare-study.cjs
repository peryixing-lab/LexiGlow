const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const methods = ['startToday','beginStudy','showAnswer','judge','undoJudgment','microSpellingActive',
  'checkMicroSpelling','startQuickTimer','handleStudyKey','completedCount'];
const method = (source,name) => {
  const pattern = new RegExp('^  (?:private )?(?:async )?'+name+'\\([^\\n]*?\\)[:\\w <>]*\\{[^]*?\\n  \\}', 'gm');
  const matches = source.match(pattern);
  assert.equal(matches?.length,1,name);
  return matches[0];
};

// Only these non-rendering controllers can change. Retain the full reveal
// animation, route handlers, UI annotations, builders and component state.
function compareSource(original, current) {
  function renderSource(text) {
    for (const name of methods) {
      const fn = method(text,name);
      const tail = name === 'showAnswer' ? fn.slice(fn.indexOf('    HapticService.pulse(')) : '}';
      if (name === 'showAnswer') assert(tail.includes('animateTo'));
      text = text.replace(fn,fn.slice(0,fn.indexOf('{')+1)+tail);
    }
    return text;
  }
  current = current.replace('await this.service.exportParts()', 'await this.service.exportData()');
  assert.equal(renderSource(current),renderSource(original),'Index UI or unrelated code changed');
  console.log('PASS Index UI including',original.match(/^  @Builder/gm).length,'builders, reveal animation and all non-migrated methods');
}

const keyNames = ['ESCAPE','P','R','S','SPACE','ENTER','1','2','3','J','K','L','UNKNOWN'];
const KeyCode = Object.fromEntries(keyNames.map((key,i)=>['KEYCODE_'+key,10+i]));
async function compareStudy(ts,directories) {
  const controllers = directories.map(root => {
    const ets = path.join(root,'entry/src/main/ets');
    const file = fs.readFileSync(path.join(ets,'pages/Index.ets'),'utf8');
    const body = 'class Page {\n'+methods.map(name=>method(file,name)).join('\n')+'\n}';
    const output = ts.transpileModule(body,{compilerOptions:{target:ts.ScriptTarget.ES2021}}).outputText;
    const trace = [];
    const event = name => (...args)=>{ trace.push([name,...args]); };
    const stop = {getInstance:()=>({stop:event('stop')})};
    const env = {KeyCode,KeyType:{Down:1},ReviewResult:{FORGET:0,FUZZY:1,KNOW:2},
      spellingMatches:require(path.join(ets,'utils/SpellingUtils.ets')).spellingMatches,
      HapticService:{pulse:event('pulse'),complete:event('complete')}, LiveStudyService:stop,AudioService:stop,AudioFlowService:stop,
      setInterval:(_fn,ms)=>{trace.push(['interval',ms]);return 42;}};
    const Page = new Function(...Object.keys(env),output+'\nreturn Page;')(...Object.values(env));
    return async run => {
      trace.length=0;
      const page = Object.assign(new Page(),{
        snapshot:{settings:{spellingRecall:true,hapticsEnabled:true}},currentWord:{id:3,word:'Glow'},
        currentProgress:{strength:75},spellingAnswer:'lo',busy:false,answerVisible:false,spellingEditing:false,
        ready:true,openingStudy:false,studyNavigationVersion:7,undoAvailable:true,startedAt:Date.now()-1500,
        session:{index:0,mode:'quick',startedAt:Date.now()-100,items:[{type:'review',word:{id:3}},{type:'new',word:{id:4}}]},
        pathStack:{getAllPathName:()=>['Learn'],replacePathByName:event('route'),pushPathByName:event('push')},
        getUIContext:()=>({getFocusController:()=>({clearFocus:event('blur')})}),reduceMotion:true,
        leaveStudy:event('leave'),pronounce:event('play'),toggleFavorite:event('favorite'),stopQuickTimer:event('stopTimer'),
        updateLiveStudy:event('live'),loadStudyWord:async()=>{trace.push('load');},refresh:async()=>{trace.push('refresh');},
        toast:event('toast'),todayComplete:()=>false,openPrimaryRoute:event('primary')
      });
      const result = await run(page,trace,event);
      return JSON.parse(JSON.stringify({result,trace,page}));
    };
  });
  let count = 0;
  async function check(run) {
    const before = await controllers[0](run);
    const after = await controllers[1](run);
    assert.deepEqual(after,before,'study trace '+count);
    count++;
  }
  for (let mask=0;mask<32;mask++) {
    for (const keyCode of Object.values(KeyCode)) await check((p,_,log)=>{
      p.busy=!!(mask&1); p.answerVisible=!!(mask&2); p.spellingEditing=!!(mask&4);
      p.session.index=mask&8?2:0; p.judge=log('judge');
      return p.handleStudyKey({type:mask&16?0:1,keyCode});
    });
  }
  for (const ms of [-1001,-1,0,1,999,1000,179999,180000,180001,900000]) {
    for (const busy of [true,false]) for (const route of ['Learn','WordDetail']) {
      await check(p=>{
        p.pathStack.getAllPathName=()=>[route]; p.busy=busy; p.startedAt=p.session.startedAt=Date.now()-ms;
        p.showAnswer(); p.showAnswer(); p.startQuickTimer();
      });
    }
  }
  for (const word of ['Glow','O','123','again!','odd\n','ABC','a'.repeat(30),'b'.repeat(31)]) {
    for (const strength of [0,74,75,100]) await check(p=>{
      p.currentWord.word=word; p.currentProgress.strength=strength;
      const active = p.microSpellingActive(); p.checkMicroSpelling(); return active;
    });
  }
  for (const mode of ['quick','today','review','mistake','onboarding']) for (const index of [0,1,2]) {
    await check(async(p,_,log)=>{
      p.session.index=index;p.session.mode=mode;p.service={getSession:()=>p.session};p.beginStudy=log('begin');
      p.startToday();return [p.completedCount('review'),p.completedCount('new')];
    });
    for (const kind of ['normal','empty','stale','failure']) await check(async p=>{
      p.service={startSession:async()=>{
        if (kind==='empty') p.session.items=[];
        if (kind==='stale') p.studyNavigationVersion++;
        if (kind==='failure') throw Error('offline');
        return {...p.session,mode,index};
      }};
      await p.beginStudy(mode);
    });
  }
  for (const result of [0,1,2]) for (const scenario of ['busy','hidden','wrongWord','end','next','failure','stale','done']) {
    await check(async(p,trace)=>{
      p.answerVisible=scenario!=='hidden';p.busy=scenario==='busy';p.recalledMs=500;
      if (scenario==='wrongWord') p.currentWord.id++;
      if (scenario==='end') p.session.index=2;
      p.service={record:async(r,ms)=>{
        trace.push(['record',r,ms]);
        if (scenario==='failure') throw Error('full');
        if (scenario==='stale') p.studyNavigationVersion++;
        return {...p.session,index:scenario==='done'?2:1};
      },canUndo:()=>true};
      await p.judge(result);
    });
  }
  for (const route of ['Learn','Summary']) for (const scenario of ['ok','busy','disabled','stale','failure']) {
    await check(async p=>{
      p.pathStack.getAllPathName=()=>[route];p.busy=scenario==='busy';p.undoAvailable=scenario!=='disabled';
      p.service={undoLast:async()=>{
        if (scenario==='stale') p.studyNavigationVersion++;
        if (scenario==='failure') throw Error('failed');
        return p.session;
      }};
      await p.undoJudgment();
    });
  }
  console.log('PASS',count,'paired study page traces including keyboard, clock rollback, stale sessions and save failures');
}
module.exports={compareStudy,compareSource};
