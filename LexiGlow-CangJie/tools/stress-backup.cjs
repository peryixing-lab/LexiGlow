const fs=require('node:fs');
// Called by compare-platform. Both workers load the same modules and native runtime.
const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');
const { DatabaseSync } = require('node:sqlite');
const { createHash } = require('node:crypto');

function streamStore(db) {
  return {async querySql(sql, args = []) {
    const query = db.prepare(sql);
    const names = query.columns().map(column => column.name);
    query.setReturnArrays(true);
    const rows = query.iterate(...args);
    let row;
    function advance() { row = rows.next().value; return !!row; }
    return {columnNames:names, getColumnIndex: name => names.indexOf(name), goToFirstRow:advance,
      goToNextRow:advance, getLong:i => Number(row[i] ?? 0), getDouble:i => Number(row[i] ?? 0),
      getString:i => String(row[i] ?? ''), close() { rows.return(); }};
  }};
}

function parseHistory(index,pair) {
  const {DataExport, Word, ReviewRecord} = pair('model/AppModels')[0];
  const service = pair('service/BackupService')[index].BackupService;
  require('liblexiglow.so').transform('date',['2025-01-01']);
  const backup = new DataExport();
  const word = Object.assign(new Word(),{id:1,word:'glow',meaning:'光',sourceBookId:'cet4'});
  backup.words = [word];
  backup.books = [{id:'cet4',name:'Book',category:'general',description:'',words:[word]}];
  backup.records = Array.from({length:50000},(_,i) => Object.assign(new ReviewRecord(),{
    id:50000-i,wordId:1,result:i%3,previousLevel:2,nextLevel:3,reviewAt:1700000000000+i,responseMs:420}));
  const text = JSON.stringify(backup);
  backup.records.length=0;
  global.gc();
  const start = process.resourceUsage().maxRSS;
  const parsed = service.parse(text);
  const peak = process.resourceUsage().maxRSS;
  assert.equal(parsed.records.length,50000);
  const hash = createHash('sha256');
  for (let i=0;i<parsed.records.length;i++) {
    assert.equal(parsed.records[i].id,i+1);
    hash.update(JSON.stringify(parsed.records[i]));
  }
  return {bytes: Buffer.byteLength(text),digest:hash.digest('hex'),peakKiB:peak,growthKiB:peak-start};
}

// Produce the pretty-printed picker fixture in bounded blocks before measuring.
// Both versions read the same UTF-8 bytes from a real descriptor, with no JS
// reference to the file contents retained across the baseline GC.
function nestedBook(fd,data,Word) {
  data.compact=true;
  data.settings.currentBookId='custom_1';
  data.books=[{id:'custom_1',name:'My Book',category:'custom',description:'💡',words:[]}];
  const [head,rest]=JSON.stringify(data,null,2).split('"wordIdentities": []');
  const [mid,tail]=rest.split('      "words": []');
  assert.ok(tail);
  for (const identity of [true,false]) {
    const pad=identity?'    ':'        ';
    fs.writeSync(fd,identity?head+'"wordIdentities": [':'\n  ]'+mid+'      "words": [');
    for (let base=0;base<50000;base+=250) {
      const block=[];
      for(let i=base;i<base+250;i++) {
        const item={id:i+1,word:'glow'+i};
        const row=identity?item:Object.assign(new Word(),item,{meaning:'萤光，光亮 💡',example:'Glow, "bright" [a,b].',
          translation:'发光。',sourceBookId:'custom_1'});
        block.push((i?',':'')+'\n'+pad+JSON.stringify(row,null,2).replaceAll('\n','\n'+pad));
      }
      fs.writeSync(fd,block.join(''));
    }
  }
  fs.writeSync(fd,'\n      ]'+tail);
}

