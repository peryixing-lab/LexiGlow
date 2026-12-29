const assert = require('node:assert/strict');
const path = require('node:path');
const fs = require('node:fs');
const pages = {
  SpellingChallengePage:['switchMode','start','runTimer','submit','saveEvidence','next','saveResult','loadResults'],
  MeaningChallengePage:['startRound','submit','saveEvidence','next'],
  ClozeChallengePage:['updateClock','start','select','saveEvidence','next','saveResult','loadResults'],
  SentenceRecallPage:['updateClock','canAnswer','submit','saveEvidence','next']
};

function method(source,name) {
  const pattern = new RegExp('^  private (?:async )?'+name+'\\([^\\n]*?\\): [^\\n{]+\\{[^]*?\\n  \\}', 'gm');
  const matches=source.match(pattern);
  assert.equal(matches?.length,1,name);
  return matches[0];
}

function compareSource(file,original,current) {
  const name=path.basename(file,'.ets');
  if (!pages[name]) return false;
  assert.doesNotMatch(current,/\bpracticeStep\(/);
  function unchanged(text) {
    for (const key of pages[name]) {
      const fn=method(text,key);
      text=text.replace(fn,fn.slice(0,fn.indexOf('{'))+'{}');
    }
    return text;
  }
  current=current.replace(/^import \{ [a-zA-Z ,]+ \} from '..\/service\/PracticePageState';\n/,'')
    .replace('import { shuffledLetters, spellingHint }','import { shuffledLetters, spellingHint, spellingMatches, dictationMatches }')
    .replace('import { hasSentenceTarget, maskedMemorySentence }','import { hasSentenceTarget, maskedMemorySentence, sentenceRecallMatches }');
  if (name==='MeaningChallengePage') original=original.replace("import { meaningAnswers } from '../utils/MeaningMatcher';\n",'');
  assert.equal(unchanged(current),unchanged(original),name+' unrelated source change');
  const boundary=original.indexOf('\n  @Builder')>=0?'\n  @Builder':'\n  build()';
  assert.equal(current.slice(current.indexOf(boundary)),original.slice(original.indexOf(boundary)));
  console.log('PASS',name,'unchanged rendering, layout, handlers and state declarations outside migrated methods');
  return true;
}

async function comparePractice(ts,roots) {
  const ets=roots.map(dir=>path.join(dir,'entry/src/main/ets'));
  const adapter=require(path.join(ets[1],'service/PracticePageState.ets'));
  let checks=0;
  for (const [name,methods] of Object.entries(pages)) {
    const recall=name==='SentenceRecallPage', spelling=name==='SpellingChallengePage';
    const cloze=name==='ClozeChallengePage',meaning=name==='MeaningChallengePage';
    const factories=ets.map(dir=>{
      const source=fs.readFileSync(path.join(dir,'pages',name+'.ets'),'utf8');
      const text='class Page {\n'+methods.map(m=>method(source,m)).join('\n')+'\n}';
      const js=ts.transpileModule(text,{compilerOptions:{target:ts.ScriptTarget.ES2021}}).outputText;
      const helpers={...adapter,...require(path.join(dir,'utils/SpellingUtils.ets')),
        ...require(path.join(dir,'utils/SentenceRecallUtils.ets')),...require(path.join(dir,'utils/MeaningMatcher.ets'))};
      const instantiate=new Function(...Object.keys(helpers),'HapticService','LearningService','setInterval',js+'\nreturn Page;');
      return async scenario=>{
        const trace=[];
        const log=name=>(...args)=>{trace.push([name,...args]);};
        const sample=['','a','AB','abc','Cat','bad!','tool','foxtrot','GLow','last','finish','hidden'].map((word,id)=>
          ({word,id:id+1,meaning:id%3?'光':'亮'}));
        const service={getSettings:()=>({hapticsEnabled:true}),getSpellingWords:async()=>sample,
          getChallengeWords:async()=>sample,getPracticeResults:async()=>Array.from({length:22},(_,id)=>
            ({id,mode:['spelling','cloze','dictation'][id%3]})), savePracticeResult:async(...args)=>log('result')(...args)};
        const Page=instantiate(...Object.values(helpers),{pulse:log('pulse')},{getInstance:()=>service},
          (_cb,ms)=>{log('timer')(ms);return 31;});
        const page=Object.assign(new Page(),{
          service,active:true,visible:true,foreground:true,areaVisible:true,appBackground:false,destinationVisible:true,
          evidenceBusy:false,evidenceError:'',saveError:'',error:'',busy:false,loading:false,saving:false,saved:false,
          answered:false,complete:false,answer:'lo',correct:false,correctCount:1,answeredCount:2,independentCorrect:1,
          hintedCorrect:0,hintUsed:true,skippedCount:1,index:0,total:2,mode:'spelling',selectedId:0,
          version:1,requestVersion:1,generation:1,preferredIds:[],words:[1,2],questions:[1,2],memories:[1,2],
          current:()=>({id:3,word:{id:77},correctId:5,targetText:'lo'}),word:{id:7},
          clock:{pause:log('pause'),resume:log('resume'),reset:log('reset'),duration:()=>94000},
          journal:{beginQuestion:log('begin'),pause:log('journal pause'),resume:log('journal resume'),
            record:async(...args)=>{log('save')(...args);}},
          challenge:{submit:answer=>answer==='光',getCorrectCount:()=>2,next:log('next'),start:log('round')},
          pause:log('pause'),finish:log('finish'),syncQuestion:log('sync'),question:log('question'),
          clearTimer:log('clear'),tick:log('tick'),getUIContext:()=>({getFocusController:()=>({clearFocus:log('blur')})})
        });
        if (spelling) page.current=()=>({id:7,word:'Glow'});
        await scenario(page,log);
        for (let i=0;i<5;i++) await Promise.resolve();
        return JSON.parse(JSON.stringify({trace,page}));
      };
    });
    async function check(scenario) {
      const original=await factories[0](scenario);
      const migrated=await factories[1](scenario);
      assert.deepEqual(migrated,original,name+' scenario '+checks);
      checks++;
    }
    for (let mask=0;mask<128;mask++) {
      await check(async p=>{
        p.answered=!!(mask&1); p.selectedId=p.answered?5:0;
        p.loading=!!(mask&2);p.complete=!!(mask&4);p.active=!(mask&8);
        p.visible=p.destinationVisible=!(mask&16);p.appBackground=!!(mask&32);p.foreground=!p.appBackground;
        p.hintUsed=!!(mask&64);
        if (recall || cloze) p.updateClock();
        if (spelling) p.runTimer();
        if (cloze) p.select({wordId:5});else p.submit();
      });
      await check(async p=>{
        p.answered=!!(mask&1);p.selectedId=p.answered?5:0;p.index=mask&2?1:0;
        p.busy=p.evidenceBusy=!!(mask&4);
        p.error=p.evidenceError=p.saveError=mask&8?'retry':'';
        p.complete=!!(mask&16);p.loading=!!(mask&32);p.destinationVisible=!p.loading;
        await p.next(!!(mask&64));
      });
    }
    for (const outcome of ['success','stale','error','inactive']) await check(async p=>{
      p.answered=true;p.selectedId=5;
      p.journal.record=async()=>{
        if (outcome==='error') throw Error('full');
        if (outcome==='stale') {p.version++;p.generation++;p.requestVersion++;}
        if (outcome==='inactive') p.active=false;
      };
      await p.saveEvidence();
      await p.next();
    });
    if (spelling || meaning) await check(async p=>{if (meaning) await p.startRound();else await p.start();});
    if (spelling || cloze) for (const mode of ['dictation','spelling','cloze']) await check(async p=>{
      p.mode=mode;p.complete=true;await p.saveResult();
    });
    if (spelling || recall) for (const answer of ['','  ','glow','Glow','lo','LO','lo!','wrong']) {
      for (const mode of ['spelling','dictation']) await check(p=>{p.mode=mode;p.answer=answer;p.submit();});
    }
  }
  console.log('PASS',checks,'paired practice controller traces across four pages including retry, expiry and visibility');
}
module.exports={compareSource,comparePractice};
