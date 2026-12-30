extends RefCounted
## Original bodybuilding poses expressed as anatomical targets, not imported clips.
const Mount=preload("res://athlete_modules/mount_targets.gd")
const NAMES=["Двойной бицепс спереди","Широчайшие спереди","Грудь сбоку слева","Грудь сбоку справа","Двойной бицепс сзади","Широчайшие сзади","Трицепс сбоку слева","Трицепс сбоку справа","Пресс и бедро","Наибольшая мышечность","Классический лучник","Классическая поза победителя"]
const MODE=-11
const TRANSITION=0.85
const OUTFIT=[0,0,0,0] # licensed D7 fitted athletic briefs, no cap or headphones
var prior:Dictionary={}
var current:Dictionary={}
var elapsed:=0.0
var last_id:=-1
var base_yaw:=0.0
var start_yaw:=0.0

static func facing(id:int)->float:
	match id:
		2,6:return PI*0.5
		3,7:return -PI*0.5
		4,5:return PI
		_:return 0.0

static func neutral()->Dictionary:
	var t:Dictionary=Mount.standing_targets()
	t.gait={"pelvis_yaw":0.0,"pelvis_roll":0.0,"foot_yaws":[-0.10,0.10],"arm_poles":[Vector3(-1,0,0.3),Vector3(1,0,0.3)],"hand_axes":[Vector3.DOWN,Vector3.DOWN],"hand_palms":[Vector3.RIGHT,Vector3.LEFT],"curl":0.15,"physique_flex":0.10}
	return t

static func authored(id:int)->Dictionary:
	var t:=neutral()
	var h:Array=t.hands
	var p:Array=t.gait.arm_poles
	var axes:Array=t.gait.hand_axes
	var palms:Array=t.gait.hand_palms
	t.gait.curl=0.83
	t.gait.physique_flex=0.86
	t.ankles=[Vector3(-0.15,0.085,0.01),Vector3(0.15,0.085,0.01)]
	t.knees=[Vector3(-0.14,0.51,-0.09),Vector3(0.14,0.51,-0.09)]
	t.hip.y-=0.02
	t.shoulder.y-=0.02
	t.head.y-=0.02
	match id:
		0,4: # raised elbows; fists make the iconic double-biceps silhouette
			h=[Vector3(-0.41,1.67,-0.015),Vector3(0.41,1.67,-0.015)]
			p=[Vector3(-1,-0.28,0),Vector3(1,-0.28,0)]
			axes=[Vector3(0.12,1,0),Vector3(-0.12,1,0)]
			palms=[Vector3.FORWARD,Vector3.FORWARD]
		1,5: # hands braced near waist; spread elbows laterally
			h=[Vector3(-0.23,1.12,-0.12),Vector3(0.23,1.12,-0.12)]
			p=[Vector3(-1,0.27,0.10),Vector3(1,0.27,0.10)]
			axes=[Vector3(0.25,-0.8,-0.1),Vector3(-0.25,-0.8,-0.1)]
			t.shoulder.z-=0.025
		2,3:
			var s:float=1.0 if id==2 else -1.0
			h=[Vector3(-0.02+s*0.03,1.13,-0.27),Vector3(0.045+s*0.05,1.11,-0.25)]
			p=[Vector3(-1,-0.2,0.3),Vector3(1,0.1,0.35)]
			axes=[Vector3(1,0,-0.1),Vector3(-1,0,0.1)]
			t.twist=s*0.32
			t.ankles=[Vector3(-0.14,0.085,-0.07*s),Vector3(0.14,0.085,0.07*s)]
		6,7:
			var s:float=1.0 if id==6 else -1.0
			h=[Vector3(-0.11,0.94,0.13),Vector3(0.11,0.99,0.16)]
			p=[Vector3(-1,0,0.15),Vector3(1,0,0.15)]
			axes=[Vector3(0.25,-1,0.1),Vector3(-0.25,-1,0.1)]
			t.twist=s*0.23
			t.shoulder.z-=0.04
		8:
			h=[Vector3(-0.095,1.74,0.10),Vector3(0.095,1.74,0.10)]
			p=[Vector3(-1,0.30,-0.20),Vector3(1,0.30,-0.20)]
			axes=[Vector3(0.35,0,0.9),Vector3(-0.35,0,0.9)]
			t.ankles[0]=Vector3(-0.15,0.085,-0.16)
			t.hip.y-=0.025;t.shoulder.y-=0.05;t.head.y-=0.045
			t.shoulder.z-=0.035;t.head.z-=0.025
		9:
			h=[Vector3(-0.1,1.14,-0.31),Vector3(0.1,1.14,-0.31)]
			p=[Vector3(-1,0.2,0.1),Vector3(1,0.2,0.1)]
			axes=[Vector3(0.6,0.6,-0.2),Vector3(-0.6,0.6,-0.2)]
			t.shoulder.z-=0.07;t.head.z-=0.065
			t.hip.y-=0.025;t.shoulder.y-=0.05;t.head.y-=0.045
		10:
			h=[Vector3(-0.58,1.55,-0.05),Vector3(0.29,1.65,-0.13)]
			p=[Vector3(-1,-0.2,0.3),Vector3(1,-0.15,0.4)]
			axes=[Vector3.LEFT,Vector3.UP]
			palms=[Vector3.FORWARD,Vector3.FORWARD]
			t.twist=-0.16
		11:
			h=[Vector3(-0.19,1.16,-0.1),Vector3(0.40,1.77,-0.04)]
			p=[Vector3(-1,0.15,0.3),Vector3(1,-0.25,0.15)]
			axes=[Vector3.DOWN,Vector3.UP]
			t.twist=0.12
	t.hands=h;t.gait.arm_poles=p;t.gait.hand_axes=axes;t.gait.hand_palms=palms
	return t

