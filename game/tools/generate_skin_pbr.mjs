// Original deterministic skin texture authoring, no third-party assets.
// Run: node game/tools/generate_skin_pbr.mjs
import {writeFileSync} from "node:fs";
function generate(N=512){
 const wrap=(v,m)=>((v%m)+m)%m, clamp=(v,l=0,h=1)=>Math.max(l,Math.min(h,v)), mix=(a,b,t)=>a+(b-a)*t;
 function hash(x,y,seed){let n=Math.imul(x+8191,374761393)+Math.imul(y+4099,668265263)+Math.imul(seed,1274126177)|0;n=Math.imul(n^(n>>>13),1274126177);return ((n^(n>>>16))>>>0)/4294967295}
 function noise(u,v,c,seed){let x=u*c,y=v*c,ix=Math.floor(x),iy=Math.floor(y),a=x-ix,b=y-iy;a=a*a*(3-2*a);b=b*b*(3-2*b);return mix(mix(hash(wrap(ix,c),wrap(iy,c),seed),hash(wrap(ix+1,c),wrap(iy,c),seed),a),mix(hash(wrap(ix,c),wrap(iy+1,c),seed),hash(wrap(ix+1,c),wrap(iy+1,c),seed),a),b)}
 function pores(u,v){const C=76,x=u*C,y=v*C,ix=Math.floor(x),iy=Math.floor(y);let best=1e6,next=1e6,radius=.13;for(let j=-1;j<=1;j++)for(let i=-1;i<=1;i++){let gx=ix+i,gy=iy+j,cx=wrap(gx,C),cy=wrap(gy,C),dx=x-gx-.12-.76*hash(cx,cy,9),dy=y-gy-.12-.76*hash(cx,cy,10),r=Math.hypot(dx,dy);if(r<best){next=best;best=r;radius=.105+.10*hash(cx,cy,11)}else if(r<next)next=r;}return [Math.exp(-Math.pow(best/radius,2)*1.3),Math.exp(-Math.pow((next-best)/.065,2)),Math.exp(-Math.pow((best-radius*1.35)/(.6*radius),2))]}
 const heights=new Float32Array(N*N), albedo=new Uint8Array(N*N*3), normal=new Uint8Array(N*N*3), surface=new Uint8Array(N*N*3);
 const byte=v=>Math.round(clamp(v)*255);
 for(let y=0;y<N;y++)for(let x=0;x<N;x++){let u=x/N,v=y/N,i=y*N+x,[pit,furrow,rim]=pores(u,v);
  let broad=noise(u,v,5,21)-.5,mid=noise(u,v,17,22)-.5,fine=noise(u,v,41,23)-.5,grain=noise(u,v,128,24)-.5,micro=noise(u,v,192,32)-.5,nano=noise(u,v,256,33)-.5;
  let freckle=Math.pow(clamp((noise(u,v,36,26)-.69)/.31),2);
  let flush=noise(u,v,9,30)-.5,oil=noise(u,v,14,31)-.5;
  heights[i]=-.36*pit-.065*furrow+.045*rim+.17*fine+.07*grain+.07*mid+.045*micro+.024*nano;
  const pigment=.5+broad*.065+mid*.038+fine*.022+micro*.008+nano*.003-pit*.013-freckle*.028;
  albedo[i*3]=byte(pigment+.036*flush);albedo[i*3+1]=byte(pigment-.016*flush);albedo[i*3+2]=byte(pigment-.025*flush);
  surface[i*3]=byte(.65+.16*oil+.06*fine+.025*micro+.010*nano+.04*pit);
  surface[i*3+1]=byte(1-.17*pit-.035*furrow-.014*micro);
  surface[i*3+2]=byte(.5+.18*broad+.10*mid);
 }
 for(let y=0;y<N;y++)for(let x=0;x<N;x++){let i=y*N+x,dx=(heights[y*N+wrap(x+1,N)]-heights[y*N+wrap(x-1,N)])*.8,dy=(heights[wrap(y+1,N)*N+x]-heights[wrap(y-1,N)*N+x])*.8,len=Math.hypot(dx,dy,1);normal[i*3]=byte(.5-.5*dx/len);normal[i*3+1]=byte(.5-.5*dy/len);normal[i*3+2]=byte(.5+.5/len)}
 return {albedo,normal,surface}
}
function png(rgb,N){
 const be=n=>[n>>>24&255,n>>>16&255,n>>>8&255,n&255],raw=new Uint8Array(N*(N*3+1));for(let y=0;y<N;y++)raw.set(rgb.subarray(y*N*3,(y+1)*N*3),y*(N*3+1)+1);
 let a=1,b=0;for(let v of raw){a=(a+v)%65521;b=(b+a)%65521}
 let z=[0x78,0x01];for(let i=0;i<raw.length;i+=65535){const len=Math.min(65535,raw.length-i),inv=65535-len;z.push(i+len===raw.length?1:0,len&255,len>>>8,inv&255,inv>>>8);for(let j=i;j<i+len;j++)z.push(raw[j])}z.push(...be((b<<16)|a));
 const table=Array.from({length:256},(_,i)=>{for(let j=0;j<8;j++)i=(i&1)?(0xedb88320^(i>>>1)):(i>>>1);return i>>>0});
 function chunk(name,data){const type=Array.from(name,c=>c.charCodeAt(0));let crc=0xffffffff;for(let v of type)crc=table[(crc^v)&255]^(crc>>>8);for(let v of data)crc=table[(crc^v)&255]^(crc>>>8);return [be(data.length),type,data,be((crc^0xffffffff)>>>0)]}
 const pieces=[[137,80,78,71,13,10,26,10],...chunk("IHDR",[...be(N),...be(N),8,2,0,0,0]),...chunk("IDAT",z),...chunk("IEND",[])];let result=new Uint8Array(pieces.reduce((a,b)=>a+b.length,0)),off=0;for(let p of pieces){result.set(p,off);off+=p.length}return result;
}
const maps=generate(512);
const names={albedo:"skin_pigment.png",normal:"skin_normal.png",surface:"skin_surface.png"};
for(const [kind,data] of Object.entries(maps)) writeFileSync(new URL("../assets/body/"+names[kind],import.meta.url),png(data,512));
