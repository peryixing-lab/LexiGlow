// Compare the two native input formats on identical data in fresh processes.
// This isolates index construction and validation from file parsing and SQLite.
const assert = require('node:assert/strict');
const {execFileSync} = require('node:child_process');
const n = 100000;
const kind = process.argv[2];

if (!kind) {
  const samples = {text:[], numeric:[]};
  for (let run=0; run<3; ++run) {
    for (const mode of (run%2 ? ['numeric','text'] : ['text','numeric'])) {
      const output=execFileSync(process.execPath,['--expose-gc',__filename,mode],{encoding:'utf8'});
      const sample=JSON.parse(output);
      assert.equal(sample.count,n);
      samples[mode].push(sample);
    }
  }
  const median = (runs,key) => Number((runs.map(s=>s[key]).sort((a,b)=>a-b)[1]/1024).toFixed(2));
  const medianMiB = {};
  for (const [mode,runs] of Object.entries(samples)) {
    medianMiB[mode]={peak:median(runs,'peakKiB'),growth:median(runs,'growthKiB')};
  }
  console.log(JSON.stringify({medianMiB,samples},null,2));
} else {
  require('./host-core.cjs');
  const core = require('liblexiglow.so');
  core.transform('date',['2026-01-01']);
  const words = Array.from({length:n},(_,i)=>({id:i+1,word:'headword'+i}));
  global.gc();
  const start=process.resourceUsage().maxRSS;
  if (kind==='text') {
    const pairs=[];
    for (const row of words) pairs.push('I'+row.id,row.word);
    for (const row of words) pairs.push('B'+row.id,row.word);
    const positions=core.transform('backupWords',pairs);
    assert.equal(positions.length,n);
    for(let i=0;i<n;i++) assert.equal(Number(positions[i]),n+i);
    pairs.length=0;
    positions.length=0;
    const links=['words',String(n)];
    for(let i=0;i<n;i++) links.push(String(words[i].id));
    for(let i=n-1;i>=0;i--) links.push(String(words[i].id));
    assert.deepEqual(core.transform('backupLinks',links),[]);
  } else {
    assert.equal(kind,'numeric');
    const ids=new Float64Array(4*n),labels=[];
    for(let j=0;j<2;j++) for(let i=0;i<n;i++) {
      const at=2*(j*n+i);
      ids[at]=j?4:0;
      ids[at+1]=words[i].id;
      labels.push(words[i].word);
    }
    assert.equal(core.backupIndex('words',ids,labels),n);
    for(let i=0;i<n;i++) assert.equal(ids[i],n+i);
    labels.length=0;
    const links=new Float64Array(1+2*n);
    links[0]=n;
    for(let i=0;i<n;i++) {
      links[1+i]=words[i].id;
      links[1+n+i]=words[n-i-1].id;
    }
    assert.equal(core.backupIndex('links',links,[]),0);
  }
  const peakKiB=process.resourceUsage().maxRSS;
  console.log(JSON.stringify({count:n,peakKiB,growthKiB:peakKiB-start}));
}
