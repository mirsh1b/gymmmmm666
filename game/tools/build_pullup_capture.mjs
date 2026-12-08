// The data used in this project was obtained from mocap.cs.cmu.edu.
// The database was created with funding from NSF EIA-0196217.
// Usage: node tools/build_pullup_capture.mjs /path/to/01_12.bvh
import fs from 'node:fs';
function buildPull(raw){
 const [hier,motion]=raw.split("MOTION");const tok=hier.match(/[{}]|[^\s{}]+/g);let k=0;const joints=[];
 function expect(x){if(tok[k++]!==x)throw Error("Expected "+x)}
 function node(name,parent){let id=joints.length,o={name,parent,channels:[]};joints.push(o);expect("{");expect("OFFSET");o.offset=tok.slice(k,k+3).map(Number);k+=3;while(tok[k]!=="}"){const a=tok[k++];if(a==="CHANNELS"){let n=Number(tok[k++]);o.channels=tok.slice(k,k+n);k+=n}else if(a==="JOINT")node(tok[k++],id);else if(a==="End"){expect("Site");node(name+"_end",id)}else throw Error(a)}k++}
 expect("HIERARCHY");expect("ROOT");node(tok[k++],-1);
 const m=motion.match(/Frames:\s*(\d+)\s*Frame Time:\s*([\d.e+-]+)/);const n=Number(m[1]),dt=Number(m[2]),rows=motion.slice(m.index+m[0].length).trim().split(/\s+/).map(Number);const nc=joints.reduce((s,j)=>s+j.channels.length,0);if(rows.length!==n*nc||rows.some(x=>!Number.isFinite(x)))throw Error("Invalid BVH frame payload");
 const add=(a,b)=>a.map((x,i)=>x+b[i]),sub=(a,b)=>a.map((x,i)=>x-b[i]),dot=(a,b)=>a.reduce((s,x,i)=>s+x*b[i],0),mul=(a,s)=>a.map(x=>x*s),norm=a=>Math.hypot(...a),unit=a=>{let l=norm(a);if(l<1e-8)throw Error("zero bone");return mul(a,1/l)},cross=(a,b)=>[a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]],I=[[1,0,0],[0,1,0],[0,0,1]],mm=(a,b)=>a.map(r=>b[0].map((_,i)=>dot(r,b.map(z=>z[i])))),mv=(a,b)=>a.map(r=>dot(r,b));
 function rot(axis,v){let a=v*Math.PI/180,c=Math.cos(a),s=Math.sin(a);return axis==="X"?[[1,0,0],[0,c,-s],[0,s,c]]:axis==="Y"?[[c,0,s],[0,1,0],[-s,0,c]]:[[c,-s,0],[s,c,0],[0,0,1]]}
 function frame(i){let p=[],r=[],cursor=i*nc;for(const j of joints){let t=j.offset.slice(),rr=I;for(const c of j.channels){let v=rows[cursor++];if(c.endsWith("position"))t["XYZ".indexOf(c[0])]+=v;else if(c.endsWith("rotation"))rr=mm(rr,rot(c[0],v));else throw Error(c)}p.push(j.parent<0?t:add(p[j.parent],mv(r[j.parent],t)));r.push(j.parent<0?rr:mm(r[j.parent],rr))}return Object.fromEntries(joints.map((j,i)=>[j.name,p[i]]))}
 const lo=500,peak=650,hi=760;
 const f=frame(lo),scale=.83/(norm(sub(f.LeftLeg,f.LeftUpLeg))+norm(sub(f.LeftFoot,f.LeftLeg)));
 const barRight=sub(f.RightHand,f.LeftHand),right=unit([barRight[0],0,barRight[2]]),back=cross(right,[0,1,0]);
 const local=v=>[dot(v,right),v[1],dot(v,back)];
 const channels=g=>{const out=[unit(local(sub(g.Hips,g.Neck))),unit(local(sub(g.Head,g.Neck)))];for(const side of ["Left","Right"]){out.push(unit(local(sub(g[side+"Leg"],g[side+"UpLeg"]))),unit(local(sub(g[side+"Foot"],g[side+"Leg"]))),unit(local(sub(g[side+"ForeArm"],g[side+"Arm"]))));}return out.flat()};
 function phaseClip(start,end){const count=Math.ceil(Math.abs(end-start)*dt*60)+1,samples=[];for(let i=0;i<count;i++){const at=Math.round(start+(end-start)*i/(count-1));const v=[-2,-1,0,1,2].map(d=>channels(frame(Math.max(lo,Math.min(hi,at+d)))));const row=v[0].map((_,j)=>Math.round(v.reduce((a,x,k)=>a+x[j]*[1,4,6,4,1][k],0)/16*10000)/10000);if(row.length!==24||row.some(x=>!Number.isFinite(x)))throw Error("Invalid pull sample");samples.push(row)}return samples}
 const height=i=>{const g=frame(i);return (g.Hips[1]-(g.LeftHand[1]+g.RightHand[1])*.5)*scale};
 return {source_frames:n,source_dt:dt,trim:[lo,peak,hi],rise_m:height(peak)-height(lo),up:phaseClip(lo,peak),down:phaseClip(hi,peak)}
}
if(!process.argv[2])throw Error('Provide trial 01_12.bvh');
const data=buildPull(fs.readFileSync(process.argv[2],'utf8'));
fs.writeFileSync(new URL('../pullup_capture_bank.gd',import.meta.url),'# CMU trial 01_12, Bruce Hahn BVH conversion, revision 09a07f54f3bbb58797325f009282d0b2048a2871.\n# Generated from captured frames 500–650–760; 24 direction channels.\nextends RefCounted\nconst CLIP='+JSON.stringify(data)+'\n');
