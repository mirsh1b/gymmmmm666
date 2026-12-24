extends Skeleton3D
## Visual palette only. The existing 44 gameplay joints remain the sole driver.
## Each two-bone transition is sampled on a normalized dual-quaternion arc;
## ordinary GPU weights interpolate neighbouring samples, never opposite axis frames.
const PAIRS=[Vector2i(2,3),Vector2i(8,9),Vector2i(5,6),Vector2i(11,12)]
const DIVISIONS:=8
const COUNT:=44+4*(DIVISIONS-1)
var canonical_inverse:Array[Transform3D]=[]
var old_relative:Array[Quaternion]=[]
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
 update_from_rig(driver)

func update_from_rig(driver:Skeleton3D)->void:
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
   set_bone_pose(44+pair_i*(DIVISIONS-1)+k-1,Transform3D(Basis(real),Vector3(t.x,t.y,t.z)))