async function previewWorker(index,pair,kits,nested=false) {
  const name='target/preview-'+process.pid+'.json';
  const fd=fs.openSync(name,'wx+');
  fs.unlinkSync(name);
  let offset=0,closed=0,largest=0;
  kits['@kit.ArkTS']={util:{TextDecoder:{create(enc,opts) {
    const decoder=new TextDecoder(enc,opts);
    return {decodeToString:(buf,o)=>decoder.decode(buf,o)};
  }}}};
  kits['@kit.CoreFileKit']={
    picker:{DocumentSelectOptions:class {},DocumentViewPicker:class { async select(){return [name];} }},
    fileIo:{OpenMode:{},open:async()=>({fd}),stat:async f=>fs.fstatSync(f),close:async()=>{closed++;},
      async read(f,b,opts) {
        largest=Math.max(largest,b.byteLength);
        const n=fs.readSync(f,new Uint8Array(b),0,opts?.length??b.byteLength,offset);
        offset+=n;
        return n;
      }}
  };
  const transfer=pair('service/TransferService')[index].TransferService;
  const {DataExport,Word,ReviewRecord}=pair('model/AppModels')[0];
  require('liblexiglow.so').transform('date',['2025-01-01']);
  try {
    const data=new DataExport();
    if (nested) {
      nestedBook(fd,data,Word);
    } else {
      const word=Object.assign(new Word(),{id:1,word:'glow',meaning:'萤光💡',sourceBookId:'cet4'});
      data.words=[word];
      data.books=[{id:'cet4',name:'Book',category:'general',description:'',words:[word]}];
      const [head,tail]=JSON.stringify(data,null,2).split('"records": []');
      fs.writeSync(fd,head+'"records": [');
      for (let base=0;base<50000;base+=250) {
        const block=[];
        for (let i=base;i<base+250;i++) {
          const row=Object.assign(new ReviewRecord(),{id:1+i*7919%50000,wordId:1,result:i%3,
            previousLevel:2,nextLevel:3,reviewAt:1700000000000+i,responseMs:420});
          block.push((i?',':'')+'\n    '+JSON.stringify(row,null,2).replaceAll('\n','\n    '));
        }
        fs.writeSync(fd,block.join(''));
      }
      fs.writeSync(fd,'\n  ]'+tail);
    }
    const bytes=fs.fstatSync(fd).size;
    assert.ok(bytes<20*1024*1024);
    global.gc();
    const start=process.resourceUsage().maxRSS;
    const parsed=await transfer.importBackup({});
    const peak=process.resourceUsage().maxRSS;
    assert.equal(offset,bytes);
    assert.equal(closed,1);
    if (index) assert.ok(largest<=65536);
    const rows=nested ? parsed.books[0].words : parsed.records;
    const count=rows.length;
    assert.equal(count,50000);
    for (let i=0;i<count;i++) assert.equal(rows[i].id,i+1);
    let revalidatedKiB;
    if (nested) {
      const service=pair('service/BackupService')[index].BackupService;
      const copy=index?service.revalidate(parsed):service.parse(JSON.stringify(parsed));
      revalidatedKiB=process.resourceUsage().maxRSS;
      assert.equal(copy.books[0].words.length,count);
      assert.notEqual(copy.books[0].words[0],rows[0]);
      assert.equal(JSON.stringify(copy),JSON.stringify(parsed));
    }
    const digest=createHash('sha256').update(JSON.stringify(parsed)).digest('hex');
    return {count,bytes,largest,digest,peakKiB:peak,growthKiB:peak-start,revalidatedKiB};
  } finally {fs.closeSync(fd);}
}

function writableStore(db,pair) {
  const store = streamStore(db);
  const stats = {largest:0,scans:0,refreshes:0};
  const query = store.querySql;
  store.querySql = async (sql,args)=>{
    if (/SELECT id,word FROM word WHERE id>/.test(sql)) stats.refreshes++;
    else if (/SELECT id,word FROM word$/.test(sql)) stats.scans++;
    return query(sql,args);
  };
  store.execute = async (sql,args=[])=>{ db.prepare(sql).run(...args); };
  store.batchInsert = async (table,rows)=>{
    if (!rows.length) return 0;
    stats.largest = Math.max(stats.largest,rows.length);
    const keys = Object.keys(rows[0]);
    const statement = db.prepare('INSERT INTO '+table+'('+keys.join(',')+') VALUES('+keys.map(()=>'?').join(',')+')');
    for (const row of rows) statement.run(...Object.values(row));
    return rows.length;
  };
  const managers = pair('repository/DatabaseManager').map(m=>({
    getStore:()=>store, transaction:async action=>{
      db.exec('BEGIN');
      try { const result=await action(new m.DatabaseTransaction(store)); db.exec('COMMIT');return result; }
      catch(e){db.exec('ROLLBACK');throw e;}
    }
  }));
  const repos = pair('repository/LearningRepository').map((m,i)=>new m.LearningRepository(managers[i]));
  return {repos,stats};
}

