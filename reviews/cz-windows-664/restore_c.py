"""Restore diagnostic-C to a separate file from the already published R4 derivative. Never overwrites inputs."""
from glbio import *
import sys
root=Path(__file__).parent
old,out=map(Path,sys.argv[1:]);assert not out.exists() and old.resolve()!=out.resolve()
g=GLB(old);assert g.sha=='e338969416768a14eb00e1559193a5627b8fc72c04910dc7eb23c86d1c686170'
a=np.load(root/'C-weights.npz');i=a['vertices'];g.atr('JOINTS_0')[i]=a['joints'];g.atr('WEIGHTS_0')[i]=a['weights']
j=g.j;skin=j['skins'][0];ib=g.acc(skin['inverseBindMatrices']).copy();ib=np.vstack([ib,np.tile(np.eye(4,dtype='<f4').reshape(1,-1),(14,1))]);offset=(len(g.bin)+3)//4*4;g.bin=bytearray(bytes(g.bin)+b'\0'*(offset-len(g.bin))+ib.astype('<f4').tobytes());idx=len(j['bufferViews']);j['bufferViews'].append({'buffer':0,'byteOffset':offset,'byteLength':ib.nbytes});j['accessors'][skin['inverseBindMatrices']]['bufferView']=idx;j['accessors'][skin['inverseBindMatrices']]['count']=86
for k in range(72,86): ni=len(j['nodes']);j['nodes'].append({'name':f'CZB{k:02d}'});j['nodes'][0]['children'].append(ni);skin['joints'].append(ni)
j['buffers'][0]['byteLength']=len(g.bin);g.save(out);new=hashlib.sha256(out.read_bytes()).hexdigest();assert new=='b3b39bc5f7cb9265827b9a72d014a35e57bb65ed363aa1c28c9e3a6bc1076755';print(new)
