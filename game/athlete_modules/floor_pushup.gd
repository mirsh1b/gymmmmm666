extends RefCounted
## Mat choreography. Contact changes have an order: both soles, one rear knee,
## both palms, then the second foot. Reverse the same path to stand back up.
const Path=preload("res://athlete_modules/mount_targets.gd")
const ENTRY_SECONDS:=1.00
const EXIT_SECONDS:=1.00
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

static func entry(from:Dictionary,to:Dictionary,p:float,unit:float)->Dictionary:
	if p<=.00001:return from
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
		supported.ankles[i]=Vector3(sign_x*.113,.182,.88) if i==0 else from.ankles[i]
		supported.pitch[i]=TOE_PITCH*.88 if i==0 else 0.
		var pad:Vector3=to.hands[i];pad.y=.004/maxf(unit,.1)
		supported.hands[i]=pad;high.hands[i]=pad
		high.knees[i]=Vector3(high.hip).lerp(Vector3(to.ankles[i]),.5)+Vector3(sign_x*.056,-.01,0)
	# The supplied mount blend is already eased by the gameplay clock.
	if p<=.21:return Path.blend_targets(from,crouch,p/.21)
	if p<=.42:return Path.blend_targets(crouch,kneel,(p-.21)/.21)
	if p<=.57:return Path.blend_targets(kneel,supported,(p-.42)/.15)
	if p<=.83:
		var u:float=smoothstep(.57,.83,p)
		var moved:=Path.blend_targets(supported,high,u)
		# Swing each toe separately after the palms carry body weight. At
		# least one rear foot reaches the floor before the other one leaves.
		for i in 2:
			var step:=smoothstep(.0,.56,u) if i==0 else smoothstep(.40,1.,u)
			moved.ankles[i]=Vector3(supported.ankles[i]).lerp(Vector3(high.ankles[i]),step)+Vector3.UP*(.05*sin(PI*step))
			moved.pitch[i]=lerpf(float(supported.pitch[i]),float(high.pitch[i]),step)
		return moved
	var result:=Path.blend_targets(high,to,smoothstep(.83,1.,p))
	for i in 2:result.hands[i]=high.hands[i]
	return result
