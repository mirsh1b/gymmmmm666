extends RefCounted
## Experimental D7-only mat support S3. Physical hand contact and rigid trunk
## pitch around the existing visual hip, then exact two-link arm reach preserving
## original lengths and bend plane. Legs/ankles and gameplay driver untouched.
const Surface=preload("res://athlete_modules/visual_mat_support.gd")
const DIGITS=["Thumb","Index","Middle","Ring","Little"]
const PROFILE=[.08060937,.05366239,.07871137,-.05332796,.13959562,.10110728]
const SUPPORT_OFFSET=-.01775
static func about(v:Vector3,p:Vector3)->Transform3D:
	var a:=v.length()
	var r:=Basis(v/a,a) if a>.000001 else Basis.IDENTITY
	return Transform3D(r,p-r*p)
static func mirror_transform(t:Transform3D,m:Basis)->Transform3D:
	return Transform3D(m*t.basis*m,m*t.origin)
static func apply(targets:Array,rig:Skeleton3D,actor,hips:Vector3)->Dictionary:
	var changed:Dictionary={}
	if not is_instance_valid(actor):return changed
	var switching_from_pushup:bool=actor.switch_ex==1 and actor.motion_mode in [14,15,16] and not actor.switch_source.is_empty()
	var switching_to_pushup:bool=actor.motion_mode==1 and actor.switch_ex in [14,15,16] and not actor.switch_source.is_empty()
	if not switching_from_pushup and not switching_to_pushup and (actor.motion_mode!=1 or actor.last_visual_kind!=1 or not actor.switch_source.is_empty()):return changed
	var blend:=smoothstep(.68,.985,float(actor.last_mount))
	# Keep the already planted D7 support through a floor-only selection;
	# relinquish it continuously as the new authored palm target takes over.
	var mix:=smoothstep(0.,1.,actor.switch_time/.32)
	if switching_from_pushup:blend*=clampf(1.-mix+.18*sin(PI*mix),0.,1.)
	elif switching_to_pushup:blend*=mix
	if blend<.000001:return changed
	var stature:float=actor.stature_scale
	var original:Array=targets.duplicate()
	var normal:Vector3=actor.global_basis.orthonormalized().transposed()*Vector3.UP
	# The old game had no raised support when calculating the upper body.
	# Only the raised native mat triggers this coordinated correction; keep
	# ordinary level rubber and other exercises exact.
	var rises:Array[float]=[];var shoulder_center:=Vector3.ZERO
	for side in 2:
		var label:="L" if side==0 else "R"
		var wrist_id:=rig.find_bone("Hand."+label)
		var floor_y:=Surface.top_at(actor.to_global(original[wrist_id].origin))
		if floor_y<.025:return changed
		rises.append(((floor_y-actor.global_position.y)/maxf(stature,.001)+SUPPORT_OFFSET)*blend)
		shoulder_center+=original[rig.find_bone("UpperArm."+label)].origin*.5
	var rise:float=(rises[0]+rises[1])*.5
	# One rigid torso rotation about the already chosen visual hip. Preserve
	# every torso/chest/head/clavicle distance and shoulder attachment. The
	# hip, knee and ankle targets are *not* recalculated or moved.
	var rvec:Vector3=shoulder_center-hips
	var span:float=rvec.length();var axis:Vector3=rvec.cross(normal)
	if span<.10 or axis.length_squared()<.0001:return {-1:999.}
	var old_vertical:float=rvec.dot(normal)
	var angle:float=asin(clampf((old_vertical+rise)/span,-.999,.999))-asin(clampf(old_vertical/span,-.999,.999))
	if absf(angle)>.20:return {-1:999.}
	var trunk:=about(axis.normalized()*angle,hips)
	for name in ["Pelvis","Spine","Chest","Neck","Head","Clavicle.L","Clavicle.R"]:
		var id:=rig.find_bone(name);var t:Transform3D=trunk*original[id]
		changed[id]=t.origin.distance_to(original[id].origin);targets[id]=t
	for side in 2:
		var label:="L" if side==0 else "R"
		var m:=Basis(Vector3.LEFT,Vector3.UP,Vector3.BACK) if side==1 else Basis.IDENTITY
		var id:=rig.find_bone("Hand."+label)
		var old:Transform3D=original[id]
		var wrist:=m*old.origin
		var r:=about(Vector3(PROFILE[0],0.,PROFILE[1])*blend,wrist)
		r.origin+=(m*normal)*rises[side]
		for finger in 5:
			var p:=rig.find_bone(DIGITS[finger]+"_01."+label)
			var q:=rig.find_bone(DIGITS[finger]+"_02."+label)
			var j:=4 if finger==0 else 2
			var a:=about(Vector3.RIGHT*float(PROFILE[j])*blend,m*original[p].origin)
			var b:=about(Vector3.RIGHT*float(PROFILE[j+1])*blend,m*original[q].origin)
			var pa:Transform3D=mirror_transform(r*a,m)*original[p]
			var qb:Transform3D=mirror_transform(r*a*b,m)*original[q]
			changed[p]=pa.origin.distance_to(original[p].origin);targets[p]=pa
			changed[q]=qb.origin.distance_to(original[q].origin);targets[q]=qb
		var actual:Transform3D=mirror_transform(r,m)*old
		changed[id]=actual.origin.distance_to(old.origin);targets[id]=actual
		# Retarget shoulder/elbow to the actual visual wrist while keeping the
		# original upper/forearm lengths and coherent elbow pole. Source
		# arm bind frames remain anatomically rolled; no independent twist.
		var upper_id:=rig.find_bone("UpperArm."+label)
		var fore_id:=rig.find_bone("Forearm."+label)
		var old_upper:Transform3D=original[upper_id];var old_fore:Transform3D=original[fore_id]
		var upper_len:float=old_upper.origin.distance_to(old_fore.origin)
		var fore_len:float=old_fore.origin.distance_to(old.origin)
		var upper:Transform3D=trunk*old_upper;var fore:Transform3D=trunk*old_fore
		var shoulder:Vector3=upper.origin
		var delta:=actual.origin-shoulder;var distance:=delta.length()
		if distance>upper_len+fore_len-.00001 or distance<absf(upper_len-fore_len)+.00001:return {-1:999.}
		var reach_axis:=delta/distance
		var pole:=fore.origin-shoulder-reach_axis*(fore.origin-shoulder).dot(reach_axis)
		if pole.length_squared()<.000001:return {-1:999.}
		pole=pole.normalized()
		var along:float=(upper_len*upper_len-fore_len*fore_len+distance*distance)/(2.*distance)
		var bend:float=sqrt(maxf(0.,upper_len*upper_len-along*along))
		var elbow:Vector3=shoulder+reach_axis*along+pole*bend
		var old_u:Vector3=fore.origin-shoulder;var new_u:=elbow-shoulder
		var old_f:Vector3=(trunk*old.origin)-fore.origin;var new_f:=actual.origin-elbow
		upper.basis=Basis(Quaternion(old_u.normalized(),new_u.normalized()))*upper.basis
		fore.origin=elbow;fore.basis=Basis(Quaternion(old_f.normalized(),new_f.normalized()))*fore.basis
		# Each arm segment length is preserved geometrically, not merely a
		# relaxed numerical acceptance threshold.
		if absf(new_u.length()-upper_len)>.00005 or absf(new_f.length()-fore_len)>.00005:return {-1:999.}
		changed[upper_id]=upper.origin.distance_to(old_upper.origin);targets[upper_id]=upper
		changed[fore_id]=fore.origin.distance_to(old_fore.origin);targets[fore_id]=fore
	return changed