async function restoreWorker(index,pair) {
  const db = new DatabaseSync(':memory:');
  const schema = require('liblexiglow.so').transform('upgradeStore',['0']);
  for (let i=0;i<schema.length;i+=2) db.exec(schema[i]);
  db.exec("PRAGMA foreign_keys=ON; INSERT INTO word_book VALUES('cet4','四级','builtin','');"+
    "INSERT INTO word(id,word,phonetic,meaning,example,translation) VALUES(7001,'glow','','光','','');"+
    "INSERT INTO word_book_item(book_id,word_id,order_index) VALUES('cet4',7001,0);");
  const {repos,stats} = writableStore(db,pair);
  const models = pair('model/AppModels');
  const types = pair('service/LearningService');
  const {DataExport,Word,ReviewRecord,UserSettings} = models[0];
  const service = Object.assign(Object.create(types[index].LearningService.prototype),{
    repository:repos[index],getSettings:()=>new UserSettings(),settingsStore:{acceptCommitted(){}}
  });
  // Enrichment runs after commit and does not affect the restored history.
  repos[index].importEnrichmentSeeds=async()=>{};
  const data=new DataExport();
  data.words=[Object.assign(new Word(),{id:1,word:'glow',meaning:'光',sourceBookId:'cet4'})];
  data.books=[{id:'cet4',name:'Book',category:'general',description:'',words:data.words}];
  data.records=Array.from({length:50000},(_,i)=>Object.assign(new ReviewRecord(),{
    id:1+(i*7919)%50000,wordId:1,result:i%3,previousLevel:2,nextLevel:3,reviewAt:1700000000000+i,responseMs:420}));
  try {
    global.gc();
    const start=process.resourceUsage().maxRSS;
    const skipped=await service.restoreDataNow(data);
    const peak=process.resourceUsage().maxRSS;
    assert.equal(skipped,0);
    assert.equal(data.records[1].id,7920);
    assert.equal(data.records[1].wordId,1);
    const largest=stats.largest;
    assert(largest<=500);
    const hash=createHash('sha256');
    let count=0;
    for (const row of db.prepare('SELECT * FROM review_record ORDER BY id').iterate()) {
      assert.equal(row.id,++count);
      assert.equal(row.word_id,7001);
      hash.update(JSON.stringify(row));
    }
    assert.equal(count,50000);
    assert.deepEqual(db.prepare('PRAGMA foreign_key_check').all(),[]);
    return {count,largest,digest:hash.digest('hex'),peakKiB:peak,growthKiB:peak-start};
  } finally { db.close(); }
}

