import sys,json,time
from pathlib import Path
import numpy as np
from itertools import product
from PIL import Image,ImageDraw,ImageFont
from shapes import src,out,m,pick,read,relief
from geometry_utils import *
from geometry import read_obj
from writer import Writer
from kit import cloth_patch,club_patch
costume=src/'costume';dest=out;dest.mkdir(exist_ok=True,parents=True);w=Writer()
keys=[(k,f) for k in (50,100,130) for f in (5,9,12,14,26)];names=['%dkg_fat%d'%p for p in keys];states=[pick(k,f) for k,f in [(100,12)]+keys]
body=[a[1] for a in states];B=[a[0] for a in states];info=[a[2] for a in states];print('SURFACE',info,flush=True)
# Independent additive training controls: regional author targets remain additive to the
# chosen career phenotype. Gel-like global body scaling is explicitly not performed.
b0=B[0];gr=[('Chest',read('torso-muscle-pectoral-incr')),('Back',read('torso-muscle-dorsi-incr')),('Shoulders',sum(read(side+'-upperarm-shoulder-muscle-incr') for side in ('l','r'))),('Abs',read('stomach-tone-incr'))]
arms=sum(read(side+'-upperarm-muscle-incr') for side in ('l','r'));rootshape=m.fit(b0);lo0=rootshape[:,1].min();scale0=1.78/np.ptp(rootshape[:,1]);depth=b0[:,2]*scale0;fr=1./(1.+np.exp(-(depth-.067)*37))
gr.extend([('Biceps',arms*fr[:,None]),('Triceps',arms*(1.-fr[:,None])),('Forearms',sum(read(side+'-lowerarm-muscle-incr') for side in ('l','r'))),('Legs',sum(read(side+'-'+a+'-muscle-incr') for side in ('l','r') for a in ('upperleg','lowerleg')))])
regional={}
for n,dg in gr:
 b=b0+.48*dg;v=relief(m.normalized(m.fit(b)),info[0]['shape'],12.)
 if n=='Abs':
  x,y,z=v.T;ax=np.abs(x);mask=np.exp(-.5*((ax-.04)/.029)**2)*np.exp(-.5*((y-1.17)/.083)**2)/(1.+np.exp(-(z-.095)*55));v[:,2]+=.006*mask
 names.append('Train_'+n);B.append(b);body.append(v);dist=np.linalg.norm(v-body[0],axis=1);regional[n]={'over1mm':int((dist>.001).sum()),'max_mm':round(1000*float(dist.max()),3)};assert regional[n]['over1mm']>=6,n
print('REGIONAL',regional,flush=True)
Bsk=json.loads((costume/'default.mhskel').read_text());Wsk=json.loads((costume/'default_weights.mhw').read_text());bones,bid,W,wtable,nodes=make_rig(B[0],Bsk,Wsk,m)
# Map the same reference height/ground to body, eyes, hair, brows, clothes and rig.
def engine_coords(v,b):
 raw=m.fit(b);v=v.copy();v[:,1]-=raw[:,1].min();v*=1.78/np.ptp(raw[:,1]);return v
bodytable=np.maximum((wtable[m.ids]*m.w[:,:,None]).sum(1),0)
j4,skin4w=skin4(bodytable)
skindir=costume/'skins/young_caucasian_male2';skinpath=next(skindir.glob('*diffuse*png'))
from stage_materials import skin_finish
skinpath=skin_finish(skinpath,dest)
mat=w.mat('Natural skin | MakeHuman 2K + micro surface',(.89,.80,.753),.69,skinpath,2048,bump_strength=.23)
# Fully clothed surfaces are culled under the middle of the shorts / trainers. There
# is overlap inside both hems. Skin for upper body, thighs and lower legs is retained.
real=body[0];sel=[]
for i,f in enumerate(m.faces):
 a=real[f];hidden=(a[:,1].min()>.924 and a[:,1].max()<.968 and np.abs(a[:,0]).max()<.275) or a[:,1].max()<.061
 if not hidden:sel.append(i)
