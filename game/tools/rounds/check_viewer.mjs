/** Offline contract of the generated page (DOM/control and drawing calls, not a raster screenshot). */
import fs from 'node:fs';import vm from 'node:vm';import assert from 'node:assert/strict';
const src=fs.readFileSync(process.argv[2],'utf8'),js=src.match(/<script>\s*([\s\S]*?)<\/script>/)?.[1];
const payload=src.match(/<script id="data" type="application\/json">(.*?)<\/script>/s)?.[1];
assert.ok(js&&payload&&!/<(?:img|script|link)\b[^>]+(?:src|href)\s*=/i.test(src));
const d=JSON.parse(payload),events={};let runs=0,timer;
const ctx=new Proxy({}, {get:(target,k)=>target[k]??((...args)=>{runs++;if(k==='arc'||k==='moveTo'||k==='lineTo')for(const v of args)assert.ok(Number.isFinite(v))}),set:(target,k,v)=>{target[k]=v;return true}});
class Fake{constructor(){this.value='';this.textContent='';this.children=[]}getContext(){return ctx}append(...kids){this.children.push(...kids)}replaceChildren(...kids){this.children=[...kids]}}
const ids=new Map('data who time run stamp hot a b s0 s1 metrics'.split(' ').map(k=>[k,new Fake()]));
ids.get('time').value='74';ids.get('data').textContent=payload;
const sandbox={document:{getElementById:k=>ids.get(k),createElement:()=>new Fake(),createTextNode:t=>t},setInterval:fn=>{timer=fn;return 1},clearInterval:()=>{timer=null}};
vm.runInNewContext(js,sandbox,{timeout:5000});
assert.equal(ids.get('who').children.length,20);assert.equal(ids.get('metrics').children.length,4);assert.match(ids.get('stamp').textContent,/^74 /);
const entries=[];
for(let p=0;p<20;p++){
 ids.get('who').value=p;ids.get('who').onchange();
 for(const t of [0,74,224]){ids.get('time').value=t;ids.get('time').oninput();assert.equal(ids.get('stamp').textContent,t+' / 224 с');assert.ok(ids.get('s1').children[0].includes(d[1].names[p]));entries.push(p+':'+t)}
 ids.get('hot').onclick();
}
ids.get('who').value=17;ids.get('hot').onclick();assert.match(ids.get('s1').children[0],/Осматривает: доска турниров/);
ids.get('run').onclick();assert.ok(typeof timer==='function');const t=+ids.get('time').value;timer();assert.equal(+ids.get('time').value,t+1);ids.get('run').onclick();assert.equal(timer,null);
console.log('VIEWER_LOGIC',entries.length,'selections across 20 residents; 225 frames × 2; 4 metrics; guard named visit + play + pause; drawing calls',runs,'(no raster claim)');
