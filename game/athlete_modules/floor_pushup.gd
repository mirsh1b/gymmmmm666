extends RefCounted
## Mat choreography. Contact changes have an order: both soles, one rear knee,
## both palms, then the second foot. Reverse the same path to stand back up.
const Path=preload("res://athlete_modules/mount_targets.gd")
const ENTRY_SECONDS:=1.40
const EXIT_SECONDS:=1.40
const TOE_PITCH:=-.96

# Fit a straight torso/leg chain to the planted toes and cap the upper end
# at the actual arm reach. With different grips and builds a single fixed
# shoulder path makes the corrective arm IK move the pelvis and bend knees.
static func finish(a:Node3D,target:Dictionary,mount:float,lift:float)->void:
	target.pitch=[TOE_PITCH,TOE_PITCH]
	var soles:Vector3=(Vector3(target.ankles[0])+Vector3(target.ankles[1]))*.5
	var sh:Vector3=target.shoulder
	var old:=sh
	var m=a.anatomical_model
	var have:bool=is_instance_valid(m) and m.loaded
	var torso:float=m.bone_length(0) if have else .475486
	var total:float=torso+(m.bone_length(5)+m.bone_length(6) if have else .882)-.003
	var arms:float=m.bone_length(2)+m.bone_length(3)-.003 if have else .525
	var width:float=absf(m.rest_a[2].x) if have else .192
	var palm:float=m.bone_length(4)*.52 if have else .079
	var ground:bool=mount>=.999 and a.ground_motion.resolve_surfaces(a)
	var wrists:Array[Vector3]=[]
	for i in 2:
		var h:Vector3=target.hands[i]
		if ground:
			var world:Vector3=a.to_global(h)
			var surface:float=a.ground_motion.surfaces.height_at(world)
			h.y+=(surface+.004-world.y)/maxf(.1,a.global_basis.y.length())+lift
		wrists.append(h-Vector3(0,-.26,-.97).normalized()*palm)
	for iteration in 3:
		sh.z=soles.z-sqrt(maxf(.01,total*total-pow(sh.y-soles.y,2.0)))
		for w:Vector3 in wrists:
			var cap:=w.y+sqrt(maxf(.0,arms*arms-pow(absf(w.x)-width,2.)-pow(w.z-sh.z,2.)))
			sh.y=minf(sh.y,cap)
	sh.z=soles.z-sqrt(maxf(.01,total*total-pow(sh.y-soles.y,2.0)))
	target.shoulder=sh;target.head=Vector3(target.head)+sh-old
	target.hip=sh+(soles-sh).normalized()*torso
	for i in 2:target.knees[i]=Vector3(target.hip).lerp(Vector3(target.ankles[i]),.5)+Vector3(-.056 if i==0 else .056,-.01,0.)

# Entering from standing changes shoe pitch and leg bend together. A linearly
# interpolated ankle can otherwise put the back of the shoe through the mat.
static func support_entry(a:Node3D,target:Dictionary,progress:float)->void:
	var actual:bool=a.ground_motion.resolve_surfaces(a)
	var unit:=maxf(.1,a.global_basis.y.length())
	for i in 2:
		var ankle:Vector3=target.ankles[i];var pitch:float=target.pitch[i]
		var floor_y:=0.0
		if actual:floor_y=(a.ground_motion.surfaces.height_at(a.to_global(ankle))-a.global_position.y)/unit
		var required:float=-INF
		for sole:Vector2 in a.SOLE_PROFILE:required=maxf(required,sole.x*sin(pitch)-sole.y*cos(pitch))
		ankle.y=maxf(ankle.y,floor_y+required+.002);target.ankles[i]=ankle
	var g:Dictionary=target.get("gait",{})
	g["mat_knee_height"]=.059;g["mat_transfer"]=progress;target.gait=g

# The knee solution lies on the circle shared by the two rigid leg segments.
# Rotate only its bend plane to the closest above-mat solution; do not move
# the ankle, stretch bones, or suddenly pick the opposite bend direction.
static func supported_knee(hip:Vector3,knee:Vector3,ankle:Vector3,height:float,side:float)->Vector3:
	if knee.y>=height:return knee
	var axis:Vector3=(ankle-hip).normalized()
	var center:Vector3=hip+axis*(knee-hip).dot(axis)
	var d:=knee-center;var radius:=d.length()
	var lift:=Vector3.UP-axis*axis.y;var leverage:=lift.length()
	if radius<.00001 or leverage<.0001:return knee
	lift/=leverage
	var tangent:=axis.cross(lift).normalized()
	var lateral:=d.dot(tangent)
	var sgn:=signf(lateral) if absf(lateral)>.0001 else (1.0 if tangent.x*side>=0. else -1.0)
	var c:=clampf((height-center.y)/(radius*leverage),-1.,1.)
	return center+radius*(lift*c+tangent*(sgn*sqrt(maxf(0.,1.-c*c))))

