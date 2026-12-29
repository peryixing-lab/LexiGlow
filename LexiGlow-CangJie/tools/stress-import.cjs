// Use a streaming SQLite cursor for both repositories. Only application
// code decides whether to materialize the entire word table.
const assert = require('node:assert/strict');
const {DatabaseSync} = require('node:sqlite');
const {createHash} = require('node:crypto');
const {execFileSync} = require('node:child_process');

async function worker(which, pair) {
  const Service = pair('service/LearningService')[which].LearningService;
  const Repo = pair('repository/LearningRepository')[which].LearningRepository;
  const db = new DatabaseSync(':memory:');
  db.exec("CREATE TABLE word(id INTEGER PRIMARY KEY,word TEXT,phonetic TEXT,meaning TEXT,example TEXT,translation TEXT);" +
    "WITH RECURSIVE seq(i) AS (VALUES(1) UNION ALL SELECT i+1 FROM seq WHERE i<100000) " +
    "INSERT INTO word SELECT i,'term'||i,'sound '||i,'中文释义 '||i,'Sample sentence number '||i,'第 '||i||' 条。' FROM seq");
  let closed=0, seen=0;
  const store={async querySql(sql,args=[]) {
    const stmt=db.prepare(sql);
    stmt.setReturnArrays(true);
    const columnNames=stmt.columns().map(v=>v.name);
    const iterator=stmt.iterate(...args);
    let row;
    return {columnNames, getColumnIndex:key=>columnNames.indexOf(key),
      goToNextRow(){row=iterator.next().value;if(!row)return false;seen++;return true;},
      getLong:i=>row[i],getString:i=>row[i],close(){closed++;iterator.return();}};
  }};
  const repository=new Repo({getStore:()=>store});
  const input=Array.from({length:5000},(_,i)=>({word:' TERM'+((i+1)*20)+' ',meaning:i%7?'':'自带'}));
  require('liblexiglow.so').transform('date',['2025-01-01']);
  global.gc();
  const start=process.resourceUsage().maxRSS;
  const rows=await Service.prototype.resolveImportWords.call({repository},input);
  const peak=process.resourceUsage().maxRSS;
  assert.equal(seen,100000);
  assert.equal(closed,1);
  assert.equal(rows.length,5000);
  assert.equal(rows[0].meaning,'自带');
  assert.equal(rows[4999].meaning,'中文释义 100000');
  db.close();
  return {peakKiB:peak,growthKiB:peak-start,digest:createHash('sha256').update(JSON.stringify(rows)).digest('hex')};
}

module.exports=async function run(pair) {
  if(process.env.LEXI_IMPORT_WORKER) {
    console.log(JSON.stringify(await worker(Number(process.env.LEXI_IMPORT_WORKER),pair)));
    return;
  }
  const results=[[],[]];
  for(let i=0;i<3;i++) for(const side of [0,1]) {
    const raw=execFileSync(process.execPath,['--expose-gc',process.argv[1],process.argv[2],'stressImport'],
      {encoding:'utf8',env:{...process.env,LEXI_IMPORT_WORKER:String(side)}});
    const sample=JSON.parse(raw.trim().split('\n').at(-1));
    results[side].push(sample);
    assert.equal(sample.digest,results[0][0].digest);
  }
  const median=(rows,k)=>Number((rows.map(r=>r[k]).sort((a,b)=>a-b)[1]/1024).toFixed(2));
  const report=results.map(rows=>({peakMiB:median(rows,'peakKiB'),growthMiB:median(rows,'growthKiB'),rows}));
  console.log('PASS 100,000 dictionary rows, 5,000 inputs, same results over three independent pairs');
  console.log(JSON.stringify({original:report[0],current:report[1]}));
};
