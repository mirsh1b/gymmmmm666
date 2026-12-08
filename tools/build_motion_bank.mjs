// Node.js offline capture importer. Usage: node tools/build_motion_bank.mjs /path/to/data/100style
// Source: 100STYLE Dataset, Ian Mason et al., CC BY 4.0; see docs/MOTION_MATCHING.md.
import fs from 'node:fs';
import path from 'node:path';
function extractCapture(source,filename,family,includeFrames=false){
 const clamp=(v,a,b)=>Math.max(a,Math.min(b,v)), add=(a,b)=>a.map((v,i)=>v+b[i]), sub=(a,b)=>a.map((v,i)=>v-b[i]), mul=(a,s)=>a.map(v=>v*s), dot=(a,b)=>a.reduce((r,v,i)=>r+v*b[i],0), norm=a=>Math.hypot(...a), unit=a=>mul(a,1/Math.max(1e-8,norm(a))), cross=(a,b)=>[a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0]], lerp=(a,b,w)=>a+(b-a)*w, wrap=x=>Math.atan2(Math.sin(x),Math.cos(x)), round=x=>Math.round(x*100000)/100000;
 const I=[1,0,0,0,1,0,0,0,1], matrix=(a,b)=>Array.from({length:9},(_,i)=>a[Math.floor(i/3)*3]*b[i%3]+a[Math.floor(i/3)*3+1]*b[3+i%3]+a[Math.floor(i/3)*3+2]*b[6+i%3]), vec=(a,b)=>[dot(a.slice(0,3),b),dot(a.slice(3,6),b),dot(a.slice(6,9),b)], rotate=(axis,v)=>{const s=Math.sin(v*Math.PI/180),c=Math.cos(v*Math.PI/180);return axis==="X"?[1,0,0,0,c,-s,0,s,c]:axis==="Y"?[c,0,s,0,1,0,-s,0,c]:[c,-s,0,s,c,0,0,0,1]};
 const [header,motion]=source.split(/\bMOTION\b/),nodes=[],stack=[];let pending=-1,index=0;
 for(const raw of header.split(/\r?\n/)){
   const l=raw.trim(),p=l.split(/\s+/);
   if(p[0]==="ROOT"||p[0]==="JOINT"){pending=nodes.length;nodes.push({name:p[1],parent:stack.length?stack.at(-1):-1,offset:[0,0,0],channels:[],start:0})}
   else if(l==="End Site")pending=-1;
   else if(l==="{")stack.push(pending);
   else if(l==="}")stack.pop();
   else if(p[0]==="OFFSET"&&stack.at(-1)>=0)nodes[stack.at(-1)].offset=p.slice(1).map(x=>Number(x)/100);
   else if(p[0]==="CHANNELS"&&stack.at(-1)>=0){const n=nodes[stack.at(-1)];n.channels=p.slice(2);n.start=index;index+=n.channels.length}
 }
 const lines=motion.trim().split(/\r?\n/),dt=Number(lines[1].split(":")[1]),frames=lines.slice(2).filter(l=>l.trim()).map(l=>l.trim().split(/\s+/).map(Number));
 if(!Number.isFinite(dt)||frames.some(f=>f.length!==index))throw Error("Invalid BVH "+filename);
 const lookup=Object.fromEntries(nodes.map((n,i)=>[n.name,i])),roots=frames.map(f=>f.slice(0,3).map(v=>v/100)),cache=[];
 for(let i=0;i<frames.length;i++){
   const f=frames[i],pos=[],mat=[];
   for(const n of nodes){
     let local=I,offset=n.offset.slice();
     n.channels.forEach((c,j)=>{if(c.endsWith("rotation"))local=matrix(local,rotate(c[0],f[n.start+j]));else offset["XYZ".indexOf(c[0])]+=f[n.start+j]/100});
     pos.push(n.parent<0?offset:add(pos[n.parent],vec(mat[n.parent],offset)));
     mat.push(n.parent<0?local:matrix(mat[n.parent],local));
   }
   const at=name=>pos[lookup[name]],basis=(name,v)=>vec(mat[lookup[name]],v);
   const p=roots[i],prev=roots[Math.max(0,i-10)],next=roots[Math.min(roots.length-1,i+10)],d=sub(next,prev);d[1]=0;
   const hipF=basis("Hips",[0,0,1]),bodyF=unit([hipF[0],0,hipF[2]]),fwd=norm(d)>.035?unit(d):bodyF;
   const right=[-fwd[2],0,fwd[0]],back=mul(fwd,-1);
   const hipRight=basis("Hips",[-1,0,0]),chestRight=basis("Chest4",[-1,0,0]),up=unit(sub(at("Neck"),at("Hips")));
   const cRight=unit(sub(chestRight,mul(up,dot(chestRight,up)))),cBack=unit(cross(cRight,up));
   const span=Math.min(i,frames.length-1-i,18),center=mul(add(roots[i-span],roots[i+span]),.5),yaw=v=>Math.atan2(-dot(v,back),dot(v,right));
   const row=[p[1],dot(sub(p,center),right),yaw(hipRight),yaw(chestRight),Math.atan2(hipRight[1],Math.hypot(hipRight[0],hipRight[2])),Math.atan2(-dot(up,back),up[1])];
   const arms=[],feet=[];
   for(const [side,name] of [[-1,"Left"],[1,"Right"]]){
     const upper=unit(sub(at(name+"Elbow"),at(name+"Shoulder"))),lower=unit(sub(at(name+"Wrist"),at(name+"Elbow"))),angle=v=>Math.atan2(dot(v,cBack),-dot(v,up));
     arms.push(clamp(angle(upper),-.65,.65),clamp(angle(upper)-angle(lower),.025,.8),clamp(dot(upper,cRight)*side,.04,.32),clamp(dot(lower,cRight)*side,-.22,.22));
     const ankle=at(name+"Ankle"),toe=at(name+"Toe"),footF=basis(name+"Ankle",[0,0,1]);
     feet.push({forward:dot(sub(ankle,p),bodyF),width:Math.abs(dot(sub(ankle,p),[-bodyF[2],0,bodyF[0]])),pitch:clamp(Math.atan2(footF[1],Math.hypot(footF[0],footF[2])),-.48,.32),ground:Math.min(ankle[1]-.075,toe[1]-.015)});
   }
   cache.push({p,row,arms,feet,heading:Math.atan2(-fwd[0],-fwd[2]),speed:norm(d)/(Math.max(1,Math.min(roots.length-1,i+10)-Math.max(0,i-10))*dt)});
 }
 const peaks=[];
 for(let i=20;i<cache.length-20;i++){
   const z=cache[i].feet[0].forward;
   if(z<.065||cache[i].speed<.25)continue;
   if(!cache.slice(i-8,i+9).every(r=>r.feet[0].forward<=z))continue;
   if(peaks.length&&i-peaks.at(-1)<30){if(z>cache[peaks.at(-1)].feet[0].forward)peaks[peaks.length-1]=i}else peaks.push(i);
 }
 const clips=[],sample=(t,fn)=>{const i=Math.floor(t),j=Math.min(cache.length-1,i+1);return lerp(fn(cache[i]),fn(cache[j]),t-i)};
 for(let k=0;k+1<peaks.length;k++){
   const start=peaks[k],end=peaks[k+1],length=end-start,cycle=length*dt;
   if(cycle<.65||cycle>2.1)continue;
   const rows=cache.slice(start,end+1),speed=rows.reduce((s,r)=>s+r.speed,0)/rows.length;
   if(speed<.28||speed>2.65)continue;
   const mid0=start+Math.floor(length*.28),mid1=start+Math.ceil(length*.72);let middle=mid0;
   for(let i=mid0+1;i<=mid1;i++)if(cache[i].feet[1].forward>cache[middle].feet[1].forward)middle=i;
   if(cache[middle].feet[1].forward<.065||(middle-start)/length<.30||(middle-start)/length>.70)continue;
   const turn=rows.slice(1).reduce((s,r,j)=>s+wrap(r.heading-rows[j].heading),0)/cycle,accel=(cache[end-6].speed-cache[start+6].speed)/Math.max(.15,(length-12)*dt);
   if(Math.abs(turn)>2.0||Math.abs(accel)>2.5)continue;
   if(Math.max(...rows.map(r=>r.feet[0].forward))-Math.min(...rows.map(r=>r.feet[0].forward))<.17||Math.max(...rows.map(r=>r.feet[1].forward))-Math.min(...rows.map(r=>r.feet[1].forward))<.17)continue;
   const time=phase=>phase<=.5?lerp(start,middle,phase*2):lerp(middle,end,(phase-.5)*2),avg=rows.reduce((s,r)=>s+r.row[0],0)/rows.length;
   // Remove cycle-local mean heading offsets. Match residual rotation, not
   // the actor's capture-space heading, and retain turn as search metadata.
   const avgYaw=j=>Math.atan2(rows.reduce((s,r)=>s+Math.sin(r.row[j]),0),rows.reduce((s,r)=>s+Math.cos(r.row[j]),0));
   const yaw2=avgYaw(2),yaw3=avgYaw(3);
   const periodic=(phase,fn)=>sample(time(phase),fn)-(fn(cache[end])-fn(cache[start]))*phase;
   const body=[],arms=[];
   for(let i=0;i<24;i++){
     const phase=i/24;
     body.push([clamp(periodic(phase,r=>r.row[0])-avg,-.045,.045),clamp(periodic(phase,r=>r.row[1]),-.06,.06),clamp(periodic(phase,r=>wrap(r.row[2]-yaw2)),-.18,.18),clamp(periodic(phase,r=>wrap(r.row[3]-yaw3)),-.18,.18),clamp(periodic(phase,r=>r.row[4]),-.095,.095),clamp(periodic(phase,r=>r.row[5]),-.065,.19)].map(round));
     arms.push(Array.from({length:8},(_,j)=>round(clamp(periodic(phase,r=>r.arms[j]),j%4===0?-.65:j%4===1?.025:j%4===2?.04:-.22,j%4===0?.65:j%4===1?.8:j%4===2?.32:.22))));
   }
   const feet=[];
   for(let n=0;n<2;n++){
     const sampleFoot=(phase,key)=>sample(time((phase+n*.5)%1),r=>r.feet[n][key]);let toeOff=.55,low=Infinity;
     for(let q=.47;q<=.74;q+=.01){const z=sampleFoot(q,"forward");if(z<low){low=z;toeOff=q}}
     const stance=clamp(toeOff,.55,.65),support=[],swing=[],lift=[],travel=[],floor=Math.min(...rows.map(r=>r.feet[n].ground));
     const front=sampleFoot(0,"forward"),back=sampleFoot(stance,"forward"),span=Math.max(.10,front-back);
     for(let i=0;i<=12;i++){
       const q=i/12,sp=stance*q,sw=stance+(1-stance)*q;
       support.push(round(sampleFoot(sp,"pitch")));swing.push(round(sampleFoot(sw,"pitch")));
       lift.push(round(clamp(sampleFoot(sw,"ground")-floor,0,.115)*Math.min(1,q*6,(1-q)*6)));
       travel.push(round(clamp(1-2*(sampleFoot(sw,"forward")-back)/span,-1.20,1.20)));
     }
     swing[0]=support[12];swing[12]=support[0];travel[0]=1;travel[12]=-1;
     feet.push({support,swing,lift,travel,width:round(clamp(rows.reduce((s,r)=>s+r.feet[n].width,0)/rows.length,.035,.16)),stance:round(stance)});
   }
   clips.push({source:filename,frames:[start,end],family,cycle:round(cycle),speed:round(speed),turn:round(turn),accel:round(accel),stance:round((feet[0].stance+feet[1].stance)*.5),body,arms,feet});
 }
 return includeFrames?{clips,cache,dt}:clips;
}
function extractTransitions(cache,dt,filename){
 const clamp=(v,a,b)=>Math.max(a,Math.min(b,v)),round=x=>Math.round(x*100000)/100000,lerp=(a,b,w)=>a+(b-a)*w,wrap=x=>Math.atan2(Math.sin(x),Math.cos(x));
 const minima=[];
 for(let i=60;i<cache.length-60;i++){
   const speed=cache[i].speed;
   if(speed>.31||!cache.slice(i-16,i+17).every(r=>r.speed>=speed))continue;
   if(minima.length&&i-minima.at(-1)<40){if(speed<cache[minima.at(-1)].speed)minima[minima.length-1]=i}else minima.push(i);
 }
 const clips=[];
 const sample=(t,fn)=>{const j=Math.floor(t);return lerp(fn(cache[j]),fn(cache[Math.min(j+1,cache.length-1)]),t-j)};
 for(const center of minima){
   for(const kind of ["start","stop"]){
     let start=kind==="start"?center-5:center-44,end=kind==="start"?center+44:center+5;
     const initial=cache[start].speed,final=cache[end].speed;
     if(kind==="start"?(final-initial<.35||final<.65):(initial-final<.35||initial<.65))continue;
     const range=cache.slice(start,end+1),meanY=range.reduce((a,r)=>a+r.row[0],0)/range.length;
     const avgYaw=j=>Math.atan2(range.reduce((s,r)=>s+Math.sin(r.row[j]),0),range.reduce((s,r)=>s+Math.cos(r.row[j]),0));
     const yaw2=avgYaw(2),yaw3=avgYaw(3);
     const body=[],arms=[];
     for(let q=0;q<17;q++){
       const t=lerp(start,end,q/16);
       body.push([clamp(sample(t,r=>r.row[0])-meanY,-.045,.045),clamp(sample(t,r=>r.row[1]),-.055,.055),clamp(sample(t,r=>wrap(r.row[2]-yaw2)),-.18,.18),clamp(sample(t,r=>wrap(r.row[3]-yaw3)),-.18,.18),clamp(sample(t,r=>r.row[4]),-.095,.095),clamp(sample(t,r=>r.row[5]),-.065,.19)].map(round));
       arms.push(Array.from({length:8},(_,j)=>round(sample(t,r=>r.arms[j]))));
     }
     clips.push({source:filename,frames:[start,end],kind,duration:round((end-start)*dt),entry_speed:round(initial),exit_speed:round(final),body,arms});
   }
 }
 return clips;
}
const specs=[["Neutral_FW.bvh",0],["Neutral_TR1.bvh",0],["Old_FW.bvh",1],["Old_TR1.bvh",1],["LimpLeft_FW.bvh",2],["LimpLeft_TR1.bvh",2],["LimpRight_FW.bvh",3],["LimpRight_TR1.bvh",3]];
const dir=process.argv[2];
if(!dir)throw Error("Pass the 100STYLE BVH directory");
const clips=specs.flatMap(([file,family])=>extractCapture(fs.readFileSync(path.join(dir,file),'utf8'),file,family));
if(clips.length<40||clips.filter(c=>c.family===0).length<20)throw Error("Insufficient capture clips");
fs.writeFileSync('motion_capture_bank.gd','extends RefCounted\n# Derived from Ian Mason et al., The 100STYLE Dataset, CC BY 4.0.\n# Generated by tools/build_motion_bank.mjs; provenance in docs/MOTION_MATCHING.md.\n# Phase keys have left/right contact alignment, not generated variations.\nconst CLIPS = [\n'+clips.map(c=>'\t'+JSON.stringify(c)).join(',\n')+'\n]\n');
console.log(clips.length+' real capture cycles');

const transitionData=extractCapture(fs.readFileSync(path.join(dir,'Neutral_TR1.bvh'),'utf8'),'Neutral_TR1.bvh',0,true);
const transitions=extractTransitions(transitionData.cache,transitionData.dt,'Neutral_TR1.bvh');
fs.writeFileSync('motion_transition_bank.gd',"extends RefCounted\n# Non-looping starts/stops extracted from 100STYLE Neutral_TR1, CC BY 4.0.\n# Retargeted upper-body transition samples; ground contacts stay with IK.\nconst CLIPS = [\n"+transitions.map(c=>'\t'+JSON.stringify(c)).join(',\n')+'\n]\n');
console.log(transitions.length+' real start/stop transitions');