static func entry(from:Dictionary,to:Dictionary,blend:float,unit:float)->Dictionary:
	# Session provides an eased blend. Unwrap it once so the planted-hand
	# interval actually occupies its allotted wall-clock time at mid-entry.
	var p:=.5-sin(asin(clampf(1.-2.*blend,-1.,1.))/3.)
	if p<=.00001:return from.duplicate(true)
	if p>=.99999:return to
	var crouch:=from.duplicate(true)
	crouch.hip=Vector3(0,.60,.21);crouch.shoulder=Vector3(0,.96,-.095);crouch.head=Vector3(0,1.15,-.205)
	var kneel:=crouch.duplicate(true)
	kneel.hip=Vector3(0,.41,.42);kneel.shoulder=Vector3(0,.71,.05);kneel.head=Vector3(0,.86,-.12)
	var supported:=kneel.duplicate(true)
	supported.hip=Vector3(0,.44,.61);supported.shoulder=Vector3(0,.555,.15);supported.head=Vector3(0,.62,-.09)
	var high:=to.duplicate(true)
	var soles:Vector3=(Vector3(to.ankles[0])+Vector3(to.ankles[1]))*.5
	var span:=Vector3(to.shoulder).distance_to(soles)
	var y:=.52
	high.shoulder=Vector3(0,y,soles.z-sqrt(maxf(.01,span*span-pow(y-soles.y,2.0))))
	high.hip=Vector3(high.shoulder)+(soles-Vector3(high.shoulder)).normalized()*.475486
	high.head=Vector3(high.shoulder)+Vector3(0,.09,-.22)
	for i in 2:
		var sign_x:=signf(Vector3(to.ankles[i]).x)
		var ky:=.47 if i==0 else .44
		crouch.knees[i]=Vector3(sign_x*.118,ky,-.18)
		crouch.hands[i]=Vector3(sign_x*.25,.49,-.13)
		kneel.knees[i]=Vector3(sign_x*.115,.105,.28) if i==0 else Vector3(sign_x*.12,.34,-.13)
		kneel.ankles[i]=Vector3(sign_x*.113,.175,.65) if i==0 else from.ankles[i]
		kneel.pitch[i]=TOE_PITCH*.78 if i==0 else 0.
		kneel.hands[i]=Vector3(sign_x*absf(Vector3(to.hands[i]).x),.215,Vector3(to.hands[i]).z)
		supported.knees[i]=Vector3(sign_x*.115,.085,.51) if i==0 else Vector3(sign_x*.12,.18,.10)
		supported.ankles[i]=Vector3(sign_x*.113,.182,.88) if i==0 else Vector3(sign_x*.113,.15,.37)
		supported.pitch[i]=TOE_PITCH*.88 if i==0 else TOE_PITCH*.55
		var pad:Vector3=to.hands[i];pad.y=.004/maxf(unit,.1)
		supported.hands[i]=pad;high.hands[i]=pad
		high.knees[i]=Vector3(high.hip).lerp(Vector3(to.ankles[i]),.5)+Vector3(sign_x*.056,-.01,0)
	# The supplied mount blend is already eased by the gameplay clock.
	if p<=.16:return Path.blend_targets(from,crouch,smoothstep(.0,.16,p))
	if p<=.38:return Path.blend_targets(crouch,kneel,smoothstep(.16,.38,p))
	if p<=.52:return Path.blend_targets(kneel,supported,smoothstep(.38,.52,p))
	if p<=.87:
		var u:float=clampf((p-.52)/.35,0.,1.)
		var moved:=Path.blend_targets(supported,high,smoothstep(0.,1.,u))
		# Swing each toe separately after the palms carry body weight. At
		# least one rear foot reaches the floor before the other one leaves.
		for i in 2:
			var step:=smoothstep(.0,.70,u) if i==0 else smoothstep(.22,1.,u)
			moved.ankles[i]=Vector3(supported.ankles[i]).lerp(Vector3(high.ankles[i]),step)+Vector3.UP*(.05*sin(PI*step))
			moved.pitch[i]=lerpf(float(supported.pitch[i]),float(high.pitch[i]),step)
		return moved
	var result:=Path.blend_targets(high,to,smoothstep(.87,1.,p))
	for i in 2:result.hands[i]=high.hands[i]
	return result
