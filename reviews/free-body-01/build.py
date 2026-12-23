from geometry import *
import struct,json,sys
src=Path(sys.argv[1]);out=Path(sys.argv[2]);out.mkdir(exist_ok=True,parents=True);m=Model(src)
group={}
def read(k):return target(src/'targets'/(k+'.target'),len(m.base))
def acc(n,c):group[n]=group.get(n,0.)+c
for side in ('l','r'):
 for limb,k in [('upperarm',.95),('upperarm-shoulder',.90),('lowerarm',.72),('upperleg',.98),('lowerleg',.80)]:acc('muscle',k*read(side+'-'+limb+'-muscle-incr'))
 for limb,k in [('upperarm',.60),('lowerarm',.25)]:acc('fat',k*read(side+'-'+limb+'-fat-incr'))
for n,k in [('torso-muscle-pectoral-incr',1.0),('torso-muscle-dorsi-incr',1.),('torso-vshape-incr',.58),('torso-scale-depth-incr',.32),('measure-upperarm-circ-incr',.24),('measure-thigh-circ-incr',.36),('measure-calf-circ-incr',.23),('buttocks-volume-incr',.28)]:acc('muscle',k*read(n))
for n,k in [('measure-waist-circ-incr',.98),('buttocks-volume-incr',.52),('stomach-tone-decr',.76)]:acc('fat',k*read(n))
tone=read('stomach-tone-incr')
def co(t):
 return [('min',-t),('average',1+t)] if t<0 else [('average',1-t),('max',t)]
def specimen(s,percent):
 d=(percent-9.)/17.
 # The stock "weight" knob represents overall build, not a medical body-fat percentage.
 a=np.clip(-1+2.55*s,-1,1);w=np.clip(-1+1.91*s+.16*d*max(0.,s),-1,1)
 base=m.base+m.male+sum(m.forms[x,y]*u*v for x,u in co(a) for y,v in co(w))
 h=max(0.,(s-.24)/.76)
 if s<0:base=base+(m.forms["min","min"]-m.forms["min","average"])*(-s)
 base=base+group['muscle']*h*(1-.38*d)+group['fat']*d*(.66+.48*s)+tone*h*(1-.84*d)*.66
 return m.normalized(m.fit(base))
def density(f):return 1./((f/100)/900+(1.-f/100)/1100)
def pick(kg,f):
 lo,hi=-.25,1.50
 for _ in range(18):
  mid=(lo+hi)/2
  if m.volume(specimen(mid,f))*density(f)<kg:lo=mid
  else:hi=mid
 v=specimen((lo+hi)/2,f);vol=m.volume(v);return v,{'target_kg':kg,'fat_design_percent':f,'shape_parameter':round((lo+hi)/2,4),'height_m':round(np.ptp(v[:,1]),5),'volume_l':round(vol*1000,3),'volume_estimated_kg':round(vol*density(f),3)}
vs0=m.normalized(m.real)
ALL=[];info=[]
for kg in (50,100,130):
 for f in (9,14,26):
  v,i=pick(kg,f);ALL.append(v);info.append(i)
print(json.dumps(info,indent=1))
# Save the real source surface plus 9 morph targets in one GLB. Add no substitute figures.
mp={};nt=[];sig=[];ind=[]
for face,faceuv in zip(m.faces,m.faceuv):
 nn=[]
 for a,b in zip(face,faceuv):
  if (a,b) not in mp:
   mp[a,b]=len(sig);sig.append(a);nt.append(b)
  nn.append(mp[a,b])
 for j in range(1,len(nn)-1):ind.extend((nn[0],nn[j],nn[j+1]))
sigs=np.asarray(sig);inds=np.asarray(ind,dtype='<u2');allbuf=bytearray();views=[];access=[]
def ar(a,typ,component=5126,bounds=False):
 a=np.ascontiguousarray(a,dtype=('<u2' if component==5123 else '<f4'));start=len(allbuf);blob=a.tobytes();allbuf.extend(blob);allbuf.extend(b'\0'*((-len(allbuf))%4));views.append({'buffer':0,'byteOffset':start,'byteLength':len(blob)});t={'bufferView':len(views)-1,'componentType':component,'count':len(a),'type':typ}
 if bounds:t.update(min=a.min(axis=0).tolist(),max=a.max(axis=0).tolist())
 access.append(t);return len(access)-1
def nor(v):
 n=np.zeros_like(v);t=m.tris;c=np.cross(v[t[:,1]]-v[t[:,0]],v[t[:,2]]-v[t[:,0]])
 for i in range(3):np.add.at(n,t[:,i],c)
 return n/np.maximum(np.linalg.norm(n,axis=1,keepdims=True),1e-10)
ns=nor(vs0);uv=m.uv[nt].copy();uv[:,1]=1-uv[:,1]
attrs={'POSITION':ar(vs0[sigs],'VEC3',bounds=True),'NORMAL':ar(ns[sigs],'VEC3'),'TEXCOORD_0':ar(uv,'VEC2')};ix=ar(inds,'SCALAR',5123);ta=[{'POSITION':ar((v-vs0)[sigs],'VEC3',bounds=True),'NORMAL':ar((nor(v)-ns)[sigs],'VEC3')} for v in ALL];names=['kg%d_fat%d'%(i['target_kg'],i['fat_design_percent']) for i in info]
g={'asset':{'version':'2.0','generator':'MakeHuman stock proxy study','copyright':'MakeHuman CC0; see CREDITS.md'},'scenes':[{'nodes':[0]}],'scene':0,'nodes':[{'mesh':0,'name':'MakeHumanAuthorProxy'}],'meshes':[{'name':'male_muscle_13290','extras':{'targetNames':names},'weights':[0.]*9,'primitives':[{'attributes':attrs,'indices':ix,'targets':ta}]}],'buffers':[{'byteLength':len(allbuf)}],'bufferViews':views,'accessors':access}
j=json.dumps(g,separators=(',',':')).encode();j+=b' '*((-len(j))%4);bl=struct.pack('<4sII','glTF'.encode(),2,28+len(j)+len(allbuf))+struct.pack('<I4s',len(j),b'JSON')+j+struct.pack('<I4s',len(allbuf),b'BIN\0')+allbuf;(out/'makehuman.glb').write_bytes(bl);(out/'profiles.json').write_text(json.dumps(info,indent=2));print('actual GLB:',len(bl),len(sigs),len(inds)//3,'9 morph targets, original basis')