async function worker(index, pair, kits) {
  const db = new DatabaseSync(':memory:');
  const schema = require('liblexiglow.so').transform('upgradeStore',['0']);
  for (let i = 0; i < schema.length; i += 2) db.exec(schema[i]);
  const store = streamStore(db);
  const managers = pair('repository/DatabaseManager').map(m => ({
    getStore:() => store, transaction:async action => action(new m.DatabaseTransaction(store))
  }));
  const repos = pair('repository/LearningRepository').map((m,i) => new m.LearningRepository(managers[i]));
  const models = pair('model/AppModels');
  const services = pair('service/LearningService').map((m,i) => Object.assign(Object.create(m.LearningService.prototype), {
    database:managers[i],repository:repos[i],getSettings:() => new models[i].UserSettings(),
    getSession:() => new models[i].StudySession()
  }));
  let bytes = 0, writes = 0, maxWrite = 0, closed = 0, picks = 0;
  const hash = createHash('sha256');
  kits['@kit.ArkTS'] = {util:{TextEncoder: class {
    encodeInto(s) { return new TextEncoder().encode(s); }
  }}};
  kits['@kit.CoreFileKit'] = {
    picker: {DocumentSaveOptions: class {}, DocumentViewPicker: class {
      async save() { picks++; return ['test.json']; }
    }},
    fileIo: {OpenMode:{}, open: async () => ({fd:1}), close: async () => { closed++; },
      async write(fd, buf) {
        maxWrite = Math.max(maxWrite, buf.byteLength);
        const n = index && writes++ % 5 === 0 ? Math.ceil(buf.byteLength / 2) : buf.byteLength;
        hash.update(new Uint8Array(buf,0,n));
        bytes += n;
        return n;
      }}
  };
  const transfer = pair('service/TransferService')[index].TransferService;
  try {
    db.exec("BEGIN; INSERT INTO word_book VALUES('cet4','四级','builtin','');");
    const word = db.prepare("INSERT INTO word(id,word,phonetic,meaning,example,translation) VALUES(?,?,'',?,'','')");
    const member = db.prepare("INSERT INTO word_book_item(book_id,word_id,order_index) VALUES('cet4',?,?)");
    const review = db.prepare("INSERT INTO review_record(word_id,result,review_at,response_ms,previous_level,next_level,previous_strength,next_strength,item_type) VALUES(?,2,?,1200,0,1,0,50,'review')");
    for (let i = 1; i <= 16000; i++) {
      word.run(i, 'word'+i, '词萤💡'.repeat(48));
      if (i <= 2500) member.run(i,i);
    }
    for (let i = 0; i < 50000; i++) review.run(i%2000+1, 1700000000000+i);
    // References present only in the streamed tables must retain their word identities.
    db.exec("INSERT INTO sentence_memory(id,word_id,article_id,article_title,paragraph_key,sentence,note,created_at) VALUES('m',2501,0,'📝','p1','Moon.','',1);");
    const attempt = db.prepare("INSERT INTO practice_attempt VALUES(?,2502,'meaning',1,0,2200,?)");
    const recall = db.prepare("INSERT INTO sentence_recall_attempt VALUES(?,'m',1,0,1234,?)");
    for (let i = 0; i < 1024; i++) { attempt.run('p'+i,i); recall.run('r'+i,i); }
    db.exec('COMMIT');
    global.gc();
    const start = process.resourceUsage().maxRSS;
    const service = services[index];
    const data = index ? await service.exportPartsNow(20*1024*1024) : await service.exportDataNow();
    await transfer.exportFile({},data);
    assert.equal(picks,1);
    assert.equal(closed,1);
    const peak = process.resourceUsage().maxRSS;
    if (index) {
      assert.ok(maxWrite <= 65536);
      await assert.rejects(service.exportPartsNow(1024),/超过 20 MB/);
      await assert.rejects(transfer.exportFile({},['💡'.repeat(5*1024*1024),'x']),/超过 20 MB/);
      assert.equal(picks,1,'oversize files must fail before opening the picker');
    }
    return {bytes,digest:hash.digest('hex'),maxWrite,peakKiB:peak,growthKiB:peak-start};
  } finally { db.close(); }
}

module.exports = async (pair,kits,restore=false) => {
  const parsing = process.env.LEXI_STRESS_PHASE === 'parse';
  if (process.env.LEXI_STRESS_WORKER) {
    const index = Number(process.env.LEXI_STRESS_WORKER);
    const phase=process.env.LEXI_STRESS_PHASE;
    const row = phase==='preview' || phase==='nested' ? await previewWorker(index,pair,kits,phase==='nested') :
      restore ? await restoreWorker(index,pair) : parsing ? parseHistory(index,pair) : await worker(index,pair,kits);
    console.log(JSON.stringify(row));
    return;
  }
  for (const phase of restore ? ['restore'] : ['export','parse','preview','nested']) {
    const results = ['0','1'].map(which => {
      const child = spawnSync(process.execPath,['--expose-gc',process.argv[1],process.argv[2],restore?'stressRestore':'stressBackup'],
        {encoding:'utf8',env:{...process.env,LEXI_STRESS_WORKER:which,LEXI_STRESS_PHASE:phase}});
      assert.equal(child.status,0,child.stderr);
      return JSON.parse(child.stdout.trim().split('\n').at(-1));
    });
    assert.equal(results[0].bytes,results[1].bytes);
    assert.equal(results[0].count,results[1].count);
    assert.equal(results[0].digest,results[1].digest);
    console.log(phase==='nested' ? 'PASS identical compact preview for 50,000 nested book words' : restore ? 'PASS 50,000 shuffled reviews, identical SQLite rows, remapped IDs, preserved caller and foreign keys' : phase==='preview' ? 'PASS identical picker preview for 50,000 shuffled reviews' : phase==='parse' ? 'PASS identical restored order and field values for 50,000 reviews' :
      'PASS identical export for 50,000 reviews, 2,048 attempts, 16,000 words including short writes');
    console.log(JSON.stringify({phase,original:results[0],current:results[1]}));
  }
};

module.exports.writableStore=writableStore;
