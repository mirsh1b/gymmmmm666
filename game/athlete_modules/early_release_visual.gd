extends RefCounted
## Actor-local presentation only. The scorer legitimately clears effort on E.
## No scheduler, input, time, reservation, profile, or save writes.
const Motion=preload("res://special_apparatus_motion.gd")
const Layout=preload("res://station_layout.gd")
var kind:=-1
var previous:=0.0
var shown:=0.0
var active:=false
var progress:=0.0
var start_phase:=0.0
var last_frame:=Transform3D.IDENTITY
var old_pose:Dictionary={}
var centers:Array[Transform3D]=[]
var anchors:Array[Vector3]=[]
var idle_origin:=Vector3.ZERO
var idle_basis:=Basis.IDENTITY

func sample(actor:Node3D,ex:int,raw:float,contact:float,dt:float,same:bool,pose:Dictionary,gear:Node3D)->float:
	if ex!=0 and ex!=1 and (ex<28 or ex>33):
		if kind!=-1:
			kind=-1;active=false;old_pose={};centers.clear();anchors.clear();previous=0.
		return raw
	if not same or ex!=kind or dt<=0.0 or contact>previous+.000001:
		active=false;old_pose={};centers.clear();anchors.clear()
	if same and ex==kind and dt>0.0 and contact<previous-.000001 and previous>=.99999 and not pose.is_empty():
		start_phase=shown;old_pose=pose.duplicate(true);active=true
		centers.clear();anchors.clear()
		if ex>=28 and is_instance_valid(gear) and gear.is_visible_in_tree() and gear.active_ex==ex:
			# The body root has already taken its first step away. Reconstruct the
			# previous ring frame using the last actually shown root, not today's.
			var rewind:=last_frame*actor.global_transform.affine_inverse()
			for i in 2:
				centers.append(rewind*gear.ring[i].global_transform)
				var strap:Transform3D=rewind*gear.straps[i].global_transform
				anchors.append(strap.origin+strap.basis.y*.5)
			idle_origin=last_frame.origin;idle_basis=last_frame.basis.orthonormalized()
			var sid:=Layout.nearest(idle_origin,28)
			if sid>=0 and Layout.center(sid).distance_to(idle_origin)<.12:
				idle_origin=Layout.center(sid);idle_basis=Basis.IDENTITY
	if contact>=.99999:
		last_frame=actor.global_transform;shown=raw
	if active:progress=clampf(.5+sin(asin(clampf(1.-2.*contact,-1.,1.))/3.),0.,1.)
	kind=ex;previous=contact
	# Preserve the existing static support return: it is not a dynamic rep.
	if not active or ex==33:return raw
	return lerpf(start_phase,raw,smoothstep(.04,.82,progress))

func ring_frame(i:int)->Transform3D:
	var side:float=-1. if i==0 else 1.
	var dst:=Transform3D(idle_basis*Basis(Vector3.RIGHT,PI*.5),idle_origin+idle_basis*Vector3(side*Motion.RING_HALF,Motion.RING_Y,0.))
	var s:=smoothstep(.0,.65,progress)
	var rot:=centers[i].basis.orthonormalized().slerp(dst.basis,s)
	return Transform3D(rot,centers[i].origin.lerp(dst.origin,s))

func targets(actor:Node3D,dst:Dictionary)->Dictionary:
	if not active or old_pose.is_empty():return dst
	# The exact pre-E pose includes effort overlay, last stabilizing movement
	# and the current pose of a hand. Fade it into the authored release.
	var w:=smoothstep(0.,.20,progress)
	var out:=dst.duplicate()
	for k in ["hip","shoulder","head"]:
		out[k]=Vector3(old_pose[k]).lerp(dst[k],w)
	for k in ["hands","knees","ankles"]:
		out[k]=[Vector3(old_pose[k][0]).lerp(dst[k][0],w),Vector3(old_pose[k][1]).lerp(dst[k][1],w)]
	if centers.size()==2:
		var release:=smoothstep(.09,.45,progress)
		for i in 2:
			var grip:=actor.to_local(ring_frame(i).origin-idle_basis.y*Motion.RING_R)
			out.hands[i]=grip.lerp(out.hands[i],release)
			# As the torso drops across the former wrist plane, the elbow
			# must fold outwards rather than reverse through the shoulder.
			var arc:=sin(PI*smoothstep(.15,.83,progress))
			var side:float=-1. if i==0 else 1.
			out.hands[i]+=Vector3(side*.13,0.,-.16)*(arc/maxf(.1,actor.stature_scale))
	return out

func draw_rings(gear:Node3D)->bool:
	if not active or not is_instance_valid(gear) or centers.size()!=2 or previous<=.000001:return false
	gear.show()
	for i in 2:
		var ring:=ring_frame(i)
		gear.ring[i].global_transform=ring
		var dest:=idle_origin+idle_basis*Vector3((-1. if i==0 else 1.)*Motion.RING_TOP_X,Motion.RING_TOP_Y,0.)
		var top:=anchors[i].lerp(dest,smoothstep(0.,.65,progress))
		var attach:=ring.origin+idle_basis.y*Motion.RING_R
		var axis:=top-attach
		gear.straps[i].global_transform=Transform3D(Basis(Quaternion(Vector3.UP,axis.normalized())).scaled_local(Vector3(1.,axis.length(),1.)),(top+attach)*.5)
	return true
