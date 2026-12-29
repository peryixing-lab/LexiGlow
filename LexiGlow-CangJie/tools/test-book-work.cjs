// Exercise the deployed N-API transport with real typed-array views and tasks.
const assert = require('node:assert/strict');
const core = require('liblexiglow.so');
const index = (op, values, labels=[]) => {
  const backing = Float64Array.from([-71,...values,-19]);
  const view = backing.subarray(1,backing.length-1);
  const used = core.backupIndex(op,view,labels);
  assert.equal(backing[0],-71);
  assert.equal(backing.at(-1),-19);
  return Array.from(view.subarray(0,used));
};
const max = Number.MAX_SAFE_INTEGER;
assert.deepEqual(index('words',[0,max,0,7,4,7,4,max],['Glow','moon','Moon',' glow ']),[3,2]);
assert.deepEqual(index('words',[5,1,5,2,5,1],['Glow','moon','Glow']),[0,1]);
assert.deepEqual(index('words',[],[]),[]);
assert.deepEqual(index('map',[2,0,max,3,9,max,10,0]),[max,3,9,max]);
assert.deepEqual(index('inventory',[3,12,20,1,2,20,12,1,12],['custom','general']),[1,0,0,0]);
assert.deepEqual(index('links',[2,7,max,max,7,max]),[]);
assert.throws(()=>index('words',[0,8,4,8],['one','two']),/冲突/);
assert.throws(()=>index('words',[0,8,6,8],['one','two']),/学习会话单词/);
assert.throws(()=>index('words',[0,8,0,8],['one','one']),/重复编号/);
assert.throws(()=>index('words',[0,8,2,7],['one','one']),/自定义单词/);
assert.throws(()=>index('links',[1,5,6]),/缺少学习记录/);
assert.throws(()=>index('links',[2,7]),/不完整/);
assert.throws(()=>index('words',[0,1]),/不完整/);
assert.throws(()=>index('inventory',[2,7,8,10,7],['general']),/不完整/);
assert.throws(()=>index('map',[1,2,3]),/不完整/);
assert.throws(()=>index('unique',[9,9],['词书单词']),/重复单词编号/);
assert.throws(()=>index('unknown',[]));
assert.throws(()=>core.backupIndex('map',new Float32Array(2),[]));
assert.throws(()=>core.backupIndex('map',new Float64Array(4098),[]));
for (const bad of [0,-1,NaN,Infinity,0.2,max+1]) {
  assert.throws(()=>index('map',[bad,10]));
  assert.throws(()=>index('links',[1,2,bad]));
}
const sentence=['s1','p:a','🚀 glow','glow'];
assert.deepEqual(index('sentences',[1,-7,-7,3,max],sentence),[]);
assert.deepEqual(index('drafts',[0,0,3],['d1','glow','p','🚀 glow','glow']),[]);
assert.deepEqual(index('unique',[-7,7],['阅读进度']),[]);
assert.throws(()=>index('unique',[-7,-7],['阅读进度']),/阅读进度有重复项/);
assert.throws(()=>index('sentences',[1,-7,7,3,9],sentence),/来源文章不存在/);
assert.throws(()=>index('sentences',[1,-7,-7,1,9],sentence),/位置不一致/);
assert.throws(()=>index('sentences',[0,0,3,9,0,3,9],[...sentence,'s2',...sentence.slice(1)]),/来源有重复项/);
assert.throws(()=>index('drafts',[1,-3,0],['d1','glow','p','glow','glow']),/不完整/);
const n = 100000;
const labels = Array.from({length:n},(_,i)=>'glow'+i);
const ids = new Float64Array(2*n);
const links = new Float64Array(2*n+1);
links[0]=n;
for(let i=0;i<n;i++) {
  ids[i*2]=0; ids[i*2+1]=i+1;
  links[i+1]=i+1;links[n+i+1]=n-i;
}
assert.equal(core.backupIndex('words',ids,labels),n);
for(let i=0;i<n;i++) assert.equal(ids[i],i);
assert.equal(core.backupIndex('links',links,[]),0);
links[2*n]=n+1;
assert.throws(()=>core.backupIndex('links',links,[]),/缺少学习记录/);
const unique=links.subarray(1,n+1);
unique[n-1]=unique[0];
assert.throws(()=>core.backupIndex('unique',unique,['学习进度']),/学习进度有重复项/);
console.log('PASS numeric backup mapping, references, offsets, invalid values and 100,000 IDs');

