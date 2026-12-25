extends Skeleton3D
## Visual palette only. The existing 44 gameplay joints remain the sole driver.
## Each two-bone transition is sampled on a normalized dual-quaternion arc;
## ordinary GPU weights interpolate neighbouring samples, never opposite axis frames.
const PAIRS=[Vector2i(2,3),Vector2i(8,9),Vector2i(5,6),Vector2i(11,12),Vector2i(0,2),Vector2i(0,8),Vector2i(3,4),Vector2i(9,10)]
const DIVISIONS:=8
const COUNT:=44+8*(DIVISIONS-1)
var canonical_inverse:Array[Transform3D]=[]
var old_relative:Array[Quaternion]=[]
var wrist_sample:Array[Quaternion]=[]
var joint_mid:Array[Quaternion]=[]
var previous_endpoint:Array[Quaternion]=[]
var have_mid:=false
var visuals:Array[Transform3D]=[]

func configure(driver:Skeleton3D,asset:Skin)->void:
 name="CZVolumePalette"
 canonical_inverse.resize(44);visuals.resize(44)
 for i in COUNT:
  add_bone("CZB%02d"%i)
  var t:=driver.get_bone_rest(i) if i<44 else Transform3D.IDENTITY
  set_bone_rest(i,t);set_bone_pose(i,t)
 for k in asset.get_bind_count():
  var label:=String(asset.get_bind_name(k))
  var i:=int(label.substr(3))
  if i<44:canonical_inverse[i]=asset.get_bind_pose(k)
 old_relative.resize(PAIRS.size());old_relative.fill(Quaternion.IDENTITY)
 wrist_sample.resize(14);wrist_sample.fill(Quaternion.IDENTITY)
 joint_mid.resize(4);joint_mid.fill(Quaternion.IDENTITY)
 previous_endpoint.resize(4);previous_endpoint.fill(Quaternion.IDENTITY)
 update_from_rig(driver,0.)