static func normalized_mix(a:Vector3,b:Vector3,w:float)->Vector3:
	var v:=a.lerp(b,w)
	return v.normalized() if v.length_squared()>0.00001 else a.normalized()

static func hand_frame(direction:Vector3,palm:Vector3)->Basis:
	var y:=direction.normalized() if direction.length_squared()>0.00001 else Vector3.DOWN
	var z:=palm-y*palm.dot(y)
	if z.length_squared()<0.00001:
		var fallback:=Vector3.FORWARD if absf(y.dot(Vector3.FORWARD))<0.9 else Vector3.RIGHT
		z=fallback-y*fallback.dot(y)
	z=z.normalized()
	return Basis(y.cross(z).normalized(),y,z)

func render(actor,id:int,dt:float,muscles:Array,yaw:float)->void:
	id=posmod(id,NAMES.size())
	if actor.motion_mode!=MODE or id!=last_id:
		prior=current.duplicate(true) if actor.motion_mode==MODE and not current.is_empty() else neutral()
		if actor.motion_mode!=MODE and not actor.last_pose.is_empty():
			var live:Dictionary=actor.last_pose
			for key in ["hip","shoulder","head","knees","ankles","hands","pitch","twist"]:
				if live.has(key):prior[key]=live[key]
			var g:Dictionary=live.get("gait",{})
			for key in ["arm_poles","hand_axes","hand_palms","foot_yaws","pelvis_yaw","pelvis_roll","curl"]:
				if g.has(key):prior.gait[key]=g[key]
		start_yaw=actor.rotation.y
		base_yaw=yaw
		elapsed=0.0
		last_id=id
		actor.motion_mode=MODE
	elapsed+=maxf(0.0,minf(dt,0.12))
	var w:=smoothstep(0.0,TRANSITION,elapsed)
	var dest:=authored(id)
	var b:=sin(elapsed*2.15)*0.007*w
	dest.shoulder.y+=b;dest.head.y+=b;dest.hip.y+=b*0.25
	for i in 2:dest.hands[i].y+=b*0.6
	var t:Dictionary=Mount.blend_targets(prior,dest,w)
	t.gait=dest.gait.duplicate(true)
	for side in 2:
		t.gait.arm_poles[side]=normalized_mix(prior.gait.arm_poles[side],dest.gait.arm_poles[side],w)
		var a:=hand_frame(prior.gait.hand_axes[side],prior.gait.hand_palms[side])
		var b_frame:=hand_frame(dest.gait.hand_axes[side],dest.gait.hand_palms[side])
		var palm_frame:=a.slerp(b_frame,w)
		t.gait.hand_axes[side]=palm_frame.y.normalized()
		t.gait.hand_palms[side]=palm_frame.z.normalized()
	# The shared solver computes both frames before blending contact. Explicit
	# authored tool-free axes prevent a zero basis even when the arm is lateral.
	t.gait.tool_axes=t.gait.hand_axes.duplicate()
	t.gait.tool_palms=t.gait.hand_palms.duplicate()
	for key in ["curl","physique_flex","pelvis_yaw","pelvis_roll"]:t.gait[key]=lerpf(float(prior.gait[key]),float(dest.gait[key]),w)
	for side in 2:t.gait.foot_yaws[side]=lerpf(float(prior.gait.foot_yaws[side]),float(dest.gait.foot_yaws[side]),w)
	current=t
	actor.rotation.y=lerp_angle(start_yaw,base_yaw+facing(id),w)
	actor.anatomical_model.contraction_dt=maxf(0.001,minf(dt,0.1))
	actor.anatomical_model.external_load=0.25
	actor.draw_targets(t,muscles,-1,0,0.0)
	actor.show_weights(-1,0.0,t.hip,t.hands[0],false)
