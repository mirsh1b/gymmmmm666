extends RefCounted
# Spectator presentation uses existing arena frame and emote fields. No
# added wire data, no movement or gameplay statistics.
static func duration(id: int) -> float:
	return 1.65+0.11*float(posmod(id,5))

static func envelope(id: int,left: float) -> float:
	var length: float=duration(id)
	var age: float=clampf(length-left,0.0,length)
	var delay: float=0.025*float(posmod(id,6))
	return smoothstep(delay,delay+0.20,age)*(1.0-smoothstep(length-0.34,length,age))

static func focus(frames: Array,center: Vector3) -> Vector3:
	var total:=Vector3.ZERO
	var count:=0
	for entry in frames:
		if not entry is Array or entry.size()<4:
			continue
		var point:=Vector3(float(entry[1]),center.y,float(entry[2]))
		if not point.is_finite() or point.distance_to(center)>4.0:
			continue
		total+=point
		count+=1
	return center+(total/float(count)-center).limit_length(2.27) if count>0 else center

static func apply(p: Dictionary,kind: String,id: int,left: float) -> void:
	var w: float=envelope(id,left)
	if w<=0.0:
		return
	var t: float=clampf(duration(id)-left,0.0,duration(id))
	var speed: float=0.92+0.045*float(posmod(id,5))
	var side: float=-1.0 if posmod(id,2)==0 else 1.0
	var hands: Array=p.hands.duplicate()
	var lean:=Vector3.ZERO
	var shoulder:=Vector3.ZERO
	var head:=Vector3.ZERO
	match kind:
		"clap":
			var spread: float=0.045+0.12*absf(sin(t*11.0*speed))
			hands=[Vector3(-spread,1.39,-0.33),Vector3(spread,1.39,-0.33)]
			shoulder=Vector3(0,0.015*sin(t*9.0),-0.025)
		"cheer":
			hands=[Vector3(-0.31,1.72+0.065*sin(t*8.0*speed),-0.18),Vector3(0.31,1.73+0.065*cos(t*8.0*speed),-0.18)]
			lean=Vector3(0,0.012,0.0)
			shoulder=Vector3(0,0.025,-0.02)
			head=Vector3(side*0.015,0.020,-0.025)
		"raise":
			var arm: int=0 if side<0.0 else 1
			hands[arm]=Vector3(side*0.30,1.80+0.065*sin(t*9.0*speed),-0.10)
			shoulder=Vector3(side*0.035,0.012,0)
			head=Vector3(side*0.012,0.015,0)
		"surprise":
			hands=[Vector3(-0.18,1.60,-0.18),Vector3(0.18,1.60,-0.18)]
			lean=Vector3(0,-0.018,0.025)
			shoulder=Vector3(0,-0.02,0.065)
			head=Vector3(0,0.025,0.065)
		"tense":
			hands=[Vector3(-0.20,1.27,-0.31),Vector3(0.19,1.30,-0.30)]
			lean=Vector3(0,-0.018,-0.02)
			shoulder=Vector3(0,-0.035,-0.075)
			head=Vector3(0,-0.025,-0.085)
		_:
			return
	for i in range(2):
		p.hands[i]=Vector3(p.hands[i]).lerp(Vector3(hands[i]),w)
	p.hip+=lean*w
	p.shoulder+=shoulder*w
	p.head+=head*w
	p.twist+=side*0.035*w