func update_from_rig(driver:Skeleton3D,pose_dt:float=1./60.)->void:
 for i in 44:
  var live:=driver.get_bone_pose(i)
  set_bone_pose(i,live)
  visuals[i]=live*canonical_inverse[i]
 for pair_i in PAIRS.size():
  var ij:Vector2i=PAIRS[pair_i]
  var a:=visuals[ij.x];var b:=visuals[ij.y]
  var ar:=a.basis.orthonormalized().get_rotation_quaternion()
  var br:=b.basis.orthonormalized().get_rotation_quaternion()
  # Follow the same rotation hemisphere across frames even when the authored
  # roll crosses 180 degrees. A raw positive-dot rule can flip a whole elbow.
  if (ar.inverse()*br).dot(old_relative[pair_i])<0.:br=-br
  old_relative[pair_i]=ar.inverse()*br
  if pair_i>=6:
   # One transported middle frame for the whole wrist. Independent filtering
   # of seven frames can bend neighbouring wedges in opposite directions.
   var wi:=pair_i-6
   var rel:=ar.inverse()*br
   # Binary subdivision keeps the quarter and eighth samples coherent when
   # the palm crosses 180 degrees relative to the moving centre sample.
   var qnew:Array[Quaternion]=[];qnew.resize(9)
   qnew[0]=Quaternion.IDENTITY;qnew[8]=rel
   var before:Array[Quaternion]=[];before.resize(9)
   before[0]=Quaternion.IDENTITY;before[8]=previous_endpoint[wi]
   for k in range(1,8):before[k]=wrist_sample[wi*7+k-1]
   for stride in [4,2,1]:
    for k in range(stride,8,2*stride):
     var lo:int=k-stride;var hi:int=k+stride
     var want:=qnew[lo].slerp(qnew[hi],.5)
     if have_mid:
      var fast:=.5*(before[lo].angle_to(qnew[lo])+before[hi].angle_to(qnew[hi]))
      var cap:=deg_to_rad(320.)*minf(maxf(pose_dt,0.),.1)+fast
      var dist:=before[k].angle_to(want)
      if dist>cap and dist>.00001:want=before[k].slerp(want,cap/dist)
     qnew[k]=want;wrist_sample[wi*7+k-1]=want
   previous_endpoint[wi]=rel
   var pivot:=canonical_inverse[ij.y].affine_inverse().origin
   var pa:=a*pivot;var pb:=b*pivot
   for k in range(1,DIVISIONS):
    var u:=float(k)/DIVISIONS
    var q:=qnew[k]
    var basis:=Basis(ar*q)
    set_bone_pose(44+pair_i*7+k-1,Transform3D(basis,pa.lerp(pb,u)-basis*pivot))
   continue
  if pair_i < 2:
   # One transported middle frame for the whole wrist. Independent filtering
   # of seven frames can bend neighbouring wedges in opposite directions.
   var wi:=2+pair_i
   var rel:=ar.inverse()*br
   var mid:=Quaternion.IDENTITY.slerp(rel,.5)
   if have_mid:
    var max_step:=deg_to_rad(320.)*minf(maxf(pose_dt,0.),.1)+.5*previous_endpoint[wi].angle_to(rel)
    var delta:=joint_mid[wi].angle_to(mid)
    if delta>max_step and delta>.00001:mid=joint_mid[wi].slerp(mid,max_step/delta)
   joint_mid[wi]=mid;previous_endpoint[wi]=rel
   var pivot:=canonical_inverse[ij.y].affine_inverse().origin
   var pa:=a*pivot;var pb:=b*pivot
   var upper:=Vector3.ZERO;var lower:=Vector3.ZERO;var flex:=0.
   if pair_i<2:
    var wrist:=4 if pair_i==0 else 10
    upper=(a.basis*(pivot-canonical_inverse[ij.x].affine_inverse().origin)).normalized()
    lower=(b.basis*(canonical_inverse[wrist].affine_inverse().origin-pivot)).normalized()
    flex=smoothstep(deg_to_rad(50.),deg_to_rad(115.),upper.angle_to(lower))
    # Extra inside clearance is for flex with axial rotation. In a straight
    # floor push, pushing the inner crease outward can itself pinch the skin.
    var limb_axis:Vector3=(canonical_inverse[wrist].affine_inverse().origin-pivot).normalized()
    var torsion:=2.*atan2(absf(Vector3(rel.x,rel.y,rel.z).dot(limb_axis)),absf(rel.w))
    flex*=smoothstep(deg_to_rad(15.),deg_to_rad(40.),torsion)
   for k in range(1,DIVISIONS):
    var u:=float(k)/DIVISIONS
    var q:=Quaternion.IDENTITY.slerp(mid,2.*u) if u<=.5 else mid.slerp(rel,2.*u-1.)
    var basis:=Basis(ar*q)
    var point:=pa.lerp(pb,u)
    if pair_i<2 and flex>0.:
     # A folded elbow otherwise collapses connected skin on either side of the
     # joint onto one point. Move adjacent rings longitudinally, not the hand.
     point+=upper.lerp(lower,u).normalized()*(.015*sin(PI*u)*(2.*u-1.)*flex)
    set_bone_pose(44+pair_i*7+k-1,Transform3D(basis,point-basis*pivot))
   continue
  if pair_i in [4,5]:
   # Interpolate around the bind joint itself. A dual-quaternion screw midpoint
   # can go arbitrarily far away on a temporally continued almost-full turn.
   # At the pivot every intermediate must remain between the two real joints.
   var pivot:=canonical_inverse[ij.y].affine_inverse().origin
   var pa:=a*pivot
   var pb:=b*pivot
   var rel:=ar.inverse()*br
   # Elevation and axial roll are different movements. Lerp the true shoulder
   # shaft direction separately so crossing +180/-180 deg of roll cannot flip
   # every intermediate deltoid transform to the opposite arc in one tick.
   var elbow_index:=3 if ij.y==2 else 9
   var shaft:Vector3=(canonical_inverse[elbow_index].affine_inverse().origin-pivot).normalized()
   var axial:=Vector3(rel.x,rel.y,rel.z).dot(shaft)
   var roll:=Quaternion(shaft.x*axial,shaft.y*axial,shaft.z*axial,rel.w)
   if roll.length_squared()<.000001:roll=Quaternion.IDENTITY
   else:roll=roll.normalized()
   var swing:=rel*roll.inverse()
   if swing.w<0.:swing=-swing
   var sn:=2.*roll.w*Vector3(roll.x,roll.y,roll.z).dot(shaft)
   var cs:=2.*roll.w*roll.w-1.
   for k in range(1,DIVISIONS):
    var u:=float(k)/DIVISIONS
    # Roll is periodic. Interpolating on its unit circle is continuous even
    # at +/-pi. None of the seven visual support samples sits at its pole.
    var ru:=u*.78 if u<=.5 else .61+(u-.5)*.78
    var phi:=atan2(ru*sn,1.-ru+ru*cs)
    var basis:=Basis(ar*Quaternion.IDENTITY.slerp(swing,u)*Quaternion(shaft,phi))
    set_bone_pose(44+pair_i*(DIVISIONS-1)+k-1,Transform3D(basis,pa.lerp(pb,u)-basis*pivot))
   continue
  var ad:=Quaternion(a.origin.x,a.origin.y,a.origin.z,0.)*ar*.5
  var bd:=Quaternion(b.origin.x,b.origin.y,b.origin.z,0.)*br*.5
  for k in range(1,DIVISIONS):
   var u:=float(k)/DIVISIONS
   var real:=ar*(1.-u)+br*u
   var n:=real.length()
   if n<.0001:
    # Only a full turn away; avoid a singularity rather than introducing NaN.
    real=ar;br=ar;n=1.
   real=real/n
   var dual:=(ad*(1.-u)+bd*u)/n
   var t:=dual*real.inverse()*2.
   var offset:=Vector3(t.x,t.y,t.z)
   set_bone_pose(44+pair_i*(DIVISIONS-1)+k-1,Transform3D(Basis(real),offset))
 have_mid=true
