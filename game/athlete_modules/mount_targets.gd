extends RefCounted
## Pure, stateless paths for entering and leaving apparatus.

static func blend_targets(from: Dictionary, to: Dictionary, weight: float, turn: float = 0.0) -> Dictionary:
	if from.is_empty():
		return to
	var out: Dictionary = {}
	for key in ["hip","shoulder","head"]:
		out[key] = Vector3(from[key]).lerp(Vector3(to[key]),weight)
	for key in ["knees","ankles","hands"]:
		var left: Vector3 = Vector3(from[key][0]).lerp(Vector3(to[key][0]),weight)
		var right: Vector3 = Vector3(from[key][1]).lerp(Vector3(to[key][1]),weight)
		if absf(turn)>0.001:
			var axis: Vector3 = (Vector3(out["shoulder"])-Vector3(out["hip"])).normalized()
			if axis.length_squared()>0.001:
				var center: Vector3 = (left+right)*0.5
				var start_offset: Vector3 = (Vector3(from[key][1])-Vector3(from[key][0]))*0.5
				var end_offset: Vector3 = (Vector3(to[key][1])-Vector3(to[key][0]))*0.5
				var offset: Vector3 = start_offset.rotated(axis,turn*weight).lerp(end_offset.rotated(axis,-turn*(1.0-weight)),weight)
				left = center-offset
				right = center+offset
		out[key] = [left,right]
	out["pitch"] = [lerpf(float(from["pitch"][0]),float(to["pitch"][0]),weight),lerpf(float(from["pitch"][1]),float(to["pitch"][1]),weight)]
	out["twist"] = lerpf(float(from["twist"]),float(to["twist"]),weight)
	return out

