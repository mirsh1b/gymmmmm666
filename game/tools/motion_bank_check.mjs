// Independent data integrity and reference matcher check (Node.js, no Godot required).
// Not a substitute for tools/motion_matching_test.gd or native visual review.
import fs from 'node:fs';
import { fileURLToPath } from 'node:url';
import path from 'node:path';
function verifyMotionData(clips,transitions,legacy,profiles){
 const assert=(cond,msg)=>{if(!cond)throw Error(msg)},clamp=(v,a,b)=>Math.max(a,Math.min(b,v)),lerp=(a,b,w)=>a+(b-a)*w,smooth=x=>clamp(x,0,1)**2*(3-2*clamp(x,0,1)),mod=(x,m)=>((x%m)+m)%m;
 const channel=(rows,p,j)=>{const x=mod(p,1)*rows.length,i=Math.floor(x),u=x-i,n=rows.length,a=rows[mod(i-1,n)][j],b=rows[i][j],c=rows[(i+1)%n][j],d=rows[(i+2)%n][j];return clamp(.5*(2*b+(-a+c)*u+(2*a-5*b+4*c-d)*u*u+(-a+3*b-3*c+d)*u*u*u),Math.min(b,c),Math.max(b,c))};
 const sourceRanges=new Set(),travelCurves=new Set();
 assert(clips.length>=50,"Not enough real cycles");assert(transitions.length>=12,"Not enough non-looping transitions");
 for(const c of clips){
  const key=c.source+":"+c.frames;assert(!sourceRanges.has(key),"Duplicate source range");sourceRanges.add(key);
  assert(c.frames.length===2&&c.frames[1]>c.frames[0]&&c.cycle>0&&c.speed>0&&c.stance>=.55&&c.stance<=.65,"Invalid cycle metadata");
  assert(c.body.length===24&&c.arms.length===24&&c.feet.length===2,"Missing pose keys");
  for(const [rows,n] of [[c.body,6],[c.arms,8]])for(const r of rows)assert(r.length===n&&r.every(Number.isFinite),"Invalid pose row");
  for(const f of c.feet){
   for(const k of ["support","swing","lift","travel"])assert(f[k].length===13&&f[k].every(Number.isFinite),"Invalid foot curve");
   assert(f.lift.every(v=>v>=0&&v<=.11501)&&f.lift[0]===0&&f.lift.at(-1)===0,"Clearance endpoints");
   assert(f.travel[0]===1&&f.travel.at(-1)===-1&&f.travel.every(v=>Math.abs(v)<=1.2),"Travel contact endpoints");
   assert(f.support.at(-1)===f.swing[0]&&f.support[0]===f.swing.at(-1),"Pitch contact seam");
   travelCurves.add(JSON.stringify(f.travel));
  }
 }
 assert(travelCurves.size===clips.length*2,"Duplicate measured swing trajectories");
 const transitionCounts={start:0,stop:0};
 for(const c of transitions){
  assert(c.kind in transitionCounts&&c.duration>0&&c.body.length===17&&c.arms.length===17,"Invalid transition");
  assert(c.kind==="start"?c.exit_speed>c.entry_speed:c.exit_speed<c.entry_speed,"Wrong transition direction");
  transitionCounts[c.kind]++;
  assert(c.body.concat(c.arms).every(r=>r.every(Number.isFinite)),"Invalid transition keys");
 }
 const feature=(p,side)=>{
  const f=[],phase=side*.5;
  for(const [kind,scales] of [["body",[23,18,5,5,12,5]],["arms",[3,2.4,5,4,3,2.4,5,4]]]){
   for(let j=0;j<scales.length;j++){const v=channel(p[kind],phase,j),n=channel(p[kind],phase+.07,j);f.push(v*scales[j],(n-v)*scales[j]*1.3)}
  }
  for(let foot=0;foot<2;foot++)f.push((foot===side?p.feet[foot].support[0]:p.feet[foot].support.at(-1))*4,p.feet[foot].width*10);
  return f;
 };
 const descriptors=clips.flatMap(c=>[feature(c,0),feature(c,1)]);
 const profile=(style,id)=>{
  const p=profiles[style],a=legacy[p[0]],b=legacy[p[1]],v=id<0?0:mod(id,30)/29-.5,w=clamp(p[2]+v*.24,0,1),mix=(a,b)=>a.map((x,i)=>lerp(x,b[i],w));
  const feet=a.feet.map((f,i)=>({support:mix(f.support,b.feet[i].support),swing:mix(f.swing,b.feet[i].swing),lift:mix(f.lift,b.feet[i].lift),width:lerp(f.width,b.feet[i].width,w),stance:lerp(f.stance,b.feet[i].stance,w)}));
  return {body:a.body.map((r,i)=>mix(r,b.body[i])),arms:a.arms.map((r,i)=>mix(r,b.arms[i])),feet,stance:clamp((feet[0].stance+feet[1].stance)*.5,.55,.65),cadence:p[3]*(1+v*.12)};
 };
 const distance=(a,b)=>a.reduce((s,v,i)=>s+(v-b[i])**2,0)/a.length;
 const family=s=>s===5?1:s===6?2:s===7?3:0;
 const simulate=(style,id,dt)=>{
  const base=profile(style,id),baseFeatures=[feature(base,0),feature(base,1)],targetMix=family(style)===0?.66:.44;
  let current=-1,previous=-1,contact=-1,blend=1,serial=0,recent=[],scans=0,phase=0,previousYaw=0,maxJump=0;
  const seen=new Set(),sequence=[];
  for(let i=0;i<Math.round(12/dt);i++){
   const t=i*dt,speed=t<4?1.25:t<8?1.7:2.4,turn=t<4?0:t<8?1.4:-1.4,accel=t<4?0:t<8?.5:-.5;
   const pace=smooth((speed-.55)/(2.4-.55));
   const stride=id=>id<0?1:clamp(clips[id].cycle*clips[id].speed/.95,.91,1.09);
   const cadence=lerp(1,lerp(stride(previous),stride(current),smooth(blend)),targetMix);
   const cycle=Math.min(lerp(1.17,.73,pace)*base.cadence*cadence,.84/(speed*base.stance));
   phase=mod(phase+dt/cycle,1);blend=Math.min(1,blend+dt/.30);
   const side=Math.floor(phase*2);
   if(current<0||side!==contact){
    contact=side;
    if(current<0||blend>=.999){
     const b=baseFeatures[side],prior=current<0?b:b.map((v,j)=>lerp(v,lerp(previous<0?v:descriptors[previous*2+side][j],descriptors[current*2+side][j],smooth(blend)),targetMix));
     let best=Infinity,selected=-1;
     for(let k=0;k<clips.length;k++){
      const c=clips[k];if(c.family!==0&&c.family!==family(style))continue;
      const d=descriptors[k*2+side],speedError=(c.speed-clamp(speed/2.6*1.48,.38,1.55))/.55,turnError=(c.turn-clamp(turn*.52,-1.7,1.7))/1.2,accelError=(c.accel-clamp(accel*.40,-1.8,1.8))/1.6,stanceError=(c.stance-base.stance)/.1;
      const actual=d.map((v,j)=>lerp(b[j],v,targetMix));
      let cost=.42*speedError**2+.52*turnError**2+.16*accelError**2+.11*stanceError**2+1.25*distance(actual,prior)+.30*distance(d,b);
      if(c.family!==family(style))cost+=.54;
      if(k===current)cost+=1.35;else if(recent.includes(k))cost+=.78;
      cost+=mod(k*97+(id+1)*53+serial*131,101)*.0016;
      if(cost<best){best=cost;selected=k}
     }
     scans++;
     if(selected>=0&&selected!==current){previous=current;current=selected;blend=0;serial++;recent.push(selected);if(recent.length>4)recent.shift();sequence.push(selected)}
    }
   }
   assert(current>=0,"No matching candidate");
   assert(clips[current].family===0||clips[current].family===family(style),"Incompatible family selected");
   seen.add(current);
   const b=channel(base.body,phase,2),next=channel(clips[current].body,phase,2),before=previous<0?b:channel(clips[previous].body,phase,2),yaw=lerp(b,lerp(before,next,smooth(blend)),targetMix);
   if(i>0)maxJump=Math.max(maxJump,Math.abs(yaw-previousYaw));previousYaw=yaw;
   assert(Number.isFinite(yaw)&&speed*cycle*base.stance*.5<=.420001,"Pose or reach bound");
  }
  assert(seen.size>=3,"Too little capture variety");assert(scans<=50,"Search ran too frequently");assert(maxJump<.38,"Excessive blended yaw jump");
  return {sequence,distinct:seen.size,scans,maxJump};
 };
 let minDistinct=Infinity,maxScans=0,maxJump=0,totalScans=0;
 for(const dt of [1/60,1/15])for(let i=0;i<38;i++){
  const style=i<30?mod(i*5+2,6):i-30,id=i<30?i:-1;
  const first=simulate(style,id,dt),second=simulate(style,id,dt);
  assert(JSON.stringify(first.sequence)===JSON.stringify(second.sequence),"Non-deterministic reference match");
  minDistinct=Math.min(minDistinct,first.distinct);maxScans=Math.max(maxScans,first.scans);maxJump=Math.max(maxJump,first.maxJump);totalScans+=first.scans;
 }
 return {cycles:clips.length,contactFragments:descriptors.length,transitions:transitions.length,transitionCounts,uniqueTravelCurves:travelCurves.size,simulatedSequences:76,minDistinct,maxScansPer12Seconds:maxScans,maxYawDelta:Math.round(maxJump*10000)/10000,totalReferenceScans:totalScans};
}
const root=path.resolve(path.dirname(fileURLToPath(import.meta.url)),'..');
const read=name=>fs.readFileSync(path.join(root,name),'utf8');
const data=(s,name)=>JSON.parse(s.slice(s.indexOf("const "+name+" = ")+("const "+name+" = ").length).trim());
const style=read('walk_style.gd'),profiles=JSON.parse(style.slice(style.indexOf("const PROFILES=")+15,style.indexOf("\nstatic func clean")).trim());
console.log(JSON.stringify(verifyMotionData(data(read('motion_capture_bank.gd'),'CLIPS'),data(read('motion_transition_bank.gd'),'CLIPS'),data(read('walk_capture_data.gd'),'TRACKS'),profiles),null,2));
