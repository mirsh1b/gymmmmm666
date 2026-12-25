import json,struct,hashlib,numpy as np
from pathlib import Path
class GLB:
 def __init__(self,path):
  b=Path(path).read_bytes();l=struct.unpack_from('<I',b,12)[0];self.sha=hashlib.sha256(b).hexdigest();self.j=json.loads(b[20:20+l]);self.bin=bytearray(b[28+l:]); self.names=[self.j['nodes'][i]['name'] for i in self.j['skins'][0]['joints']]
 def acc(self,i):
  a=self.j['accessors'][i];v=self.j['bufferViews'][a['bufferView']];ct={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}[a['type']];dt=np.dtype({5126:'<f4',5123:'<u2',5125:'<u4',5121:'u1'}[a['componentType']]);return np.ndarray((a['count'],ct),dtype=dt,buffer=self.bin,offset=v.get('byteOffset',0)+a.get('byteOffset',0),strides=(v.get('byteStride',ct*dt.itemsize),dt.itemsize))
 def surf(self,m=1,i=0):return self.j['meshes'][m]['primitives'][i]
 def atr(self,k,m=1,i=0):return self.acc(self.surf(m,i)['attributes'][k]);
 def save(self,p):
  ss=json.dumps(self.j,ensure_ascii=False,separators=(',',':')).encode('utf-8');ss+=b' '*(-len(ss)%4);bd=bytes(self.bin);bd+=b'\0'*(-len(bd)%4);Path(p).write_bytes(struct.pack('<4sII',b'glTF',2,28+len(ss)+len(bd))+struct.pack('<I4s',len(ss),b'JSON')+ss+struct.pack('<I4s',len(bd),b'BIN\0')+bd)
