const assert = require('node:assert/strict');
const native = require('liblexiglow.so');
const verify = fields => native.transform('backupLinks', fields);

for (const bad of [
  ['words','-1'], ['words','3','1'], ['session','1','a'], ['sentences','0','s1'],
  ['drafts','2','id'], ['recalls','1','s1','unpaired'], ['other','0']
]) assert.throws(() => verify(bad));

assert.deepEqual(verify(['session','2','one','two','one','1','1','two','']),[]);
assert.throws(() => verify(['session','2','one','one','one','0','0']), /重复词书/);
assert.throws(() => verify(['session','1','one','one','0','0','three']), /引用的词书/);
assert.throws(() => verify(['session','1','one','one','1','1']), /学习位置/);

// Fields containing colons, delimiters and multilingual text are distinct.
const sources = ['sentences','1','77',
  's1','1','77','p:a','b: glow','glow','3',
  's2','1','77','p','a:b: glow','glow','5',
  's3','1','0','p@deleted:77','🚀 glow','glow','3'];
assert.deepEqual(verify(sources),[]);
assert.throws(() => verify(sources.concat('s4',sources.slice(-6))), /原句来源有重复项/);
assert.throws(() => verify(sources.concat('s4','1','7','p','a','a','0')), /来源文章不存在/);
assert.throws(() => verify(['drafts','0','d','glow','0','p','🚀 glow','glow','2']), /词形与原句位置/);
const links = ['recalls','5000'];
for (let i=0;i<5000;i++) links.push('s'+i);
for (let i=0;i<100000;i++) links.push('a'+i,'s'+(i%5000));
assert.deepEqual(verify(links),[]);
links[links.length-1] = 'missing';
assert.throws(() => verify(links), /对应的原句不存在/);
const words = ['words','100000'];
for (let i=1;i<=100000;i++) words.push(String(i));
for (let i=100000;i>0;i--) words.push(String(i));
assert.deepEqual(verify(words),[]);
words.push('100001');
assert.throws(() => verify(words), /缺少学习记录对应的单词/);
console.log('PASS backup links for 100,000 words, 5,000 sentences, 100,000 recall attempts and invalid references');