static func bench_mount_targets(from: Dictionary,to: Dictionary,progress: float,style: int,turn: float=0.0) -> Dictionary:
	# Four deliberately different, reversible bench entries. The path is also
	# played backwards on exit, so hands and feet return to their exact targets.
	var p:=clampf(progress,0.0,1.0)
	if p<=0.00001:
		return from
	if p>=0.99999:
		return to
	var id: int=posmod(style,4)
	var mid_fraction: float=0.42
	var split: float=0.52
	match id:
		1:
			mid_fraction=0.46
			split=0.58
		2:
			mid_fraction=0.38
			split=0.43
		3:
			mid_fraction=0.52
			split=0.55
	var mid: Dictionary=blend_targets(from,to,mid_fraction)
	var knees: Array=mid["knees"].duplicate()
	var ankles: Array=mid["ankles"].duplicate()
	var hands: Array=mid["hands"].duplicate()
	match id:
		0:
			# Sit at the edge, reach for the bar, then lower the back and legs.
			mid["hip"]=Vector3(from["hip"]).lerp(Vector3(to["hip"]),0.36)+Vector3(0,0.035,0.025)
			mid["shoulder"]=Vector3(from["shoulder"]).lerp(Vector3(to["shoulder"]),0.46)+Vector3(0,0.018,0.012)
			mid["head"]=Vector3(from["head"]).lerp(Vector3(to["head"]),0.50)+Vector3(0,0.025,0.012)
			for side in range(2):
				knees[side]=Vector3(from["knees"][side]).lerp(Vector3(to["knees"][side]),0.34)+Vector3(0,-0.045,0.045)
				ankles[side]=Vector3(from["ankles"][side]).lerp(Vector3(to["ankles"][side]),0.22)+Vector3(0,0,0.030)
				hands[side]=Vector3(from["hands"][side]).lerp(Vector3(to["hands"][side]),0.84)
		1:
			# Turn side-on, set one hand, then pivot the shoulders onto the pad.
			mid["hip"]=Vector3(mid["hip"])+Vector3(-0.075,0.020,0.035)
			mid["shoulder"]=Vector3(from["shoulder"]).lerp(Vector3(to["shoulder"]),0.56)+Vector3(-0.035,0.045,0.025)
			mid["head"]=Vector3(mid["head"])+Vector3(-0.035,0.052,0.025)
			mid["twist"]=float(mid["twist"])+0.12
			knees[0]=Vector3(knees[0])+Vector3(-0.045,-0.060,0.050)
			knees[1]=Vector3(knees[1])+Vector3(0.025,-0.012,-0.030)
			ankles[0]=Vector3(ankles[0])+Vector3(-0.035,0,0.055)
			ankles[1]=Vector3(ankles[1])+Vector3(0.018,0,-0.025)
			hands[0]=Vector3(from["hands"][0]).lerp(Vector3(to["hands"][0]),0.94)
			hands[1]=Vector3(from["hands"][1]).lerp(Vector3(to["hands"][1]),0.62)
		2:
			# Reach and slide under the bar; the shoulders arrive before the hips.
			mid["hip"]=Vector3(from["hip"]).lerp(Vector3(to["hip"]),0.30)
			mid["shoulder"]=Vector3(from["shoulder"]).lerp(Vector3(to["shoulder"]),0.72)
			mid["head"]=Vector3(from["head"]).lerp(Vector3(to["head"]),0.77)
			for side in range(2):
				knees[side]=Vector3(from["knees"][side]).lerp(Vector3(to["knees"][side]),0.20)
				ankles[side]=Vector3(from["ankles"][side]).lerp(Vector3(to["ankles"][side]),0.12)
				hands[side]=Vector3(from["hands"][side]).lerp(Vector3(to["hands"][side]),0.97)
			mid["pitch"]=[0.055,0.055]
		3:
			# Sit first, draw the feet back, then roll the torso onto the bench.
			mid["hip"]=Vector3(from["hip"]).lerp(Vector3(to["hip"]),0.64)
			mid["shoulder"]=Vector3(from["shoulder"]).lerp(Vector3(to["shoulder"]),0.26)
			mid["head"]=Vector3(from["head"]).lerp(Vector3(to["head"]),0.23)
			for side in range(2):
				knees[side]=Vector3(from["knees"][side]).lerp(Vector3(to["knees"][side]),0.72)
				ankles[side]=Vector3(from["ankles"][side]).lerp(Vector3(to["ankles"][side]),0.38)
				hands[side]=Vector3(from["hands"][side]).lerp(Vector3(to["hands"][side]),0.56)
			mid["pitch"]=[0.025,0.025]
	# The anatomical bench pose swaps left/right in world space. Author
	# the midpoint in the same rotating frame as both transition segments,
	# rather than letting opposite offsets cancel in the linear waypoint.
	if absf(turn)>0.001:
		var axis: Vector3=(Vector3(mid["shoulder"])-Vector3(mid["hip"])).normalized()
		if axis.length_squared()>0.001:
			var knee_mix: float=[0.34,mid_fraction,0.20,0.72][id]
			var ankle_mix: float=[0.22,mid_fraction,0.12,0.38][id]
			var hand_mix: Vector2=[Vector2(0.84,0.84),Vector2(0.94,0.62),Vector2(0.97,0.97),Vector2(0.56,0.56)][id]
			var angle: float=turn*mid_fraction
			knees=bench_turn_pair(from["knees"],to["knees"],knees,Vector2(knee_mix,knee_mix),axis,angle,turn)
			ankles=bench_turn_pair(from["ankles"],to["ankles"],ankles,Vector2(ankle_mix,ankle_mix),axis,angle,turn)
			hands=bench_turn_pair(from["hands"],to["hands"],hands,hand_mix,axis,angle,turn)
	mid["knees"]=knees
	mid["ankles"]=ankles
	mid["hands"]=hands
	if p<=split:
		return blend_targets(from,mid,smoothstep(0.0,split,p),turn*mid_fraction)
	return blend_targets(mid,to,smoothstep(split,1.0,p),turn*(1.0-mid_fraction))

static func bench_turn_pair(from: Array,to: Array,authored: Array,weights: Vector2,axis: Vector3,angle: float,turn: float) -> Array:
	# Correct only the paired offset. Keep the authored centre, asymmetric
	# reach and stance adjustments, and all endpoint contacts unchanged.
	var start: Vector3=(Vector3(from[1])-Vector3(from[0]))*0.5
	var finish: Vector3=(Vector3(to[1])-Vector3(to[0]))*0.5
	var start_delta: Vector3=start.rotated(axis,angle)-start
	var finish_delta: Vector3=finish.rotated(axis,angle-turn)-finish
	var correction: Vector3=(start_delta.lerp(finish_delta,weights.x)+start_delta.lerp(finish_delta,weights.y))*0.5
	return [Vector3(authored[0])-correction,Vector3(authored[1])+correction]

