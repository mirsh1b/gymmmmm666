extends RefCounted
## Physical contact belongs to the whole trainer, not the ankle centre. The
## next ground is probed during swing; an unsupported trailing foot drops at
## a finite speed, never teleports to the tread below.
var previous:Array[Vector3]=[Vector3.INF,Vector3.INF]
var resolved_y:=[INF,INF]

func reset()->void:
	previous=[Vector3.INF,Vector3.INF];resolved_y=[INF,INF]

func vertical(actor:Node3D,surface:RefCounted,side:int,ankle:Vector3,yaw:float,source_pitch:float,pitch:float,bank:float,fallback:float,dt:float)->float:
	var world:=actor.to_global(ankle)
	var old:Vector3=previous[side];previous[side]=world
	var unit:=maxf(.1,actor.global_basis.y.length())
	if not surface.has_method("needs_sole_envelope") or not surface.needs_sole_envelope(world):
		resolved_y[side]=world.y+fallback*unit;return fallback
	var spin:=Basis(Vector3.UP,yaw)
	var sole_basis:=spin*Basis(Vector3.BACK,bank)*Basis(Vector3.RIGHT,pitch)
	var flat_basis:=Basis(Vector3.RIGHT,source_pitch)
	var clearance:=INF
	var hard:=-INF
	var ahead:=-INF
	var speed:float=actor.gait_speed
	var direction:=Vector3.ZERO
	var continuous:=old.is_finite() and dt>0.0 and world.distance_squared_to(old)<.14
	if continuous and speed>.10 and surface.predicts_riser(world):
		var stride_vector:=Vector3(actor.gait_direction.x,0,actor.gait_direction.y)
		direction=(actor.global_basis.orthonormalized()*stride_vector).normalized()
		var measured:=Vector2(world.x-old.x,world.z-old.z)
		# Never apply forward prediction behind a foot actually moving
		# backwards during a pivot.
		if measured.length()>.45*dt and measured.dot(Vector2(direction.x,direction.z))<0.0:
			direction=Vector3(measured.x,0,measured.y).normalized()
	var idx:=-1
	for profile:Vector2 in actor.SOLE_PROFILE:
		idx+=1
		var bind:=Vector3(0,profile.y,profile.x)
		clearance=minf(clearance,ankle.y+(flat_basis*bind).y)
		var sample:=actor.to_global(ankle+sole_basis*bind)
		var h:float=surface.height_at(sample)
		hard=maxf(hard,(h-sample.y)/unit)
		# Predict the leading toe, ball and heel across a cut edge. A slow
		# approach starts early enough even at the high side of the ramp.
		if idx in [0,3,6] and direction.length_squared()>.1:
			for n in range(1,9):
				var advance:=float(n)*.047
				var next:float=surface.height_at(sample+direction*advance)
				ahead=maxf(ahead,(next-.68*advance-sample.y)/unit)
	var baseline:=maxf(0.,clearance)
	var next_y:=world.y+(maxf(hard,ahead)+baseline)*unit
	if continuous and is_finite(float(resolved_y[side])):
		var prev_y:float=resolved_y[side]
		# Only the true contact bound is compulsory. Requiring the
		# entire *authored swing height* on the first frame over a new
		# riser makes an already airborne toe pop upwards unnecessarily.
		var needed:=world.y+hard*unit
		# The lower limit is physical (no foot through a riser). Upper
		# prediction is helpful but may never lift a leg in one frame.
		next_y=maxf(needed,clampf(next_y,prev_y-dt*2.7,prev_y+dt*2.9))
	var gap:float=next_y-(world.y+hard*unit)
	if gap>.016 and actor.planted[side]:actor.planted[side]=false
	resolved_y[side]=next_y
	return (next_y-world.y)/unit
