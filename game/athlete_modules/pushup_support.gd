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
