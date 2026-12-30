extends RefCounted
## D7-only authored wrist/finger presentation for fixed neutral/pronated
## pull-up bars only; parallel dips and rings retain #771. The old 44-driver wrist stays at its
## exact location. Each 10-joint finger chain follows the rigid wrist
## turn; only thumb/little receive small additional existing hinge motion.
## Runtime geometry, contact targets, credited effort and weights are untouched.
const DIGITS=["Thumb","Index","Middle","Ring","Little"]
static func blend_profile(cm:float,novice:Vector3,average:Vector3,tall:Vector3)->Vector3:
 return novice.lerp(average,clampf((cm-167.)/11.,0.,1.)) if cm<178. else average.lerp(tall,clampf((cm-178.)/17.,0.,1.))
static func rigid_turn(turn:Basis,pivot:Vector3)->Transform3D:
 return Transform3D(turn,pivot-turn*pivot)
static func hinge_axis(driver,control:int,finger:int,wrist_turn:Basis)->Vector3:
 var pose:Basis=driver.rig.get_bone_global_pose(control).basis.orthonormalized()
 var rest:Basis=driver.rig.get_bone_rest(control).basis.orthonormalized()
 return (wrist_turn*(pose*rest.transposed()*driver.finger_axes[finger])).normalized()
static func flex_digit(targets:Array,rig:Skeleton3D,driver,changed:Dictionary,original:Array,wrist_turn:Basis,side:int,digit:int,angles:Vector3,weight:float)->void:
 var label:String=["L","R"][side]
 var p:=rig.find_bone(DIGITS[digit]+"_01."+label)
 var q:=rig.find_bone(DIGITS[digit]+"_02."+label)
 var base:Vector3=targets[p].origin;var distal:Vector3=targets[q].origin
 var finger:=side*15+digit*3;var control:=14+finger
 var a:=hinge_axis(driver,control,finger,wrist_turn)
 var b:=hinge_axis(driver,control+1,finger+1,wrist_turn)
 var spread:=a.cross((distal-base).normalized()).normalized()*(1. if side==0 else -1.)
 var rad:=PI/180.*weight
 # The small extra finger motion follows its existing anatomical hinge.
 # No sideways abduction or reverse curling is applied in production.
 var r1:=rigid_turn(Basis(spread,angles.z*rad)*Basis(a,angles.x*rad),base)
 var r2:=rigid_turn(Basis(b,angles.y*rad),distal)
 var old_p:Transform3D=original[p];var old_q:Transform3D=original[q]
 targets[p]=r1*targets[p];targets[q]=r1*r2*targets[q]
 changed[p]=old_p.origin.distance_to(targets[p].origin);changed[q]=old_q.origin.distance_to(targets[q].origin)
static func apply(targets:Array,rig:Skeleton3D,driver,cm:float,ex:int,grip:int,contact:float)->Dictionary:
 var changed:Dictionary={}
 if ex!=0 or grip not in [0,1]:return changed
 var weight:=smoothstep(.72,.985,contact)
 if weight<.000001:return changed
 # The same normalized wrist presentation changes smoothly with stature.
 # Fit measured actual D7 palm positions against the unmodified cylinders.
 var novice:=Vector3(21.,-28.,12.5)
 var average:=Vector3(19.3,-28.,14.7)
 var tall:=Vector3(16.9,-28.,16.)
 var v:Vector3=blend_profile(cm,novice,average,tall)
 var original:Array=targets.duplicate()
 v*=PI/180.*weight
 for i in 2:
  var label:String=["L","R"][i]
  # Mirror the axial vector so anatomical left/right poses are symmetric.
  var axis:Vector3=v if i==0 else Vector3(v.x,-v.y,-v.z)
  var hand_id:=rig.find_bone("Hand."+label)
  var wrist:Vector3=targets[hand_id].origin
  var turn:=Basis(axis.normalized(),axis.length())
  var correction:=Transform3D(turn,wrist-turn*wrist)
  var limbs:Array[int]=[hand_id]
  for digit in DIGITS:
   for seg in ["_01.","_02."]:limbs.append(rig.find_bone(digit+seg+label))
  for id in limbs:
   var old:Transform3D=targets[id]
   var t:Transform3D=correction*old
   changed[id]=old.origin.distance_to(t.origin)
   targets[id]=t
  flex_digit(targets,rig,driver,changed,original,turn,i,0,Vector3(-7.46,-3.37,0.),weight)
  flex_digit(targets,rig,driver,changed,original,turn,i,4,Vector3(-5.53,-3.68,0.),weight)
 return changed