(async()=>{
  assert.throws(()=>core.prepareBook([]));
  assert.throws(()=>core.prepareBook(['parseBook',null]));
  await assert.rejects(core.prepareBook(['unknown']),/未知词书任务/);
  await assert.rejects(core.prepareBook(['heads']),/50000/);
  await assert.rejects(core.prepareBook(['parseBook','text','A','word,meaning\nglow,']),/meaning/);
  await assert.rejects(core.prepareBook(['editPreview','0','MoOn','月','moon','光']),/已经有这个单词/);
  await assert.rejects(core.prepareBook(['editPreview','2','x','光']),/字段不完整/);
  assert.deepEqual(await core.prepareBook(['editPreview','1','glow',' ','Moon','月']),['1','0']);
  assert.deepEqual(await core.prepareBook(['editPreview','0','glow','亮','Moon','月']),['0','0','1']);
  const open=()=>core.transform('openBookTask',[])[0];
  const close=id=>core.transform('closeBookTask',[id]);
  const spaces=['\t','\n','\v','\f','\r',' ','\u00a0','\u1680','\u2028','\u2029','\u202f','\u205f','\u3000','\ufeff',
    ...Array.from({length:11},(_,i)=>String.fromCharCode(0x2000+i))];
  const strings=[...spaces,'','\u0085','\u180e','\u200b','\u2060','💡','中','é',' 𐐷 词　',spaces.join('')];
  const definitions=strings.flatMap(s=>[s+'glow'+s,s+' 光💡 '+s,'','','','','','','']);
  const trimmed=await core.prepareBook(['fillDefinitions',...definitions]);
  strings.forEach((s,i)=>{
    assert.equal(trimmed[i*5],(s+'glow'+s).trim());
    assert.equal(trimmed[i*5+1],(s+' 光💡 '+s).trim());
  });
  const empty=strings.map((s,i)=>s.trim()?null:String(i)).filter(v=>v!==null);
  assert.deepEqual(await core.prepareBook(['preview',...strings]),[String(empty.length),...empty]);
  console.log('PASS Unicode trim parity for import words, meanings and preview');
  const id=open(), another=open();
  const names=['managed',id,'heads','GLOW','  moon','any','glow'];
  const snapshot=core.prepareBook(names);
  names.fill('changed');
  await snapshot;
  assert.deepEqual(await core.prepareBook(['managed',id,'lookupPage','Glow','glow']),['3','1','0','1']);
  await core.prepareBook(['managed',another,'heads','moon']);
  close(id);
  await assert.rejects(core.prepareBook(['managed',id,'preview','x']),/已取消导入/);
  assert.deepEqual(await core.prepareBook(['managed',another,'lookupPage','Glow','moon']),['0','1']);
  close(another);
  for(const fields of [['heads',...Array(50000).fill('Long Headword ')],
                       ['preview',...Array(50000).fill('  word  ')],
                       ['parseBook','text','name','word,meaning\n'+('test,example\n').repeat(5000)]]) {
    const ticket=open();
    const pending=core.prepareBook(['managed',ticket,...fields]);
    close(ticket);
    await assert.rejects(pending,/已取消导入/);
  }
  console.log('PASS native cancellation for headword index, preview and CSV, isolated tickets and stale handle rejection');
  const rows=Array.from({length:5000},(_,i)=>'word'+String.fromCharCode(97+i%26,97+Math.floor(i/26)%26,97+Math.floor(i/676))+',词义');
  const source='word,meaning\n'+rows.join('\n');
  let ticks=0;
  const timer=setInterval(()=>{ticks++;},1);
  const all=await Promise.allSettled([
    core.prepareBook(['parseBook','text','a',source]),
    core.prepareBook(['parseBook','text','b',source]),
    core.prepareBook(['parseBook','text','c',source+'\nextra,多']),
    core.prepareBook(['preview',...Array.from({length:50000},(_,i)=>i%2?'光':'')]),
    core.prepareBook(['fillDefinitions',' glow ','','','sample','','光','/g/','x','示例'])
  ]).finally(()=>clearInterval(timer));
  assert.equal(all[0].value.length,25001);
  assert.equal(all[0].value[0],'a');
  assert.equal(all[1].value[0],'b');
  assert.deepEqual(all[0].value.slice(1),all[1].value.slice(1));
  assert.equal(all[2].status,'rejected');
  assert.match(all[2].reason.message,/5000/);
  assert.deepEqual(all[3].value,['25000',...Array.from({length:100},(_,i)=>String(i*2))]);
  assert.deepEqual(all[4].value,['glow','光','/g/','sample','示例']);
  assert.ok(ticks>0,'event loop must run while large jobs are pending');
  assert.deepEqual(await core.prepareBook(['preview','光','']),['1','1']);
  console.log('PASS concurrent Cangjie book jobs, copy isolation, 5,000/5,001 rows, 50,000 previews and failure recovery, timer ticks',ticks);
})().catch(e=>{console.error(e);process.exitCode=1;});
