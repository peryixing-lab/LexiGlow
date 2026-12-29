// Execute the actual non-rendering page methods against deterministic service and timer doubles.
const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const methods={
  MistakeBookPage:['load','shareMistakes'],
  LearnedWordsPage:['initialize','loadWords','search','pickDate','hasKnownDates','selectedCount'],
  BooksPage:['visibleBooks'],
  ProfilePage:['reminderLabel'],
  ReadingRecallPanel:['load','allAnswered','correctCount','save'],
  ArticlePage:['load','openWord','loadWordMemory','savePending','setFlag','saveMemory','shareToLexiNote','restorePosition','moved'],
  SentenceCollectionPage:['filtered','sourceOptions','choices','updateMemory','practiceFiltered'],
  Index:['openWord','openRelatedWord','leaveRoute','toggleFavorite','toggleNewWord','shareCurrentWordToLexiNote',
    'loadStudyWord','pronounce','autoPronounceWord','prepareImport','importFile','importPasted','renameBook','exportBook',
    'openList','scheduleSearch','search','refreshFilteredWords','openWordBySpelling','setBook','saveTarget',
    'changeTheme','changeAutoPronounce','saveReminder','refreshReminderStatus','unresolvedCount','previewWords',
    'confirmImport','saveEditedWord','todayNewCount','refreshExperience','openRecommendedPractice','finishOnboarding','openActivity','activeBookName',
    'todayActionLabel','isLearningTool','openPrimaryRoute','closeWorkspaceTool','workspaceAction']
};
function method(source,name) {
  const pattern=name==='visibleBooks'? /^  get visibleBooks\(\): WordBook\[\] \{[^]*?\n  \}/gm :
    name==='hasKnownDates'? /^  private hasKnownDates\(\): boolean \{[^\n]+\}$/gm :
    name==='allAnswered'? /^  private allAnswered\(\): boolean \{[^\n]+\}$/gm :new RegExp('^  (?:private )?(?:async )?'+name+'\\([^\\n]*?\\): [^\\n{]+\\{[^]*?\\n  \\}', 'gm');
  const found=source.match(pattern);
  assert.equal(found?.length,1,name);
  assert(!found[0].includes('@Builder'));
  return found[0];
}
function mask(text,page) {
  for (const name of methods[page]) {
    const fn=method(text,name);
    text=text.replace(fn,fn.slice(0,fn.indexOf('{'))+'{}');
  }
  return text;
}
function compareSource(file,original,current) {
  const page=path.basename(file,'.ets');
  assert.doesNotMatch(current,/\b(?:wordStep|speechStep|profileStep|libraryStep|homeStep|studyStep|studyKey)\(/);
  if (page==='AudioFlowPage') {
    const expected=original.replaceAll('audioCoreMeaning(this.currentWord().meaning)','audioWordMeaning(this.currentWord())')
      .replaceAll('audioEnglishExample(this.currentWord().example)','audioWordExample(this.currentWord())')
      .replace('audioCoreMeaning, audioEnglishExample,','audioWordMeaning, audioWordExample,');
    assert.equal(current,expected,'AudioFlowPage may only read the precomputed cues');
    return true;
  }
  if (!methods[page]) return false;
  current=current.replace(/^import \{ [a-zA-Z ,]+ \} from '..\/service\/LibraryPageState';\n/,'');
  if(page==='Index') {
    // Only the existing subtitle may show progress. All other visual markup
    // and animations must remain identical, including the idle subtitle.
    current=current.replace("import { historyWords } from '../service/HomePageState';\n",'')
      .replace("import { BookImportTask } from '../service/BookImportTask';\n",'')
      .replace("  @Local importProgress: string = '';\n",'')
      .replace("subtitle: this.importProgress || '读取 DOCX", "subtitle: '读取 DOCX")
      .replaceAll("    if (BookImportTask.cancel(this)) { this.busy = false; }\n",'')
      .replace("        if ((name === 'Import' || name === 'EditWord') && BookImportTask.cancel(this)) { this.busy = false; }\n",'')
      .replace("        if ((name === 'Import' || name === 'EditWord') && !this.pathStack.getAllPathName().includes(name) && BookImportTask.cancel(this)) {\n          this.busy = false;\n        }\n",'')
      .replace("if (this.importName !== value && BookImportTask.cancel(this)) { this.busy = false; } ",'')
      .replace("if (this.importText !== value && BookImportTask.cancel(this)) { this.busy = false; } ",'')
      .replace('UserSettings, WordEnrichment, DataExport','UserSettings, DaySummary, WordEnrichment, DataExport');
    require('./compare-study.cjs').compareSource(mask(original,page),mask(current,page));
    return true;
  }
  current=current.replace("import { readingStep } from '../service/ReadingPageState';\n",'');
  current=current.replace("import { readingStep, pendingSelection, linkSentence } from '../service/ReadingPageState';",
      "import { originalSentence, experienceId } from '../utils/ExperienceUtils';")
    .replace("import { readingStep, noteRows, noteChoices, noteTarget } from '../service/ReadingPageState';\n",'')
    .replace('hasSentenceTarget, SentenceRecallTarget','hasSentenceTarget, sentenceTargetChoices, SentenceRecallTarget');
  assert.equal(mask(current,page),mask(original,page),page+' rendering or unrelated code changed');
  console.log('PASS',page,'unchanged builders, handlers, lifecycle and state declarations outside migrated methods');
  return true;
}
const json=value=>JSON.parse(JSON.stringify(value));
async function comparePages(ts,roots) {
  const dirs=roots.map(r=>path.join(r,'entry/src/main/ets'));
  const lib=(dir,name)=>require(path.join(dir,name+'.ets'));
  const adapter={...lib(dirs[1],'service/ReadingPageState'),...lib(dirs[1],'service/HomePageState'),...lib(dirs[1],'service/BookImportTask'),...lib(dirs[1],'service/LibraryPageState')};
  const count={};
  const fixtures={};
  for (const [page,names] of Object.entries(methods)) {
    count[page]=0;
    fixtures[page]=dirs.map(dir=>{
      const text=fs.readFileSync(path.join(dir,page==='ReadingRecallPanel'?'components':'pages',page+'.ets'),'utf8');
      const executable=page==='LearnedWordsPage'?[...names,'asDate']:names;
      const body='class Page {\n'+executable.map(n=>method(text,n)).join('\n')+'\n}';
      const js=ts.transpileModule(body,{compilerOptions:{target:ts.ScriptTarget.ES2021}}).outputText;
      const helpers={...adapter};
      for (const f of ['model/AppModels','model/ArticleModels','model/ExperienceModels','model/PendingWordModels',
        'utils/ArticleTokenizer','utils/ExperienceUtils','utils/SentenceRecallUtils','utils/TimeUtils']) Object.assign(helpers,lib(dir,f));
      return async run=>{
        const trace=[],timers=new Map();
        const log=key=>(...args)=>{trace.push([key,...json(args)]);};
        const api={};
        const env={...helpers,TransferService:api,ReminderService:api,ScrollAlign:{START:0},AppStorage:{get:()=>''},
          setTimeout:(fn,delay)=>{log('timer')(delay);timers.set(delay,fn);return delay;},
          clearTimeout:id=>{timers.delete(id);log('clear')(id);},
          LexiNoteBridgeService:{shareMarkdownToLexiNote:log('share'),buildSentenceNoteMarkdown:m=>m.note+'|'+m.sentence,
            buildWordNoteMarkdown:w=>w.word,buildMistakeBookMarkdown:(items,day)=>[items.length,day]}
        };
        for (const name of ['Experience','PendingWord','Learning','AudioFlow','Article','Audio']) env[name+'Service']={getInstance:()=>api};
        const Page=new Function(...Object.keys(env),js+'\nreturn Page;')(...Object.values(env));
        const p=Object.assign(new Page(),{service:api,toast:log('toast'),busy:false,importProgress:'',active:true,generation:3,ready:true,
          wordVersion:1,requestVersion:2,experienceVersion:3,restoreTimer:-1,positionTimer:-1,positionRestored:false,
          stopSpeech:log('speech'),readingScroller:{scrollToIndex:log('jump')},flushPosition:log('flush'),
          getUIContext:()=>({getHostContext:()=>({}),getPromptAction:()=>({showToast:log('toast')})}),
          pathStack:{pushPathByName:log('push'),size:()=>0},onRecall:log('recall'),preferredIds:[6],
          readingPick:new helpers.ReadingRecommendation(),workspaceTool:'',workspaceQuery:'glow',useWorkspace:()=>true});
        const result=await run(p,api,helpers,log,timers);
        return json({trace,result,p});
      };
    });
  }
  const check=async (page,run)=>{
    const original=await fixtures[page][0](run);
    const current=await fixtures[page][1](run);
    assert.deepEqual(current,original,page+' trace '+count[page]);
    count[page]++;
    return current;
  };
  const random=Math.random;
  Math.random=()=>0.125;
  try {

    for (let i=0;i<8;i++) await check('BooksPage',p=>{
      const books=['builtin','custom','other','custom'].map((category,id)=>({id,category}));
      p.snapshot={books}; p.workspace=!!(i&4);p.filterIndex=i%4;
      return [p.visibleBooks,p.visibleBooks===books];
    });
    for (const enabled of [false,true]) for (const [hour,minute] of [[0,0],[9,7],[19,25],[23,59]]) {
      await check('ProfilePage',p=>{
        p.settings={reminderEnabled:enabled,reminderHour:hour,reminderMinute:minute};return p.reminderLabel();
      });
    }
    for (const page of ['LearnedWordsPage','MistakeBookPage']) for(const size of [0,1,49,50]) {
      for (const scenario of ['ok','fail','stale','busy','end']) for(const reset of [true,false]) {
        await check(page,async(p,api,h,log)=>{
          p.words=[{id:1}];p.loading=scenario==='busy';p.hasMore=scenario!=='end';
          p.selectedDate='2026-12-26';p.query='hello';p.listScroller={scrollTo:log('scroll')};
          api.getLearnedWords=api.getMistakes=async(...args)=>{
            log('query')(...args);
            if(scenario==='fail')throw Error('read failed');
            if(scenario==='stale'){p.generation++;p.requestVersion++;}
            return Array.from({length:size},(_,i)=>({id:i+2}));
          };
          if(page==='LearnedWordsPage')await p.loadWords(reset);
          else {await p.load(reset);await p.shareMistakes();}
        });
      }
    }
    for(const days of [[],[''],['2026-10-23','2025-01-02',''],['2026-10-23']]) {
      await check('LearnedWordsPage',async(p,api,h,log,timers)=>{
        p.selectedDate='';p.words=[];p.searchTimer=-1;p.query='';p.listScroller={scrollTo:log('scroll')};
        api.getLearnedDates=async()=>days.map((date,i)=>({date,count:i+2}));
        api.getLearnedWords=async(...args)=>{log('words')(...args);return [];};
        p.getUIContext=()=>({showDatePickerDialog:log('picker')});
        await p.initialize();p.pickDate();
        const result=[p.hasKnownDates(),p.selectedCount(),p.totalLearned];
        p.selectedDate=''; p.pickDate();result.push(p.selectedCount());
        p.search('g');p.search('glow');assert(timers.has(180));timers.get(180)();await Promise.resolve();
        return result;
      });
    }
    for(const query of ['','  Glow ',' 　','Hi’s','\ufeff中 文\u00a0',' %_\\💡 ']) {
      for(const state of ['ok','fail','stale','absent']) await check('Index',async(p,api,h,log,timers)=>{
        Object.assign(p,{searchVersion:3,searchTimer:-1,words:[{id:1}],openWord:log('word')});
        api.getWords=async(...args)=>{
          log('words')(...args);
          if(state==='stale')p.searchVersion++;
          if(state==='fail')throw Error();
          return [{id:2}];
        };
        api.findWordBySpelling=async word=>{log('spelling')(word);return state==='absent'?undefined:{id:2};};
        await p.openList('Words','cet4','favorites',query);
        await p.openWordBySpelling(query);
        p.scheduleSearch('x');p.scheduleSearch(query);assert(timers.has(180));
        timers.get(180)();await Promise.resolve();
        p.search=log('search');p.pathStack.getAllPathName=()=>['WordList','WordDetail'];
        p.refreshFilteredWords('favorites');p.refreshFilteredWords('new');
      });
    }
    // Exercise the actual detail and voice callbacks. A late rejection
    // must have exactly the same effect as in the original page.
    for (const book of ['', 'custom_7']) for (const state of ['ok','fail','stale','staleError']) {
      for (const route of ['Learn','WordList','WordDetail']) for (const quick of [true,false]) {
        await check('Index',async(p,api,h,log)=>{
          Object.assign(p,{wordLoadVersion:5,session:{mode:quick?'quick':'normal'},restoring:false,
            currentWord:{id:10,word:'glow'},currentProgress:{strength:45},enrichment:{id:3},startQuickTimer:log('timer')});
          p.pathStack.getAllPathName=()=>route==='WordDetail'?['Learn',route]:[route];
          p.pathStack.pop=log('pop');
          api.getBookWord=async(...a)=>{log('book')(...a);return {id:8,word:'moon'};};
          api.getWord=async(...a)=>{log('word')(...a);return {id:8,word:'moon'};};
          api.getProgress=async id=>{log('progress')(id);return {id,strength:12};};
          api.getHistory=async id=>[id];
          api.getWordEnrichment=async id=>{
            if(state.startsWith('stale'))p.wordLoadVersion++;
            if(state==='fail'||state==='staleError')throw Error();
            return {id};
          };
          if (book) await p.openWord(8,book); else await p.openRelatedWord(8);
          await p.shareCurrentWordToLexiNote();
          p.leaveRoute('WordDetail');await Promise.resolve();
        });
      }
    }
    for(let i=0;i<16;i++)await check('Index',async(p,api,h,log)=>{
      Object.assign(p,{busy:!!(i&1),currentWord:{id:4},currentProgress:{favorite:!!(i&2),isNewWord:!!(i&4)},
        refresh:log('refresh'),refreshFilteredWords:log('filter')});
      api.getProgress=async()=>p.currentProgress;
      for (const key of ['setFavorite','setNewWord']) api[key]=async(...a)=>{log(key)(...a);if(i&8)throw Error();};
      await p.toggleFavorite();await p.toggleNewWord();
    });
    for(let mask=0;mask<64;mask++)await check('Index',async(p,api,h,log)=>{
      const word={id:9,word:'flow'};
      Object.assign(p,{active:!(mask&1),appForeground:!(mask&2),wordLoadVersion:3,currentWord:word,
        autoPronunciationNotice:'',pronunciationMessage:'',snapshot:{settings:{autoPronounce:!!(mask&4)}},
        session:{index:0,items:[{word}]}});
      let route='Learn';
      p.pathStack.getAllPathName=()=>[route];
      p.pronunciation={cancel:log('cancel'),play:async(text,context,valid,notify)=>{
        log('before')(text,valid());
        if(mask&8)route='WordDetail';
        if(mask&16)p.wordLoadVersion++;
        if(mask&32)p.currentWord={id:10,word:'lit'};
        log('after')(valid());if(valid())notify('playing','play');
      }};
      api.getProgress=async()=>({favorite:true});
      api.getWordEnrichment=async()=>{if(mask&16)p.wordLoadVersion++;return {};};
      api.speak=async text=>{log('speak')(text);throw Error(mask&8?'未安装音色':'');};
      await p.loadStudyWord();await p.pronounce(word.word);
      await p.autoPronounceWord(word,4);await p.autoPronounceWord(word,4);
    });
    for(const state of ['ok','cancel','empty','fail','busy','missing'])await check('Index',async(p,api,h,log)=>{
      Object.assign(p,{busy:state==='busy',importName:'词书',importText:'glow 光',context:()=>({}),
        listBookId:state==='missing'?'':'custom_4',renameText:' 新书　',refresh:async()=>log('refresh')()});
      const result=()=>{
        if(state==='cancel')throw Error('已取消选择文件');
        if(state==='fail')throw Error();
        return {name:'Book',words:state==='empty'?[]:[{word:'glow',meaning:'光'}]};
      };
      api.importFile=result;api.parse=result;api.parseAsync=result;
      api.resolveImportWords=async rows=>{log('resolve')(rows);return rows;};
      api.renameBook=async(...a)=>{log('rename')(...a);result();};
      api.exportBook=async id=>{log('getBook')(id);return result().words;};
      api.exportBookFile=async(...a)=>{log('saveBook')(...a);return state==='empty'?'':'path';};
      await p.importFile();await p.importPasted();await p.renameBook();await p.exportBook('csv');
    });
    for (const n of [0,1,100,101,300]) for (const missing of [true,false]) await check('Index',async(p,api,h,log)=>{
      p.pendingWords=Array.from({length:n},(_,id)=>({word:'w'+id,meaning:missing&&id%2?' \ufeff　':' 光 '}));
      const result=[p.unresolvedCount(),p.previewWords().map(w=>w.word)];
      api.importWords=async()=>n;p.pathStack.clear=log('clear');p.refresh=log('refresh');
      await p.confirmImport();return result;
    });
    for (const editIndex of [-1,0,1]) for (const editHeadword of ['  glow  ',' Moon ','  ','　Shine\ufeff']) {
      for(const meaning of ['','中文']) await check('Index',async(p,api,h,log)=>{
        Object.assign(p,{editIndex,editHeadword,editId:8,editPhonetic:' /a/ ',editExample:' a ',editTranslation:' 甲 ',
          editMeaning:meaning,pendingWords:[{word:'Glow'},{word:'moon'}],detailBookId:'test',refresh:log('refresh'),
          search:log('search')});
        p.pathStack.pop=log('pop');
        api.updateBookWord=async(...args)=>{log('update')(...args);return args[2];};
        api.getProgress=async()=>({});api.getHistory=async()=>[];
        await p.saveEditedWord();
      });
    }
    for(const state of ['ok','failed','notified','skipped','denied','inactive','complete','unregistered']) {
      for(const [enabled,hour,minute] of [[true,'0','0'],[true,'23','59'],[true,'24','00'],[true,'7','60'],
        [true,'','20'],[true,'07','08'],[true,'１２','3'],[true,'9\n','5'],[false,'bad',''],[false,'13','3']]) {
        await check('Index',async(p,api,h,log)=>{
          const settings=new h.UserSettings();
          Object.assign(p,{snapshot:{settings,stats:{days:[{date:h.dateKey(),newCount:state==='complete'?20:5}]}},
            active:state!=='inactive',reminderHour:hour,reminderMinute:minute,refreshVersion:0,
            context:()=>({}),copySettings:()=>json(p.snapshot.settings),refresh:async()=>log('refresh')()});
          p.saveSettings=async next=>{log('settings')(next);return state!=='failed';};
          api.configure=async(...args)=>{log('configure')(...args);if(state==='denied')throw Error('denied');};
          api.status=async()=>({notificationEnabled:state!=='notified',dailyReminderId:state==='unregistered'?-1:10,
            dailySkippedToday:state==='skipped'});
          await p.saveReminder(enabled);
        });
      }
      await check('Index',async(p,api,h,log)=>{
        const settings=new h.UserSettings();p.snapshot={settings};p.copySettings=()=>json(settings);
        api.clearSession=log('clear');api.updateSettings=log('update');p.refresh=log('refresh');
        p.saveSettings=log('save');
        await p.setBook('custom_1');await p.saveTarget(50);await p.changeTheme('dark');
        await p.changeAutoPronounce(false);await p.changeAutoPronounce(true);
      });
    }
    for (const n of [0,1,3]) for (const saved of [[],[1],[1,-1,2],[0,1,2,2]]) {
      for(const state of ['ok','completed','busy','fail','stale','error']) await check('ReadingRecallPanel',async(p,api,h,log)=>{
        p.article={id:8,questions:Array.from({length:n},(_,i)=>({answer:i}))};
        p.answers=[];p.ready=false;p.completed=false;
        let progress={articleId:8,paragraphIndex:5,answers:saved.slice(),completed:state==='completed',updatedAt:0};
        api.reading=async()=>{if(state==='error') throw Error();return json(progress);};
        let failed=false;
        api.saveReading=async next=>{
          log('write')(next);
          if(state==='fail'&&!failed){failed=true;throw Error();}
          if(state==='stale')p.generation++;
          progress=next;
        };
        await p.load();
        const snap=()=>json([p.answers,p.completed,p.allAnswered(),p.correctCount(),p.error]);
        const steps=[snap()];
        p.busy=state==='busy';
        await p.save();steps.push(snap());
        for(let i=0;i<n;i++) {
          await p.save(i,i);steps.push(snap());
          await p.save(i,(i+1)%3);steps.push(snap());
        }
        await p.save();steps.push(snap());
        return [steps,progress];
      });
    }
    for(const source of ['', '0:0','1:0','2:0','missing']) for(const saved of [0,1,100]) {
      for(const start of [-1,0,1,3,99]) await check('ArticlePage',async(p,api,h,log,timers)=>{
        const article={id:-1,body:'First.\nSecond.\nLast.'};
        api.get=async()=>article; api.reading=async()=>({paragraphIndex:saved});
        p.sourceKey=source;p.articleId=-1;p.source={setData:log('data'),totalCount:()=>3};
        await p.load();p.moved(start);p.restorePosition();p.restorePosition();timers.get(100)();
        p.moved(start);p.moved(start);timers.get(350)();
      });
    }
    for(const position of [0,7,12,21]) for(const scenario of ['new','missing','saved','unrelated','reject','stale']) {
      await check('ArticlePage',async(p,api,h,log)=>{
        const body='Anne’s glow glows. 💡 glow!';
        p.article={id:8,title:'Reading',personNames:['ANNE','Glow'],body};
        const w={id:41,word:'glow'};
        const sel=h.originalSentenceSelection(body,'0:0',position);
        api.lookupCandidates=async()=>scenario==='missing'?[]:[w];
        api.getProgress=async()=>({favorite:true,isNewWord:false});
        api.getWordEnrichment=async()=>({});
        api.sentences=async()=>['saved','unrelated'].includes(scenario)?
          [{id:'a',articleId:8,wordId:41,paragraphKey:scenario==='saved'?'0:0':'2:0',sentence:sel.sentence,note:'old'}]:[];
        api.save=log('pending');api.setFavorite=log('favorite');api.setNewWord=log('new');
        api.saveSentence=async item=>{log('save')(item);if(scenario==='reject') throw Error('failed');if(scenario==='stale')p.wordVersion++;};
        await p.openWord('glow','0:0',position);
        const loaded=json([p.noteDraft,p.memory,p.memorySaved,p.contextPersonName,p.lookupError]);
        if(scenario==='missing') {await p.savePending();await p.savePending();}
        else {p.noteDraft='新笔记💡';await p.setFlag(true);await p.setFlag(false);await p.saveMemory();}
        await p.shareToLexiNote();p.memory.sentence='';await p.shareToLexiNote();
        return loaded;
      });
    }
    for(let bits=0;bits<32;bits++) await check('ArticlePage',async(p,api,h,log)=>{
      p.selectedWord={id:bits&1?2:0,word:'x'};p.selectedProgress={favorite:!!(bits&2),isNewWord:!!(bits&4)};
      p.flagSaving=!!(bits&8);p.lookupLoading=!!(bits&16);p.pendingSaved=p.flagSaving;p.memorySaving=p.flagSaving;
      p.memory={sentence:bits&2?'Glow.':''};api.getProgress=async()=>p.selectedProgress;
      api.setFavorite=log('favorite');api.setNewWord=log('new');api.saveSentence=log('sentence');api.save=log('pending');
      await p.setFlag(true);await p.setFlag(false);await p.saveMemory();await p.savePending();
    });
    for(const query of ['',' Glow ','A','空','🌙','note\nA','zz']) for(const source of ['','A','B','不存在']) {
      for(const state of ['toggle','select','stale','fail','busy']) await check('SentenceCollectionPage',async(p,api,h,log)=>{
        p.queryText=p.targetQuery=query;p.sourceFilter=source;p.editingId='s0';p.busy=state==='busy';
        p.memories=Array.from({length:14},(_,i)=>({id:'s'+i,articleTitle:i%2?'A':'B',sentence:'💡 Glow again, Glow.',
          targetText:'Glow',targetStart:i%4?3:5,recallEnabled:i%3===0,note:i%3?'note':'🌙'}));
        p.hasTarget=h.hasSentenceTarget;p.load=log('load');p.practiceFiltered();
        api.saveSentence=async item=>{log('save')(item);if(state==='stale')p.generation++;if(state==='fail')throw Error();};
        await p.updateMemory(p.memories[0],state==='toggle'?undefined:{text:'again',start:8});
        return [p.filtered().map(x=>x.id),p.sourceOptions(),p.choices({sentence:'Glow again. '.repeat(64)})];
      });
    }

    const tools=['PracticeLibrary','Articles','Sentences','Mistakes'];
    const actions=[...tools,'Search','Today','Review','Word','Pronounce','Spelling','Dictation','MeaningChallenge',
      'Cloze','Recommended','Recall','Retry','Read','Constellation','unknown'];
    for(const action of actions) for(let flags=0;flags<16;flags++) await check('Index',async(p,api,h,log)=>{
      p.busy=!!(flags&1);p.pathStack.size=()=>flags&2?2:0;p.useWorkspace=()=>!!(flags&4);
      p.readingPick.article.id=flags&8?-8:0;p.workspaceTool='Sentences';p.snapshot={dailyWord:{word:'Glow',id:3}};
      for(const fn of ['openList','startToday','beginStudy','openWord','openPractice','openRecommendedPractice',
        'openSentenceRecall','refreshExperience','openReading']) p[fn]=log(fn);
      api.speak=async word=>log('play')(word);
      p.workspaceAction(action);return p.isLearningTool(action);
    });
    for(const before of [...tools,'']) for(const after of [...tools,'other']) await check('Index',(p,api,h,log)=>{
      p.workspaceTool=before;p.refreshExperience=log('refresh');
      p.openPrimaryRoute(after);p.openPrimaryRoute(after);p.closeWorkspaceTool();
    });
    for(const mode of ['','cloze','meaning','spelling','dictation','other']) for(const fail of [true,false]) {
      await check('Index',async(p,api,h,log)=>{
        p.recommendation={mode,wordIds:[7,3]};p.openPrimaryRoute=log('primary');
        api.stop=async()=>{log('stop')();if(fail)throw Error();};
        await p.openRecommendedPractice();
      });
    }
    for(const index of [-1,0,1,3,8]) for(const state of ['ok','complete','noData','fail','stale']) {
      await check('Index',async(p,api,h,log)=>{
        const day=h.dateKey();
        p.snapshot={books:[{id:'b',name:'Book'}],settings:{currentBookId:state==='noData'?'x':'b'},
          stats:{days:state==='noData'?[]:[{date:'old',newCount:5},{date:day,newCount:7},{date:day,newCount:9}]}};
        p.todayComplete=()=>state==='complete';
        api.getSession=()=>{log('session')();return {index,items:[3,8,3].map(id=>({word:{id}})),startedAt:Date.now()-5000};};
        api.attempts=async()=>[];
        api.getHistory=async id=>{log('history')(id);return [{wordId:id,result:0,reviewAt:Date.now()-1,responseMs:4500}];};
        // Compare the requested word sequence at the service boundary. The
        // SQLite comparison additionally verifies the actual batched result.
        api.getSessionHistory=async ids=>(await Promise.all(ids.map(id=>api.getHistory(Number(id))))).flat();
        api.recommendations=async()=>{if(state==='fail')throw Error();return state==='noData'?[]:[{article:{id:10}}];};
        api.recallRecommendations=async()=>{if(state==='stale')p.experienceVersion++;return [{id:'s0'},{id:'s1'}];};
        await p.refreshExperience();
        return [p.activeBookName(),p.todayActionLabel(),p.todayNewCount()];
      });
    }
    for(const name of ['AudioFlow','Night','Desk']) for(let mask=0;mask<16;mask++) {
      await check('Index',async(p,api,h,log)=>{
        p.activityOpening=!!(mask&1);p.ready=!!(mask&2);api.isActive=()=>!!(mask&4);api.stop=log('stop');
        for(const fn of ['getAudioWords','getNightWords','getDeskWords'])api[fn]=async n=>{
          log(fn)(n);if(mask&8)throw Error();return [{id:1}];
        };
        await p.openActivity(name);
      });
    }
    for(const foundation of ['sprint','zero','steady']) for(const fail of [true,false]) {
      await check('Index',async(p,api,h,log)=>{
        p.foundation=foundation;p.copySettings=()=>({});p.selectedBook='cet4';p.selectedTarget=8;
        p.refresh=log('refresh');p.preloadCommonRoutes=log('preload');p.beginStudy=log('begin');
        api.updateSettings=async s=>{log('settings')(s);if(fail)throw Error();};
        await p.finishOnboarding();
      });
    }
  } finally { Math.random=random; }
  console.log('PASS paired page controller traces',JSON.stringify(count));
}
module.exports={compareSource,comparePages};
