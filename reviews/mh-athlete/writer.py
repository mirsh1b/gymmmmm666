import json,struct,io
import numpy as np
from PIL import Image,ImageOps,ImageFilter
from geometry_utils import *
class Writer:
 def __init__(self):self.buf=bytearray();self.views=[];self.access=[];self.materials=[];self.images=[];self.textures=[];self.meshes=[];self.counts=[]
 def blob(self,b):
  i=len(self.buf);self.buf+=b;self.buf+=b'\0'*((-len(self.buf))%4);self.views.append({'buffer':0,'byteOffset':i,'byteLength':len(b)});return len(self.views)-1
 def acc(self,a,ty,dt=5126,bounds=False):
  a=np.ascontiguousarray(a,dtype={5123:'<u2',5121:'u1',5126:'<f4'}[dt]);v=self.blob(a.tobytes());q={'bufferView':v,'componentType':dt,'count':len(a),'type':ty}
  if bounds:q.update(min=np.atleast_1d(a.min(axis=0)).tolist(),max=np.atleast_1d(a.max(axis=0)).tolist())
  self.access.append(q);return len(self.access)-1
 def image(self,path,size,alpha=False,bump=False):
  im=Image.open(path);im.thumbnail((size,size),Image.Resampling.LANCZOS)
  if bump:
   lum=np.asarray(im.convert('L').filter(ImageFilter.GaussianBlur(radius=.65)),float)/255
   dx=(np.roll(lum,-1,1)-np.roll(lum,1,1))*1.65;dy=(np.roll(lum,-1,0)-np.roll(lum,1,0))*1.65;nn=norm(np.stack((-dx,dy,np.ones_like(dx)),axis=-1));im=Image.fromarray(((nn*.5+.5)*255).astype('uint8'),'RGB')
  io0=io.BytesIO()
  if alpha or bump:im.convert('RGBA' if alpha else 'RGB').save(io0,'PNG',optimize=False);ext='png'
  else:im.convert('RGB').save(io0,'JPEG',quality=91,subsampling=0);ext='jpeg'
  v=self.blob(io0.getvalue());self.images.append({'bufferView':v,'mimeType':'image/'+ext,'name':path.stem+('_micro_normal' if bump else '')});self.textures.append({'source':len(self.images)-1});return len(self.textures)-1
 def mat(self,name,color,rough=.7,texture=None,size=1024,alpha=False,normal=None,bump_strength=0.):
  q={'name':name,'pbrMetallicRoughness':{'baseColorFactor':list(color)+[1.],'metallicFactor':0.,'roughnessFactor':rough}}
  if texture:q['pbrMetallicRoughness']['baseColorTexture']={'index':self.image(texture,size,alpha)}
  if alpha:q.update(alphaMode='MASK',alphaCutoff=.34,doubleSided=True)
  if normal:q['normalTexture']={'index':self.image(normal,1024),'scale':.56}
  elif bump_strength and texture:q['normalTexture']={'index':self.image(texture,size,False,True),'scale':bump_strength}
  self.materials.append(q);return len(self.materials)-1
 def mesh(self,name,states,faces,uv,faceuv,j4,w4,mat,names,extra=None):
  ids,uid,t=split_uv(faces,faceuv)
  if len(ids)>65535:raise ValueError(name)
  idx=tri(faces);V=states[0];N=normals(V,idx);tex=uv[uid].copy();tex[:,1]=1-tex[:,1]
  pos=self.acc(V[ids],'VEC3',bounds=True);nor=self.acc(N[ids],'VEC3')
  attrs={'POSITION':pos,'NORMAL':nor,'TEXCOORD_0':self.acc(tex,'VEC2'),'JOINTS_0':self.acc(j4[ids],'VEC4',5121),'WEIGHTS_0':self.acc(w4[ids],'VEC4')}
  # Add vertex tangents computed against the UVs when required for a normal map.
  if 'normalTexture' in self.materials[mat]:
   pn=V[ids];a,b,c=(t[:,i] for i in range(3));xy1=tex[b]-tex[a];xy2=tex[c]-tex[a];den=xy1[:,0]*xy2[:,1]-xy1[:,1]*xy2[:,0];factor=np.divide(1.,den,out=np.zeros_like(den),where=np.abs(den)>1e-14)
   dt=((pn[b]-pn[a])*xy2[:,1,None]-(pn[c]-pn[a])*xy1[:,1,None])*factor[:,None];db=((pn[c]-pn[a])*xy1[:,0,None]-(pn[b]-pn[a])*xy2[:,0,None])*factor[:,None];tans=np.zeros_like(pn);bits=np.zeros_like(pn)
   for i in range(3):np.add.at(tans,t[:,i],dt);np.add.at(bits,t[:,i],db)
   n=N[ids];tan=norm(tans-n*np.sum(tans*n,1)[:,None]);bad=np.linalg.norm(tan,axis=1)<.25
   tan[bad]=norm(np.cross(n[bad],np.where(np.abs(n[bad,0:1])<.9,[1.,0.,0.],[0.,1.,0.])));sign=np.where(np.sum(np.cross(n,tan)*bits,axis=1)<0,-1.,1.);attrs['TANGENT']=self.acc(np.column_stack((tan,sign)),'VEC4')
  pr={'indices':self.acc(t.ravel(),'SCALAR',5123),'attributes':attrs,'material':mat};q={'name':name,'primitives':[pr]}
  if len(states)>1:
   ta=[]
   for S in states[1:]:
    ta.append({'POSITION':self.acc((S-V)[ids],'VEC3',bounds=True),'NORMAL':self.acc((normals(S,idx)-N)[ids],'VEC3')})
   pr['targets']=ta;q.update(weights=[0.]*len(ta),extras={'targetNames':names})
  self.meshes.append(q);self.counts.append((name,len(ids),len(t)));return len(self.meshes)-1
 def finish(self,path,rig_nodes,world,meta):
  k=len(rig_nodes);bnodes=rig_nodes+[{'name':q['name'],'mesh':i,'skin':0} for i,q in enumerate(self.meshes)]
  from clips import clips
  tracks=clips(self,rig_nodes,world);inv=np.array([np.linalg.inv(M).T.reshape(-1) for M in world]);ib=self.acc(inv,'MAT4')
  g={'asset':{'version':'2.0','generator':'Independent MakeHuman athlete workshop','copyright':'Original MakeHuman mesh, rig, source assets: CC0. Adapted for this independent model trial.'},'extras':meta,'animations':tracks,'scenes':[{'nodes':[0]+list(range(k,len(bnodes)))}],'scene':0,'nodes':bnodes,'meshes':self.meshes,'skins':[{'name':'MakeHuman humanoid skin','skeleton':0,'joints':list(range(k)),'inverseBindMatrices':ib}],'materials':self.materials,'textures':self.textures,'images':self.images,'buffers':[{'byteLength':len(self.buf)}],'bufferViews':self.views,'accessors':self.access};j=json.dumps(g,separators=(',',':')).encode();j+=b' '*((-len(j))%4);bl=struct.pack('<4sII',b'glTF',2,28+len(j)+len(self.buf))+struct.pack('<I4s',len(j),b'JSON')+j+struct.pack('<I4s',len(self.buf),b'BIN\0')+self.buf;path.write_bytes(bl)