static func bar_mount_targets(from: Dictionary,to: Dictionary,progress: float,style: int,exercise: int) -> Dictionary:
	# Quick three-beat mount: reach, transfer body weight, settle into support.
	# Reversing progress produces a controlled release instead of a pose snap.
	var p:=clampf(progress,0.0,1.0)
	if p<=0.00001:
		return from
	if p>=0.99999:
		return to
	var id: int=posmod(style,4)
	var split_values: Array[float]=[0.48,0.54,0.43,0.57]
	var fraction_values: Array[float]=[0.42,0.40,0.58,0.46]
	var split: float=split_values[id]
	var mid_fraction: float=fraction_values[id]
	var mid: Dictionary=blend_targets(from,to,mid_fraction)
	var knees: Array=mid["knees"].duplicate()
	var ankles: Array=mid["ankles"].duplicate()
	var hands: Array=mid["hands"].duplicate()
	if exercise in [5,34,35,36]:
		match id:
			0:
				# Set both hands on the rails before pushing the torso upward.
				mid["hip"]=Vector3(from["hip"]).lerp(Vector3(to["hip"]),0.34)+Vector3(0,0.025,0.025)
				mid["shoulder"]=Vector3(from["shoulder"]).lerp(Vector3(to["shoulder"]),0.57)+Vector3(0,0.025,-0.015)
				mid["head"]=Vector3(from["head"]).lerp(Vector3(to["head"]),0.62)
				for side in range(2):
					hands[side]=Vector3(from["hands"][side]).lerp(Vector3(to["hands"][side]),0.94)
					knees[side]=Vector3(from["knees"][side]).lerp(Vector3(to["knees"][side]),0.30)+Vector3(0,-0.055,0.04)
					ankles[side]=Vector3(from["ankles"][side]).lerp(Vector3(to["ankles"][side]),0.22)+Vector3(0,0,0.025)
			1:
				# One hand takes the rail first; the hips turn in after it.
				mid["hip"]=Vector3(mid["hip"])+Vector3(-0.060,0.025,0.045)
				mid["shoulder"]=Vector3(mid["shoulder"])+Vector3(-0.030,0.055,0.025)
				mid["head"]=Vector3(mid["head"])+Vector3(-0.030,0.055,0.020)
				mid["twist"]=float(mid["twist"])+0.11
				hands[0]=Vector3(from["hands"][0]).lerp(Vector3(to["hands"][0]),0.96)
				hands[1]=Vector3(from["hands"][1]).lerp(Vector3(to["hands"][1]),0.62)
				knees[0]=Vector3(knees[0])+Vector3(-0.035,-0.055,0.05)
				knees[1]=Vector3(knees[1])+Vector3(0.02,-0.015,-0.025)
				ankles[0]=Vector3(ankles[0])+Vector3(-0.025,0,0.045)
				ankles[1]=Vector3(ankles[1])+Vector3(0.015,0,-0.02)
			2:
				# A compact hop: both rails are caught, knees tuck, then lock out.
				mid["hip"]=Vector3(from["hip"]).lerp(Vector3(to["hip"]),0.60)+Vector3(0,0.065,0.015)
				mid["shoulder"]=Vector3(from["shoulder"]).lerp(Vector3(to["shoulder"]),0.80)
				mid["head"]=Vector3(from["head"]).lerp(Vector3(to["head"]),0.82)
				for side in range(2):
					hands[side]=Vector3(from["hands"][side]).lerp(Vector3(to["hands"][side]),0.99)
					knees[side]=Vector3(from["knees"][side]).lerp(Vector3(to["knees"][side]),0.50)+Vector3(0,0.075,0.045)
					ankles[side]=Vector3(from["ankles"][side]).lerp(Vector3(to["ankles"][side]),0.42)+Vector3(0,0.11,0.04)
				mid["pitch"]=[0.07,0.07]
			3:
				# Step in, lean over the rails, then bring the trailing leg through.
				mid["hip"]=Vector3(from["hip"]).lerp(Vector3(to["hip"]),0.46)+Vector3(0,0.02,0.065)
				mid["shoulder"]=Vector3(from["shoulder"]).lerp(Vector3(to["shoulder"]),0.69)
				mid["head"]=Vector3(from["head"]).lerp(Vector3(to["head"]),0.74)
				mid["twist"]=float(mid["twist"])-0.10
				hands[0]=Vector3(from["hands"][0]).lerp(Vector3(to["hands"][0]),0.72)
				hands[1]=Vector3(from["hands"][1]).lerp(Vector3(to["hands"][1]),0.96)
				knees[0]=Vector3(from["knees"][0]).lerp(Vector3(to["knees"][0]),0.36)
				knees[1]=Vector3(from["knees"][1]).lerp(Vector3(to["knees"][1]),0.22)
				ankles[0]=Vector3(from["ankles"][0]).lerp(Vector3(to["ankles"][0]),0.28)
				ankles[1]=Vector3(from["ankles"][1]).lerp(Vector3(to["ankles"][1]),0.14)
	else:
		match id:
			0:
				# Reach overhead first while the feet remain under the hips.
				mid["hip"]=Vector3(from["hip"]).lerp(Vector3(to["hip"]),0.30)
				mid["shoulder"]=Vector3(from["shoulder"]).lerp(Vector3(to["shoulder"]),0.54)
				mid["head"]=Vector3(from["head"]).lerp(Vector3(to["head"]),0.63)
				for side in range(2):
					hands[side]=Vector3(from["hands"][side]).lerp(Vector3(to["hands"][side]),0.94)
					knees[side]=Vector3(from["knees"][side]).lerp(Vector3(to["knees"][side]),0.18)
					ankles[side]=Vector3(from["ankles"][side]).lerp(Vector3(to["ankles"][side]),0.10)
			1:
				# Turn slightly and take the bar with one hand before the other.
				mid["hip"]=Vector3(mid["hip"])+Vector3(-0.060,0.015,0.035)
				mid["shoulder"]=Vector3(mid["shoulder"])+Vector3(-0.025,0.040,0.020)
				mid["head"]=Vector3(mid["head"])+Vector3(-0.025,0.045,0.015)
				mid["twist"]=float(mid["twist"])+0.12
				hands[0]=Vector3(from["hands"][0]).lerp(Vector3(to["hands"][0]),0.96)
				hands[1]=Vector3(from["hands"][1]).lerp(Vector3(to["hands"][1]),0.60)
				knees[0]=Vector3(knees[0])+Vector3(-0.025,-0.035,0.035)
				knees[1]=Vector3(knees[1])+Vector3(0.015,-0.01,-0.02)
				ankles[0]=Vector3(ankles[0])+Vector3(-0.02,0,0.035)
			2:
				# Small spring from the floor with the knees tucked under the bar.
				mid["hip"]=Vector3(from["hip"]).lerp(Vector3(to["hip"]),0.60)+Vector3(0,0.085,0.02)
				mid["shoulder"]=Vector3(from["shoulder"]).lerp(Vector3(to["shoulder"]),0.82)
				mid["head"]=Vector3(from["head"]).lerp(Vector3(to["head"]),0.84)
				for side in range(2):
					hands[side]=Vector3(from["hands"][side]).lerp(Vector3(to["hands"][side]),0.99)
					knees[side]=Vector3(from["knees"][side]).lerp(Vector3(to["knees"][side]),0.48)+Vector3(0,0.10,0.045)
					ankles[side]=Vector3(from["ankles"][side]).lerp(Vector3(to["ankles"][side]),0.40)+Vector3(0,0.15,0.04)
				mid["pitch"]=[0.08,0.08]
			3:
				# Step under the bar, reach across, then swing the legs into line.
				mid["hip"]=Vector3(from["hip"]).lerp(Vector3(to["hip"]),0.35)+Vector3(0,0.02,0.075)
				mid["shoulder"]=Vector3(from["shoulder"]).lerp(Vector3(to["shoulder"]),0.64)
				mid["head"]=Vector3(from["head"]).lerp(Vector3(to["head"]),0.72)
				mid["twist"]=float(mid["twist"])-0.12
				hands[0]=Vector3(from["hands"][0]).lerp(Vector3(to["hands"][0]),0.68)
				hands[1]=Vector3(from["hands"][1]).lerp(Vector3(to["hands"][1]),0.96)
				knees[0]=Vector3(from["knees"][0]).lerp(Vector3(to["knees"][0]),0.34)
				knees[1]=Vector3(from["knees"][1]).lerp(Vector3(to["knees"][1]),0.18)
				ankles[0]=Vector3(from["ankles"][0]).lerp(Vector3(to["ankles"][0]),0.25)
				ankles[1]=Vector3(from["ankles"][1]).lerp(Vector3(to["ankles"][1]),0.12)
	mid["knees"]=knees
	mid["ankles"]=ankles
	mid["hands"]=hands
	if p<=split:
		return blend_targets(from,mid,smoothstep(0.0,split,p))
	return blend_targets(mid,to,smoothstep(split,1.0,p))

static func standing_targets() -> Dictionary:
	return {"hip":Vector3(0,0.938,0),"shoulder":Vector3(0,1.413,0),"head":Vector3(0,1.697,-0.012),"knees":[Vector3(-0.112,0.51,-0.09),Vector3(0.112,0.51,-0.09)],"ankles":[Vector3(-0.115,0.085,0),Vector3(0.115,0.085,0)],"hands":[Vector3(-0.25,0.873,0),Vector3(0.25,0.873,0)],"pitch":[0.0,0.0],"twist":0.0}
