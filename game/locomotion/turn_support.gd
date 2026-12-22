extends RefCounted
## An already loaded foot cannot teleport across the pelvis while the other
## foot is in swing. Leave the support where it landed, then release it into
## the next real swing; the torso can yaw over the stance in the meantime.
var holding := [false,false]
var releasing := [false,false]
var catching := [false,false]
var anchors := [Vector3.ZERO,Vector3.ZERO]
var headings := [0.0,0.0]
var elapsed := [0.0,0.0]

func reset()->void:
	for n in 2:holding[n]=false;releasing[n]=false;catching[n]=false;elapsed[n]=0.0

func sample(actor:Node3D,n:int,dt:float,old_world:Vector3,wanted:Vector3,was_down:bool,is_down:bool,turn:float,speed:float,old_yaw:float,new_yaw:float)->Dictionary:
	if not holding[n] and not releasing[n] and not catching[n] and absf(turn)<=0.42:return {}
	if not actor.is_inside_tree() or dt<=0.0 or old_world==Vector3.ZERO:return {}
	var target:=actor.to_global(wanted)
	var travel:=Vector2(target.x-old_world.x,target.z-old_world.z).length()
	if not holding[n] and not releasing[n] and was_down and is_down and absf(turn)>0.42 and travel>maxf(0.008,1.30*dt):
		holding[n]=true;anchors[n]=old_world;headings[n]=old_yaw
	if holding[n] and not is_down:
		holding[n]=false;releasing[n]=true;elapsed[n]=0.0
	if holding[n]:
		var anchor:Vector3=anchors[n]
		target.x=anchor.x;target.z=anchor.z
		return {"ankle":actor.to_local(target),"yaw":wrapf(float(headings[n])-actor.global_rotation.y,-PI,PI)}
	var heading:=new_yaw
	var was_releasing:bool=releasing[n]
	if was_releasing:
		elapsed[n]+=dt
		var t:=clampf(float(elapsed[n])/0.14,0.0,1.0)
		var q:=smoothstep(0.0,1.0,t)
		var anchor:Vector3=anchors[n]
		target.x=lerpf(anchor.x,target.x,q);target.z=lerpf(anchor.z,target.z,q)
		heading=lerp_angle(float(headings[n]),new_yaw,q)
		if t>=1.0:releasing[n]=false
	# The far leg must not snap either. Bound actual world-space swing
	# travel; do not throw the discontinuity into the first airborne frame.
	var planar:=Vector2(target.x-old_world.x,target.z-old_world.z)
	var reach:=lerpf(3.0,6.6,clampf(speed/3.9,0.0,1.0))*dt
	catching[n]=planar.length()>reach+0.0001
	if catching[n]:
		planar=planar.limit_length(reach);target.x=old_world.x+planar.x;target.z=old_world.z+planar.y
	if was_releasing or catching[n]:return {"ankle":actor.to_local(target),"yaw":wrapf(heading-actor.global_rotation.y,-PI,PI)}
	return {}
