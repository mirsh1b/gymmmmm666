extends RefCounted
## Presentation-only two-point floor support for a real push-up.
## The shoe contact hull and current body link lengths determine the pose.
const Footwear=preload("res://athlete_footwear.gd")
const Mat=preload("res://athlete_modules/visual_mat_support.gd")
const TOE_PITCH:float=-.60
const KNEE_FLEX:float=deg_to_rad(10.)
const KNEE_MIN:float=deg_to_rad(4.)
const KNEE_MAX:float=deg_to_rad(14.)

static func ankle_height(ankle:Vector3,pitch:float,frame:Transform3D,stature:float)->float:
	# Check the actual lower shoe hull against the visible mat/rubber. The
	# same sole data drives the real shoe geometry; pitch is not a height hack.
	var required:float=-INF
	for point:Vector2 in Footwear.CONTACT:
		var rolled:=Vector3(0.,point.y*.001,point.x*.001).rotated(Vector3.RIGHT,pitch)
		for lateral:float in [-.04,0.,.04]:
			var sample:=frame*Vector3(ankle.x+lateral,0.,ankle.z+rolled.z)
			var floor:float=(Mat.top_at(sample)-frame.origin.y)/maxf(stature,.001)
			required=maxf(required,floor-rolled.y)
	return required

static func chain_length(trunk:float,links:Vector2,bend:float)->float:
	return trunk+sqrt(links.x*links.x+links.y*links.y+2.*links.x*links.y*cos(bend))

static func correction(target:Dictionary,frame:Transform3D,stature:float,trunk:float,links:Vector2,authored_shoulder_z:float)->Dictionary:
	var ankles:Array=target.ankles
	for i in 2:
		var a:Vector3=ankles[i]
		a.y=ankle_height(a,TOE_PITCH,frame,stature)
		ankles[i]=a
	var support:Vector3=(Vector3(ankles[0])+Vector3(ankles[1]))*.5
	var shoulder:Vector3=target.shoulder
	# The anatomical chain is almost straight, not an arbitrary 1.35m link.
	# Keep both toes fixed while the shoulder follows the shallow press arc.
	var travel:float=chain_length(trunk,links,KNEE_FLEX)
	var spread:float=chain_length(trunk,links,KNEE_MIN)
	var tuck:float=chain_length(trunk,links,KNEE_MAX)
	var dy:float=shoulder.y-support.y
	var nominal_z:float=support.z-sqrt(maxf(.001,travel*travel-dy*dy))
	# Preserve the actual movement overlay's chest drive/inertia. Only limit
	# it by available leg reach: neither a floating foot nor a completely
	# flattened effort-dependent hip is physically acceptable.
	var effort_shift:float=shoulder.z-authored_shoulder_z
	var straight_z:float=support.z-sqrt(maxf(.001,spread*spread-dy*dy))
	var bent_z:float=support.z-sqrt(maxf(.001,tuck*tuck-dy*dy))
	var corrected_z:float=clampf(nominal_z+effort_shift,straight_z,bent_z)
	var advance:float=corrected_z-shoulder.z
	shoulder.z=corrected_z
	var hip:Vector3=shoulder+(support-shoulder).normalized()*trunk
	target.shoulder=shoulder;target.hip=hip;target.head=Vector3(target.head)+Vector3(0.,0.,advance)
	for i in 2:
		var a:Vector3=ankles[i]
		var socket:=hip+Vector3(a.x,0.,0.)
		# Downward knee plane for the horizontal body; IK maintains lengths.
		target.knees[i]=socket.lerp(a,links.x/(links.x+links.y))+Vector3.DOWN*.030
	target.pitch=[TOE_PITCH,TOE_PITCH]
	return target

static func plant_transition(target:Dictionary,frame:Transform3D,stature:float)->void:
	# During approach and release the blended foot may pass through the
	# mat's rendered top. Lift only a foot whose sole would be below it.
	for i in 2:
		var a:Vector3=target.ankles[i]
		a.y=maxf(a.y,ankle_height(a,float(target.pitch[i]),frame,stature))
		target.ankles[i]=a

# Move the feet to their already-authored final support earlier in the
# visual transition. A C1 time envelope avoids turning a frame-by-frame
# collision correction on/off (which can jerk the ankle by 0.30 m).
static func trial_ankle(base:Vector3,z:float,authored_y:float,pitch:float,frame:Transform3D,stature:float)->Vector3:
	var a:=base;a.z=z;a.y=maxf(authored_y,ankle_height(a,pitch,frame,stature));return a

static func earlier_ankle(hip:Vector3,ankle:Vector3,links:Vector2,pitch:float,frame:Transform3D,stature:float,authored_y:float,contact:float,placement:float)->Vector3:
	# Placement is the host visual curve / shallow E velocity carry.
	# The physical solver remains pure and endpoints stay exact.
	if placement<.000001:return ankle
	# Keep a genuine bend through the moving phase; near straightening
	# amplifies a tiny foot movement into a sharp knee velocity change.
	var min_bend:float=deg_to_rad(lerpf(18.,10.,smoothstep(.65,1.,contact)))
	var max_reach:float=minf(links.x+links.y-.003,sqrt(links.x*links.x+links.y*links.y+2.*links.x*links.y*cos(min_bend)))
	var transverse:float=pow(ankle.x-hip.x,2.)+pow(ankle.y-hip.y,2.)
	var reachable_z:float=hip.z+sqrt(maxf(0.,max_reach*max_reach-transverse))
	var capacity:float=maxf(0.,minf(1.54,reachable_z)-ankle.z)
	var want:float=(links.x+links.y)*.42*placement
	# A differentiable soft minimum removes the sudden deceleration when
	# the earlier placement meets the maximum anatomical reach.
	var width:float=minf(.12,1.5*minf(capacity,want))
	var overlap:float=maxf(0.,1.-absf(capacity-want)/maxf(width,.000001))
	var advance:float=maxf(0.,minf(capacity,want)-width*.25*overlap*overlap)
	var hi:float=ankle.z+advance
	if hi<=ankle.z+.00001:return ankle
	var result:=trial_ankle(ankle,hi,authored_y,pitch,frame,stature)
	if result.distance_to(hip)<=links.x+links.y-.001:return result
	# The real mat trim may change sole elevation by 8 mm. If so, reduce
	# reach smoothly to the same physical surface, never stretch a link.
	var lo:float=ankle.z
	for k in range(8):
		var z:float=(lo+hi)*.5
		var a:=trial_ankle(ankle,z,authored_y,pitch,frame,stature)
		if a.distance_to(hip)>links.x+links.y-.001:hi=z
		else:lo=z
	return trial_ankle(ankle,lo,authored_y,pitch,frame,stature)

static func transported_knee_pole(hip:Vector3,old_ankle:Vector3,ankle:Vector3,pole:Vector3)->Vector3:
	var old_axis:Vector3=(old_ankle-hip).normalized()
	var new_axis:Vector3=(ankle-hip).normalized()
	if old_axis.length_squared()<.95 or new_axis.length_squared()<.95:return pole
	var bend:Vector3=pole-old_axis*pole.dot(old_axis)
	if bend.length_squared()<.000001:return pole
	# Parallel transport the oriented anatomical bend plane; do not flip
	# a knee sideways when the longer foot-placement trajectory changes axis.
	return Quaternion(old_axis,new_axis)*bend