w.mesh('Body',body,[m.faces[i] for i in sel],m.uv,[m.faceuv[i] for i in sel],j4,skin4w,mat,names)
def accessory(folder,stem,name,texfile,col,rough=.7,alpha=False,size=768,normal=False):
 d=costume/folder;vv,uu,ff,fu=read_obj(d/(stem+'.obj'));fit=Fit(d/(stem+'.mhclo'),len(vv));J,A=weighted4(wtable,fit)
 allv=[engine_coords(fit.apply(b),b) for b in B];tx=costume/texfile
 if name=='Eyes': # eyes have a safe rigid per-eye fallback when helper vertices carry no skin weights
  for i,v in enumerate(allv[0]):
   J[i]=[bid['eye.L' if v[0]>=0 else 'eye.R'],0,0,0];A[i]=[1,0,0,0]
 elif name in ['Brows','Hair']:
  # Do not let unweighted helper objects drift into the hips when the head turns.
  mask=(J[:,0]==bid['root']);J[mask]=[bid['head'],0,0,0];A[mask]=[1,0,0,0]
 else:
  weightsfile=d/(stem+'.mhw')
  if weightsfile.exists():
   source=json.loads(weightsfile.read_text())['weights'];wa=np.zeros((len(vv),len(bones))); 
   for bn,items in source.items():
    if bn in bid:
     for vi,we in items:wa[vi,bid[bn]]=we
   mask=wa.sum(1)>0.;x,y=skin4(wa);J[mask]=x[mask];A[mask]=y[mask]
 mate=w.mat(name,col,rough,tx,size,alpha,(d/(stem+'_normal.png') if normal and (d/(stem+'_normal.png')).exists() else None))
 if name=='Brows':w.materials[mate].update(alphaMode='BLEND');w.materials[mate].pop('alphaCutoff',None)
 w.mesh(name,allv,ff,uu,fu,J,A,mate,names)
accessory('eyes/low-poly','low-poly','Eyes','eyes/materials/brown_eye.png',(1.,1.,1.),.24,size=512)
accessory('hair/short02','short02','Hair','hair/short02/short02_diffuse.png',(.82,.73,.68),.77,True,1536,True)
accessory('eyebrows/eyebrow012','eyebrow012','Brows','eyebrows/eyebrow012/eyebrow012.png',(.81,.75,.70),.86,True,512)
accessory('clothes/shoes05','shoes05','Trainers','clothes/shoes05/shoes05_diffuse.png',(.90,.88,.84),.68,False,1024,True)
# Narrow real cuff and waistband cast shadows independent of the body.
# A low-contrast ripstop texture uses no third-party graphics.
tex=Image.new('RGB',(128,128));arr=np.asarray(tex).copy();yy,xx=np.mgrid[:128,:128];v=2.2*np.sin(2*np.pi*yy/4)+1.4*np.sin(2*np.pi*xx/3)+np.where((xx%32==0)|(yy%32==0),1.6,0);base=np.array([43,48,52]);arr[:]=np.uint8(np.clip(base[None,None,:]+v[:,:,None],0,255));Image.fromarray(arr).save(dest/'cloth.png')
cloth=w.mat('Blue-spruce ripstop training shorts',(1.,1.,1.),.89,dest/'cloth.png',128)
band=w.mat('Graphite elastic waistband',(.025,.034,.039),.86)
hem=w.mat('Ochre hem piping',(.40,.205,.055),.74)
for n,y1,y2,start,kind,M in [('TrainingShorts',.829,1.003,.0068,'shorts',cloth),('Waistband',.973,1.006,.0097,'band',band),('StitchedHem',.829,.836,.0098,'trim',hem)]:
 V,F,U,Fu,J,A=cloth_patch(real,body,m.faces,bodytable,y1,y2,start,kind);w.mesh(n,V,F,U,Fu,J,A,M,names)
 if n=='TrainingShorts':
  # Original woven DVOR club badge mounted to the actual finished garment.
  img=Image.new('RGB',(256,108),'#183a40');pen=ImageDraw.Draw(img);ft=ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf',61);pen.rounded_rectangle((4,4,251,103),radius=8,outline='#c0a76e',width=4);pen.text((23,13),'ДВОР',font=ft,fill='#f4e4bc');img.save(dest/'badge.png')
  badge=w.mat('Woven DVOR club badge',(1,1,1),.87,dest/'badge.png',256);V2,F2,U2,T2,J2,W2=club_patch(V,F,J,A);w.mesh('ClubBadge',V2,F2,U2,T2,J2,W2,badge,names)
meta={'source':'MakeHuman CC0, male_muscle_13290; openly licensed stock rig and original components','height_m':1.78,'previews':info[1:],'regional_controls':regional,'rig_bones':len(bones),'surfaces':[list(row) for row in w.counts]}
w.finish(dest/'athlete.glb',nodes,W,meta);(dest/'athlete.json').write_text(json.dumps(meta,indent=2));print('FINAL',w.counts,len(bones),(dest/'athlete.glb').stat().st_size)
