// The data used in this project was obtained from mocap.cs.cmu.edu.
// The database was created with funding from NSF EIA-0196217.
// Usage: node tools/build_social_capture.mjs /path/to/cmu-mocap
import fs from 'node:fs';
import path from 'node:path';
function convert(raw,lo,hi) {
 const [hier,motion]=raw.split("MOTION");const tok=hier.match(/[{}]|[^\s{}]+/g);let k=0;const joints=[];
 function expect(x){if(tok[k++]!==x)throw Error("Expected "+x)}
 function node(name,parent){let id=joints.length,o={name,parent,channels:[]};joints.push(o);expect("{");expect("OFFSET");o.offset=tok.slice(k,k+3).map(Number);k+=3;while(tok[k]!=="}"){const a=tok[k++];if(a==="CHANNELS"){let n=Number(tok[k++]);o.channels=tok.slice(k,k+n);k+=n}else if(a==="JOINT")node(tok[k++],id);else if(a==="End"){expect("Site");node(name+"_end",id)}else throw Error(a)}k++}
 expect("HIERARCHY");expect("ROOT");node(tok[k++],-1);
 const m=motion.match(/Frames:\s*(\d+)\s*Frame Time:\s*([\d.e+-]+)/);const n=Number(m[1]),dt=Number(m[2]),rows=motion.slice(m.index+m[0].length).trim().split(/\s+/).map(Number);const nc=joints.reduce((s,j)=>s+j.channels.length,0);if(rows.length!==n*nc||rows.some(x=>!Number.isFinite(x))||lo<1||hi>=n||hi<=lo)throw Error("Invalid BVH frame payload or trim");
 const add=(a,b)=>a.map((x,i)=>x+b[i]),sub=(a,b)=>a.map((x,i)=>x-b[i]),dot=(a,b)=>a.reduce((s,x,i)=>s+x*b[i],0),mul=(a,s)=>a.map(x=>x*s),norm=a=>Math.hypot(...a),unit=a=>{let l=norm(a);if(l<1e-8)throw Error("zero bone");return mul(a,1/l)},cross=(a,b)=>[a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]],I=[[1,0,0],[0,1,0],[0,0,1]],mm=(a,b)=>a.map(r=>b[0].map((_,i)=>dot(r,b.map(z=>z[i])))),mv=(a,b)=>a.map(r=>dot(r,b));
 function rot(axis,v){let a=v*Math.PI/180,c=Math.cos(a),s=Math.sin(a);return axis==="X"?[[1,0,0],[0,c,-s],[0,s,c]]:axis==="Y"?[[c,0,s],[0,1,0],[-s,0,c]]:[[c,-s,0],[s,c,0],[0,0,1]]}
 function frame(i){let p=[],r=[],cursor=i*nc;for(const j of joints){let t=j.offset.slice(),rr=I;for(const c of j.channels){let v=rows[cursor++];if(c.endsWith("position"))t["XYZ".indexOf(c[0])]+=v;else if(c.endsWith("rotation"))rr=mm(rr,rot(c[0],v));else throw Error(c)}p.push(j.parent<0?t:add(p[j.parent],mv(r[j.parent],t)));r.push(j.parent<0?rr:mm(r[j.parent],rr))}return Object.fromEntries(joints.map((j,i)=>[j.name,p[i]]))}
 const f=frame(lo),scale=.83/(norm(sub(f.LeftLeg,f.LeftUpLeg))+norm(sub(f.LeftFoot,f.LeftLeg))),right=unit([f.RightUpLeg[0]-f.LeftUpLeg[0],0,f.RightUpLeg[2]-f.LeftUpLeg[2]]),back=cross(right,[0,1,0]);
 const local=v=>[dot(v,right),v[1],dot(v,back)];
 const channels=g=>{const out=[mul(local(sub(g.Hips,f.Hips)),scale),unit(local(sub(g.Neck,g.Hips))),unit(local(sub(g.Head,g.Neck))),unit(local(sub(g.RightArm,g.LeftArm))),unit(local(sub(g.RightUpLeg,g.LeftUpLeg)))];for(const side of ["Left","Right"]){out.push(unit(local(sub(g[side+"ForeArm"],g[side+"Arm"]))),unit(local(sub(g[side+"Hand"],g[side+"ForeArm"]))),unit(local(sub(g[side+"Leg"],g[side+"UpLeg"]))),unit(local(sub(g[side+"Foot"],g[side+"Leg"]))));}return out.flat()};
 // 60 Hz derived from the recorded 120 Hz frames, with a five-sample binomial
 // low-pass to suppress hand-marker noise. Do not use the synthetic finger data.
 const count=Math.ceil((hi-lo)*dt*60)+1,samples=[];
 for(let i=0;i<count;i++){const at=Math.round(lo+(hi-lo)*i/(count-1));const values=[-2,-1,0,1,2].map(d=>channels(frame(Math.max(lo,Math.min(hi,at+d)))));const row=values[0].map((_,j)=>Math.round(values.reduce((a,v,k)=>a+v[j]*[1,4,6,4,1][k],0)/16*10000)/10000);if(row.length!==39||row.some(x=>!Number.isFinite(x)))throw Error("Bad retarget sample");samples.push(row)}
 return {source_frames:n,source_dt:dt,trim:[lo,hi],duration:(hi-lo)*dt,samples};
}
const root=process.argv[2];if(!root)throw Error('Pass CMU BVH mirror directory');
const specs=[["water","data/079/79_38.bvh",85,525],["stretch","data/141/141_13.bvh",35,275],["sit","data/143/143_18.bvh",65,370],["talk_a","data/018/18_08.bvh",1200,1680],["talk_b","data/019/19_08.bvh",1080,1560],["argument","data/018/18_10.bvh",240,720],["phone","data/079/79_37.bvh",90,310],["warmup","data/077/77_21.bvh",70,650]];
const revision="09a07f54f3bbb58797325f009282d0b2048a2871";
const captures={};for(const [kind,file,lo,hi] of specs)captures[kind]={source:file,...convert(fs.readFileSync(path.join(root,file),'utf8'),lo,hi)};
const output='# Derived from CMU Graphics Lab Motion Capture Database, NSF EIA-0196217.\n# Bruce Hahn BVH conversion; source revision '+revision+'.\n# Generated using tools/build_social_capture.mjs. 39 channels per frame.\nextends RefCounted\nconst CLIPS = {\n'+Object.entries(captures).map(([k,v])=>'\t"'+k+'": '+JSON.stringify(v)).join(',\n')+'\n}\n';
fs.writeFileSync(new URL('../social_capture_bank.gd',import.meta.url),output);
