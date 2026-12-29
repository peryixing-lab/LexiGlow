const assert=require('node:assert/strict');
const fs=require('node:fs');
const path=require('node:path');
const Module=require('node:module');
const ts=require(process.env.LEXIGLOW_TYPESCRIPT || path.join(process.env.DEVECO_STUDIO_HOME ||
  '/Applications/DevEco-Studio.app/Contents','plugins/openharmony/ace-server/node_modules/typescript'));
require.extensions['.ets']=(m,file)=>m._compile(ts.transpileModule(fs.readFileSync(file,'utf8'),{
  compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2021}
}).outputText,file);
const source=name=>require(path.join(__dirname,'../entry/src/main/ets',name+'.ets'));
const {BackupJson}=source('service/BackupJson');
const {BackupService}=source('service/BackupService');
const {DataExport,Word}=source('model/AppModels');
const core=require('liblexiglow.so');
assert.throws(()=>core.transform('backupScan',['0','0','-1']),/字段/);
const sample={header:'🍎\\"',a:Array.from({length:513},(_,i)=>({i,text:'💡,]{"\\\r\n中文',sub:[{},[0,1]]})),
  b:[true,false,0,-2.3e8,'',null,[],{}],c:[],d:{deep:[2,3]}};
const text=JSON.stringify(sample,null,2);
function stream(input,size) {
  const json=new BackupJson();
  for(let i=0;i<input.length;i+=size) json.append(input.slice(i,i+size));
  return json.finish();
}
for(const size of [7,59,8192,32768,65536]) assert.deepEqual(stream('\ufeff'+text,size),sample);
for(const raw of ['{"a":[1],"\\u0061":[2]}','{"a":[1],"a":false}', '{"__proto__":[1],"constructor":[3]}',
  '{"a":[1],"\\u0061":{"b":[]}}', '{"a":"🙂\\\\\\"","b":[1e-4,null,"\\ud800"]}']) {
  assert.deepEqual(stream(raw,1),JSON.parse(raw));
}
const full='{"a":['+Array(256).fill('1').join(',');
for (const raw of [full+', ]}',full+',,2]}',full+',}',full+',',full+']',full+']}{',full+']}\u0000',
  '{"x": [1,2}]}','{"a":[{"b":"\\q"}]}','{"a":["\\\\\\"', '{"a":[0 1]}','{"a":[1],}', '{"b":1}[]']) {
  assert.throws(()=>JSON.parse(raw));
  assert.throws(()=>stream(raw,19),/完整的 JSON/);
}
// Nested arrays have a separate page counter. Other fields can occur
// before or after words and can themselves contain arrays.
const bookRows=Array.from({length:769},(_,i)=>({id:i+1,text:'中💡 [\\"] },',parts:[{},i]}));
for (const n of [0,1,255,256,257,512,513,769]) {
  const value={words:[1],books:[{id:1,words:bookRows.slice(0,n),extra:[true,{}]},
    {words:[],id:2},{words:[null,'book',[],[1,2]],id:3}],tail:[['test',[1,2]],false]};
  for (const step of [29,65536]) assert.deepEqual(stream(JSON.stringify(value),step),value);
}
for (const raw of ['{"books":[{"words":[1],"\\u0077ords":[2],"n":[]},{"words":[]}]}',
  '{"books":[{"words":[1],"words":null,"__proto__":[2]}]}',
  '{"books":[{"words":[[0,1],null,{"list":[1,2]}]}],"books":[{"words":[]}]}' ]) {
  assert.deepEqual(stream(raw,1),JSON.parse(raw));
}
const prefix='{"books":[{"words":['+Array(256).fill('{"text":"a,b"}').join(',');
for(const end of [', ]}]}',',,{}]}]}',',1',']}',']},]}',']}] extra}',',{} }]}']) {
  assert.throws(()=>JSON.parse(prefix+end));
  assert.throws(()=>stream(prefix+end,37),/完整的 JSON/);
}
const left=new BackupJson(),right=new BackupJson();
left.append(prefix+',');right.append('{"books":[{"words":["');
left.append('4]}]}');right.append('🌙"]}]}');
assert.deepEqual(left.finish(),JSON.parse(prefix+',4]}]}'));
assert.deepEqual(right.finish(),{books:[{words:['🌙']}]});
assert.throws(()=>core.transform('backupScan',['0','0','-1','[]']),/字段/);
assert.throws(()=>core.transform('backupWords',['I1']),/字段/);
console.log('PASS nested books, two page counters, escaped names, duplicate keys, isolation and damaged nested pages');
const file={};
let offset,closes,selected,bytes,size,step,maxRead;
const picker={DocumentSelectOptions:class {},DocumentViewPicker:class {async select(){return selected;}}};
const fileIo={OpenMode:{},open:async()=>file,stat:async()=>({size}),close:async f=>{assert.equal(f,file);closes++;},
  async read(fd,buffer,options){
    maxRead=Math.max(maxRead,buffer.byteLength);
    const n=Math.min(step,options?.length ?? buffer.byteLength,bytes.length-offset);
    new Uint8Array(buffer).set(bytes.subarray(offset,offset+n));
    offset+=n;
    return n;
  }};
