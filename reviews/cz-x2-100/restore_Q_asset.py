from pathlib import Path
import sys;from glbio import *
inp,out=map(Path,sys.argv[1:]);assert not out.exists() and out.resolve()!=inp.resolve();g=GLB(inp);assert g.sha=='eb8abeddeb4a949f3fd9c8aa62804447e6b2e3270bcb0cff39adba9107b2eb26';js=g.atr('JOINTS_0');ws=g.atr('WEIGHTS_0');n=0
for side,(lo,hi) in enumerate([(3,4),(9,10)]):
 chain=[lo,*range(86+side*7,93+side*7),hi]
 for i in np.flatnonzero((((js==lo)*ws).sum(1)>0)&(((js==hi)*ws).sum(1)>0)):
  a=np.flatnonzero((js[i]==lo)&(ws[i]>0))[0];b=np.flatnonzero((js[i]==hi)&(ws[i]>0))[0];v=ws[i,a]+ws[i,b];t=8*float(ws[i,b])/v;k=min(7,int(t));js[i,a]=chain[k];js[i,b]=chain[k+1];ws[i,b]=(t-k)*v;ws[i,a]=v-ws[i,b];n+=1
j=g.j;skin=j['skins'][0];ib=g.acc(skin['inverseBindMatrices']).copy();ib=np.vstack([ib,np.tile(np.eye(4,dtype='<f4').reshape(1,-1),(14,1))]);offset=(len(g.bin)+3)//4*4;g.bin=bytearray(bytes(g.bin)+b'\0'*(offset-len(g.bin))+ib.astype('<f4').tobytes());idx=len(j['bufferViews']);j['bufferViews'].append({'buffer':0,'byteOffset':offset,'byteLength':ib.nbytes});j['accessors'][skin['inverseBindMatrices']]['bufferView']=idx;j['accessors'][skin['inverseBindMatrices']]['count']=100
for k in range(86,100):
 ni=len(j['nodes']);j['nodes'].append({'name':f'CZB{k:02d}'});j['nodes'][0]['children'].append(ni);skin['joints'].append(ni)
j['buffers'][0]['byteLength']=len(g.bin);g.save(out);print('Changed',n,'GLB',GLB(out).sha);assert n==376

assert GLB(out).sha=='d71dcb937f96754fc0c71b433f62a5611ec16742e12222b79cb86b0f3a98136b'
