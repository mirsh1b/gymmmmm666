import numpy as np
from scipy.spatial.transform import Rotation
def clips(writer,nodes,world):
 names={q['name']:i for i,q in enumerate(nodes)};times=np.array([0.,.26,.60,.95,1.3,1.65,2.0,2.35,2.60])
 # These two optional demonstration clips are not game mechanics. Keep the wrists free
 # of face/torso and use the exact licensed rest frame, including the fingers.
 out=[]
 for label in ('AthleteIdle','ArmCurlCheck'):
  sam=[];channels=[];it=writer.acc(times,'SCALAR',bounds=True)
  def add(bone,rotations):
   i=names[bone];W=Rotation.from_matrix(world[i][:3,:3]);P=Rotation.from_quat(nodes[i]['rotation'])
   qs=[]
   for angles in rotations:
    G=Rotation.from_euler('xyz',angles,degrees=True);q=(P*W.inv()*G*W).as_quat()
    if qs and np.dot(q,qs[-1])<0:q=-q
    qs.append(q)
   ot=writer.acc(np.asarray(qs),'VEC4');sam.append({'input':it,'output':ot,'interpolation':'LINEAR'});channels.append({'sampler':len(sam)-1,'target':{'node':i,'path':'rotation'}})
  u=times/times[-1];wave=(1.-np.cos(2*np.pi*u))*.5
  for side,sg in [('L',1),('R',-1)]:
   add('upperarm01.'+side,[(-1.5-2.5*d,0.,sg*((-27.5 if label=='AthleteIdle' else -18.)+1.2*d)) for d in wave])
   add('lowerarm01.'+side,[((-12. if label=='ArmCurlCheck' else -4.)-(70. if label=='ArmCurlCheck' else 1.4)*d,sg*3.,sg*.8) for d in wave])
   add('wrist.'+side,[(2.0+(4.0 if label=='ArmCurlCheck' else .5)*d,0.,sg*1.3) for d in wave])
  add('spine02',[(.35*d,0.,0.) for d in wave]);add('head',[(-.5+.65*d,1.1-.6*d,0.) for d in wave])
  out.append({'name':label,'samplers':sam,'channels':channels})
 return out