const original=Module._load;
Module._load=function(name,...args) {
  if(name==='@kit.CoreFileKit') return {fileIo,picker};
  if(name==='@kit.ArkTS') return {util:{TextDecoder:{create(enc,options){
    const dec=new TextDecoder(enc,options);
    return {decodeToString:(b,opt)=>dec.decode(b,opt)};
  }}}};
  if(name.startsWith('@kit.')) return {};
  return original.call(this,name,...args);
};
const {TransferService}=source('service/TransferService');
Module._load=original;
async function pick(input,limit,diagnostic,extra=0,cancel=false) {
  selected=cancel?[]:['sample.json'];
  offset=closes=maxRead=0;
  bytes=Buffer.from(input);size=bytes.length+extra;step=limit;
  const preview=TransferService.importBackup({});
  if (diagnostic) await assert.rejects(preview,diagnostic);
  else assert.deepEqual(await preview,expected);
  assert.equal(closes,cancel?0:1);
  assert.ok(maxRead<=65536);
}
const data=new DataExport();
const word=Object.assign(new Word(),{id:1,word:'glow',meaning:'萤光💡',sourceBookId:'cet4'});
data.words=[word]; data.books=[{id:'cet4',name:'Book',category:'general',description:'',words:[word]}];
const good=JSON.stringify(data);
const expected=BackupService.parse(good);
(async()=>{
  await pick('\ufeff'+good,1);
  await pick(' '.repeat(65535)+'\n'+good,599);
  await pick(good+' '.repeat(20*1024*1024-Buffer.byteLength(good)),65536);
  await pick('',1,/20 MB/);
  await pick(good,7,/20 MB/,20*1024*1024);
  await pick(good,1,/未能完整读取/,5);
  await pick(good+'x',400,/完整的 JSON/);
  await pick(Buffer.concat([Buffer.from(good),Buffer.of(0xe2,0x82)]),1,/编码有误/);
  await pick(Buffer.concat([Buffer.from(full+',,1]}'),Buffer.of(255)]),3,/编码有误/);
  await pick(good,1,/取消/,0,true);
  const {BookImportTask}=source('service/BookImportTask');
  selected=['sample.csv']; bytes=Buffer.from('word,meaning\nglow,发光\nmoon,月亮'); size=bytes.length;
  offset=closes=0; step=3;
  const owner={};
  const cancelled=BookImportTask.begin(owner,stage=>{
    if (stage.startsWith('读取词书')) BookImportTask.cancel(owner);
  });
  await assert.rejects(TransferService.importFile({},cancelled),/取消/);
  assert.equal(closes,1);
  assert.equal(offset,3,'cancellation must stop before the next short read');
  offset=0;
  const phases=[];
  const next=BookImportTask.begin(owner,stage=>phases.push(stage));
  assert.equal((await TransferService.importFile({},next)).words.length,2);
  assert.equal(offset,size);
  assert.equal(closes,2);
  assert.match(phases.at(-1),/35%$/);
  next.finish(owner);
  assert.equal(phases.at(-1),'');
  console.log('PASS file cancellation after short read closes descriptor, same page imports again');
  console.log('PASS segmented preview, nested arrays, escaped keys, UTF-16/UTF-8 splits, short reads, 20 MiB limit, cancellation and cleanup');
})().catch(e=>{console.error(e);process.exitCode=1;});
