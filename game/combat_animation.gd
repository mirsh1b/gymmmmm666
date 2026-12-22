extends "res://athlete_modules/combat_pose_targets.gd"
## Applies presentation targets to a live actor. Authored tracks and sampling are in the base.

# Limit presentation-only targeting to an anatomically plausible adjustment.
# It never changes the collision test, range, damage, or fighter position.
static func aim_strike(p: Dictionary,fighter,target: Vector3) -> void:
	if not target.is_finite() or fighter.state not in [Fighter.QUICK,Fighter.HEAVY,Fighter.FINISH]:
		return
	if fighter.state==Fighter.FINISH:
		var progress: float=clampf(fighter.age/maxf(fighter.duration,0.001),0.0,1.0)
		for strike in range(Fighter.FINISH_CUES.size()):
			var weight: float=finish_pulse(progress,float(Fighter.FINISH_CUES[strike]))
			var arm: int=Fighter.FinishStyles.arm(fighter.finish_variant,strike)
			var fist: Vector3=p.hands[arm]
			p.hands[arm]=fist+(target-fist).limit_length(0.30)*weight
			var aim_axis: Vector3=(target-Vector3(p.shoulder)).normalized()
			if aim_axis.length_squared()>0.001:
				p.gait.hand_axes[arm]=Vector3(p.gait.hand_axes[arm]).lerp(aim_axis,0.20*weight).normalized()
				var side: float=-1.0 if arm==0 else 1.0
				var safe_pole:=Vector3(side*0.94,-0.16,0.30).normalized()
				p.gait.arm_poles[arm]=Vector3(p.gait.arm_poles[arm]).lerp(safe_pole,0.24*weight).normalized()
		return
	var t:=clip_time(fighter)
	var w:=smoothstep(0.18,0.45,t)*(1.0-smoothstep(0.49,0.76,t))
	var arm:=0 if fighter.state==Fighter.QUICK and fighter.side<0 else 1
	var fist: Vector3=p.hands[arm]
	var aim_limit: float=0.24 if fighter.state==Fighter.HEAVY else 0.16
	var clip: Array=clip_for(fighter)
	# Aim the impact key, not every instantaneous hand position. A full
	# blend to a stationary target erased fist velocity exactly at impact,
	# so the continuous collision solver rejected otherwise reachable hits.
	var impact_reference: Vector3=fist+track(clip,0.45,4)-track(clip,t,4)
	var adjustment: Vector3=(target-impact_reference).limit_length(aim_limit)*w
	p.hands[arm]=fist+adjustment
	var direction: Vector3=(target-Vector3(p.shoulder)).normalized()
	if direction.length_squared()>0.001:
		p.gait.hand_axes[arm]=Vector3(p.gait.hand_axes[arm]).lerp(direction,0.32*w).normalized()
	# Keep the torso response small enough not to overreach the planted feet.
	var follow:=Vector3(adjustment.x*0.18,adjustment.y*0.10,adjustment.z*0.25)
	p.shoulder+=follow
	p.head+=follow*0.55

static func separate_feet(p: Dictionary) -> void:
	var l: Vector3=p.ankles[0]
	var r: Vector3=p.ankles[1]
	var overlap:=maxf(0.0,0.18-(r.x-l.x))*0.5
	l.x-=overlap
	r.x+=overlap
	p.ankles=[l,r]

# World-space stance anchors with bounded release on quick turns/reversals.
# Swing feet stay on the authored path. No root-motion/gameplay changes.
static func lock_steps(actor,p: Dictionary,phase: float,speed: float,entering: bool) -> void:
	var anchors: Array=actor.get_meta("boxing_step_anchors",[Vector3.ZERO,Vector3.ZERO])
	var active: Array=actor.get_meta("boxing_step_active",[false,false])
	var last: Array=actor.get_meta("boxing_last_feet",[])
	if entering or speed<0.12:
		active=[false,false]
	for i in range(2):
		var cycle:=fposmod(phase+float(i)*0.5,1.0)
		var support:=cycle<0.61 and speed>=0.12
		var nominal: Vector3=p.ankles[i]
		if support:
			if not active[i]:
				anchors[i]=last[i] if last.size()==2 and not entering else actor.to_global(nominal)
			var locked: Vector3=actor.to_local(Vector3(anchors[i]))
			var delta:=Vector3(locked.x-nominal.x,0,locked.z-nominal.z)
			var fade:=smoothstep(0.10,0.24,delta.length())
			var onset:=smoothstep(0.0,0.09,cycle)
			var release:=1.0-smoothstep(0.51,0.61,cycle)
			p.ankles[i]=nominal+delta.limit_length(0.20)*(1.0-fade)*onset*release
			if fade>0.85:
				anchors[i]=actor.to_global(nominal)
		active[i]=support
	actor.set_meta("boxing_step_anchors",anchors)
	actor.set_meta("boxing_step_active",active)
	separate_feet(p)

# Adjust the authored goals to the actual six-channel physique. No bones
# stretch; retain a small elbow bend and keep both soles above the ground.
static func ground_feet(actor,p: Dictionary,model) -> void:
	var gait: Dictionary=p.gait
	for i in range(2):
		var offset:=2+i*6
		var height: float=model.rest_a[offset+5].y
		var ankle: Vector3=p.ankles[i]
		ankle.y+=height-0.074
		ankle+=actor.shoe_roll_offset(float(p.pitch[i]),float(gait.foot_yaws[i]),height)
		p.ankles[i]=ankle

static func fit_rig(p: Dictionary,model) -> void:
	var gait: Dictionary=p.gait
	var up: Vector3=(Vector3(p.shoulder)-Vector3(p.hip)).normalized()
	if up.length_squared()<0.001:
		up=Vector3.UP
	var head_direction: Vector3=(Vector3(p.head)-Vector3(p.shoulder)).normalized()
	var hip: Vector3=p.hip
	var pelvis_right:=Vector3.RIGHT.rotated(Vector3.UP,float(gait.pelvis_yaw)).rotated(Vector3.BACK,float(gait.pelvis_roll))
	for i in range(2):
		var offset:=2+i*6
		var side: float=-1.0 if i==0 else 1.0
		var socket:=pelvis_right*side*absf(float(model.rest_a[offset+3].x))
		var ankle: Vector3=p.ankles[i]
		var reach: float=model.bone_length(offset+3)+model.bone_length(offset+4)-0.012
		var horizontal:=Vector2(ankle.x-hip.x-socket.x,ankle.z-hip.z-socket.z).length()
		hip.y=minf(hip.y,ankle.y+sqrt(maxf(0.0,reach*reach-horizontal*horizontal))-socket.y)
	p.hip=hip
	var shoulder: Vector3=hip+up*float(model.bone_length(0))
	p.shoulder=shoulder
	p.head=shoulder+head_direction*float(model.bone_length(1))
	var right:=Vector3.RIGHT.rotated(up,float(p.twist))
	var back:=right.cross(up).normalized()
	right=up.cross(back).normalized()
	for i in range(2):
		var offset:=2+i*6
		var side: float=-1.0 if i==0 else 1.0
		var socket:=shoulder+right*side*absf(float(model.rest_a[offset].x))
		var axis: Vector3=Vector3(gait.hand_axes[i]).normalized()
		var palm_length: float=model.bone_length(offset+2)*0.52
		var wrist: Vector3=Vector3(p.hands[i])-axis*palm_length
		var reach: float=model.bone_length(offset)+model.bone_length(offset+1)
		var delta: Vector3=wrist-socket
		var minimum: float=absf(model.bone_length(offset)-model.bone_length(offset+1))+0.025
		var direction: Vector3=delta.normalized() if delta.length_squared()>0.0001 else Vector3.FORWARD
		wrist=socket+direction*clampf(delta.length(),minimum,reach*0.975)
		p.hands[i]=wrist+axis*palm_length

# Impact response is a transient visual overlay; health/guarding are untouched.
static func reaction_zone(actor,collision: Dictionary) -> String:
	var zone: String=str(collision.get("zone","head"))
	if zone!="guard":
		return zone
	var point: Vector3=Vector3(collision.get("point",Vector3.ZERO))
	if not point.is_finite():
		return "mid_guard"
	var local: Vector3=actor.to_local(point)
	var pose: Dictionary=actor.last_pose
	var hip: Vector3=Vector3(pose.get("hip",Vector3(0,0.88,0)))
	var shoulder: Vector3=Vector3(pose.get("shoulder",Vector3(0,1.35,0)))
	var head: Vector3=Vector3(pose.get("head",Vector3(0,1.63,0)))
	var high: float=lerpf(shoulder.y,head.y,0.42)
	var low: float=lerpf(hip.y,shoulder.y,0.42)
	if local.y>=high:
		return "head"
	if local.y<=low:
		return "body"
	return "mid_guard"

static func react(actor,side: float,heavy: bool,blocked: bool,zone: String="head",impact: float=3.0) -> void:
	var base: float=0.7 if blocked else 1.0 if heavy else 0.82
	var intensity: float=clampf(impact/3.0,0.45,1.35)
	actor.set_meta("boxing_reaction",Vector3(0.0,side,base*intensity))
	actor.set_meta("boxing_reaction_zone",zone)
	actor.set_meta("boxing_blocked",blocked)

# Choose the recovery side from the settled physical pose, not from a
# random animation. On equal ground contact, use the lower shoulder side.
static func recovery_side(source: Dictionary) -> float:
	if source.is_empty() or not source.has("hands"):
		return 1.0
	var left: Vector3=source.hands[0]
	var right: Vector3=source.hands[1]
	if absf(left.y-right.y)>0.025:
		return 1.0 if left.y<right.y else -1.0
	var axis: Vector3=Vector3(source.shoulder)-Vector3(source.hip)
	return 1.0 if axis.x>=0.0 else -1.0

static func adapt_recovery(p: Dictionary,source: Dictionary,weight: float) -> Dictionary:
	p=Knockout.mirrored(p,recovery_side(source))
	var hip: Vector3=source.get("hip",Vector3.ZERO)
	var offset:=Vector3(hip.x,0,hip.z).limit_length(0.35)*weight
	for key in ["hip","shoulder","head"]:
		p[key]=Vector3(p[key])+offset
	for key in ["knees","ankles","hands"]:
		for i in range(2):
			p[key][i]=Vector3(p[key][i])+offset
	return p

static func pose(actor,fighter,muscles: Array,clock: float,movement: float,dt: float,blend: float,fall: float,aim: Vector3=Vector3(INF,INF,INF)) -> void:
	if fighter.state in [Fighter.DOWN,Fighter.KO]:
		if actor.has_meta("boxing_getup_source"):
			actor.remove_meta("boxing_getup_source")
		var rag=actor.get_meta("combat_ragdoll") if actor.has_meta("combat_ragdoll") else null
		if rag==null:
			rag=Ragdoll.new()
			rag.setup(actor,muscles,Vector3(0.12*float(fighter.ko_side),0,1),fighter.ko_heavy)
			actor.set_meta("combat_ragdoll",rag)
		if not rag.fallen:
			rag.release(Vector3(0.12*float(fighter.ko_side),0,1),fighter.ko_heavy)
		if rag.points.size()!=15:
			Knockout.pose(actor,fighter,muscles,fall if fighter.state==Fighter.KO else float(fighter.age))
			return
		rag.advance(dt)
		actor.motion_mode=-5
		actor.draw_targets(rag.pose(),muscles,-1,0,0.0)
		actor.show_weights(-1,0.0,Vector3.ZERO,Vector3.ZERO,false)
		return
	if fighter.state==Fighter.GETUP:
		var rag=actor.get_meta("combat_ragdoll") if actor.has_meta("combat_ragdoll") else null
		# Freeze the actual settled pose on first get-up frame. Even the
		# fallback path must not use a moving source each frame.
		if not actor.has_meta("boxing_getup_source"):
			var settled: Dictionary=rag.final_pose if rag!=null and not rag.final_pose.is_empty() else actor.last_pose
			actor.set_meta("boxing_getup_source",settled.duplicate(true))
		var source: Dictionary=actor.get_meta("boxing_getup_source")
		var stand:=stance(clock,0.0,Vector3.FORWARD,0.0)
		var kneel:=stand.duplicate(true)
		kneel.hip.y=0.40
		kneel.shoulder=Vector3(0,0.83,-0.19)
		kneel.head=Vector3(0,1.09,-0.23)
		kneel.knees=[Vector3(-0.18,0.30,-0.31),Vector3(0.17,0.10,0.16)]
		kneel.ankles=[Vector3(-0.17,0.09,-0.30),Vector3(0.18,0.09,0.35)]
		kneel.hands=[Vector3(-0.28,0.13,-0.34),Vector3(0.24,0.62,-0.28)]
		var t: float=clampf(fighter.age/maxf(fighter.duration,0.001),0.0,1.0)
		# Roll to the side, brace on one palm, gather the legs, then stand.
		var brace:=kneel.duplicate(true)
		brace.hip=Vector3(0.12,0.24,0.12)
		brace.shoulder=Vector3(0.14,0.53,-0.13)
		brace.head=Vector3(0.12,0.72,-0.27)
		brace.knees=[Vector3(-0.15,0.23,-0.22),Vector3(0.20,0.11,0.24)]
		brace.ankles=[Vector3(-0.18,0.08,-0.40),Vector3(0.21,0.08,0.49)]
		brace.hands=[Vector3(-0.25,0.12,-0.28),Vector3(0.35,0.26,-0.08)]
		brace.twist=0.25
		brace=adapt_recovery(brace,source,1.0)
		kneel=adapt_recovery(kneel,source,0.55)
		var recovery: Dictionary
		if t<=0.000001:
			recovery=source.duplicate(true)
		elif t<0.28:
			recovery=actor.blend_targets(source,brace,smoothstep(0.0,0.28,t))
		elif t<0.60:
			recovery=actor.blend_targets(brace,kneel,smoothstep(0.28,0.60,t))
		else:
			recovery=actor.blend_targets(kneel,stand,smoothstep(0.60,1.0,t))
			var gait:=blend_gait({},stand.gait,smoothstep(0.80,1.0,t))
			recovery.gait=gait
		actor.motion_mode=-5
		if rag!=null and t>0.0:
			recovery=rag.drive(actor,recovery,dt,lerpf(0.32,1.0,smoothstep(0.0,1.0,t)))
		actor.draw_targets(recovery,muscles,-1,0,0.0)
		actor.show_weights(-1,0.0,Vector3.ZERO,Vector3.ZERO,false)
		return
	if actor.has_meta("boxing_getup_source"):
		actor.remove_meta("boxing_getup_source")
	var entering: bool=actor.motion_mode!=-4
	var key: int=int(fighter.state)*4+(1 if fighter.side>0 and fighter.state==Fighter.QUICK else 0)
	var previous_age: float=float(actor.get_meta("boxing_age",-1.0))
	var restarted: bool=fighter.state!=Fighter.IDLE and float(fighter.age)+0.0001<previous_age
	var changed: bool=entering or restarted or int(actor.get_meta("combat_pose_state",-1))!=key
	actor.set_meta("boxing_age",float(fighter.age))
	var origin: Vector3=actor.global_position
	var previous: Vector3=actor.get_meta("boxing_origin",origin)
	var displacement: Vector3=Vector3.ZERO if entering else origin-previous
	actor.set_meta("boxing_origin",origin)
	var direction: Vector3=actor.get_meta("boxing_direction",Vector3.FORWARD)
	if entering:
		direction=Vector3.FORWARD
	if displacement.length_squared()>0.000001:
		var wanted: Vector3=displacement.normalized().rotated(Vector3.UP,-actor.global_rotation.y)
		direction=wanted if changed and fighter.state==Fighter.DODGE else direction.lerp(wanted,1.0-exp(-maxf(dt,0.0)*19.0))
	actor.set_meta("boxing_direction",direction)
	var phase: float=0.0 if entering else float(actor.get_meta("boxing_phase",0.0))
	phase=fposmod(phase+minf(displacement.length(),0.15)/0.64,1.0)
	actor.set_meta("boxing_phase",phase)
	var speed: float=0.0 if entering else float(actor.get_meta("boxing_speed",0.0))
	speed=lerpf(speed,maxf(0.0,movement),1.0-exp(-maxf(dt,0.0)*(13.0 if movement>speed else 17.0)))
	if speed<0.005:
		speed=0.0
	actor.set_meta("boxing_speed",speed)
	var attacking: bool=fighter.state in [Fighter.QUICK,Fighter.HEAVY,Fighter.FINISH]
	if changed:
		actor.set_meta("combat_pose_state",key)
		actor.set_meta("combat_pose_from",actor.last_pose.duplicate(true))
		actor.set_meta("combat_pose_time",0.0)
		var anchors: Array=[]
		if attacking and not entering:
			anchors=actor.get_meta("boxing_last_feet",[]).duplicate()
		actor.set_meta("boxing_step_active",[false,false])
		actor.set_meta("boxing_anchors",anchors)
		if entering:
			actor.set_meta("boxing_reaction",Vector3.ZERO)
	actor.motion_mode=-4
	var guard: float=0.0 if entering else float(actor.get_meta("boxing_guard_weight",0.0))
	var goal: float=1.0 if fighter.guarding and fighter.state==Fighter.IDLE else 0.0
	guard=lerpf(guard,goal,1.0-exp(-maxf(dt,0.0)*(20.0 if goal>guard else 13.0)))
	actor.set_meta("boxing_guard_weight",guard)
	var reaction_zone: String=str(actor.get_meta("boxing_reaction_zone","head"))
	var target:=targets(fighter,clock,speed,direction,phase,guard,reaction_zone)
	var reference:=stance(clock,speed if fighter.state==Fighter.DODGE else 0.0,direction,phase)
	actor.set_meta("boxing_mocap",Motion.apply(target,fighter,direction,speed,guard,phase,clock,clip_time(fighter),reference))
	aim_strike(target,fighter,aim)
	var reaction: Vector3=actor.get_meta("boxing_reaction",Vector3.ZERO)
	if reaction.z>0.0:
		reaction.x+=maxf(dt,0.0)
		var impulse:=smoothstep(0.0,0.032,reaction.x)*(1.0-smoothstep(0.055,0.25,reaction.x))*reaction.z
		var blocked: bool=bool(actor.get_meta("boxing_blocked",false))
		if blocked:
			# The forearm path follows the incoming height; the head stays braced.
			if reaction_zone in ["head","neck"]:
				target.hip+=Vector3(0,-0.012,0.018)*impulse
				target.shoulder+=Vector3(reaction.y*0.018,-0.012,0.030)*impulse
				target.head+=Vector3(reaction.y*0.012,-0.018,0.023)*impulse
				for i in range(2):
					var side: float=-1.0 if i==0 else 1.0
					target.hands[i]=Vector3(target.hands[i])+Vector3(-side*0.025,0.035,0.055)*impulse
			elif reaction_zone in ["body","chest","hips"]:
				target.hip+=Vector3(0,-0.025,0.040)*impulse
				target.shoulder+=Vector3(reaction.y*0.012,-0.035,0.035)*impulse
				for i in range(2):
					var side: float=-1.0 if i==0 else 1.0
					target.hands[i]=Vector3(target.hands[i])+Vector3(-side*0.012,-0.035,0.050)*impulse
			else:
				target.hip+=Vector3(0,-0.010,0.020)*impulse
				target.shoulder+=Vector3(reaction.y*0.020,-0.012,0.035)*impulse
				target.head+=Vector3(reaction.y*0.010,-0.008,0.018)*impulse
			Motion.block_reaction(target,reaction.y,reaction.x/0.25,impulse,reaction_zone)
		else:
			match reaction_zone:
				"head","neck":
					# Head snaps first; the shoulders and pelvis lag behind.
					target.hip+=Vector3(reaction.y*0.018,-0.014,0.016)*impulse
					target.shoulder+=Vector3(reaction.y*0.055,-0.008,0.060)*impulse
					target.head+=Vector3(reaction.y*0.09,0.012,0.095)*impulse
					target.twist+=reaction.y*0.20*impulse
					target.gait.head_yaw+=reaction.y*0.16*impulse
					target.gait.pelvis_yaw+=reaction.y*0.08*impulse
				"body","chest","hips":
					# Absorb the shot through the core; keep the head comparatively stable.
					target.hip+=Vector3(reaction.y*0.025,-0.070,0.085)*impulse
					target.shoulder+=Vector3(reaction.y*0.035,-0.045,0.060)*impulse
					target.head+=Vector3(reaction.y*0.020,0.015,0.025)*impulse
					for i in range(2):
						var side: float=-1.0 if i==0 else 1.0
						target.hands[i]=Vector3(target.hands[i])+Vector3(-side*0.012,-0.045,0.045)*impulse
						target.gait.arm_poles[i]=Vector3(target.gait.arm_poles[i]).lerp(Vector3(side*0.16,-0.96,0.20),0.18*impulse)
				"arm":
					# Localize a forearm hit instead of recoiling the whole body.
					var struck_arm: int=0 if reaction.y<0.0 else 1
					target.hands[struck_arm]=Vector3(target.hands[struck_arm])+Vector3(-reaction.y*0.050,0.020,0.065)*impulse
					target.shoulder+=Vector3(reaction.y*0.035,-0.015,0.045)*impulse
					target.head+=Vector3(reaction.y*0.020,0.0,0.020)*impulse
				_:
					target.hip+=Vector3(reaction.y*0.018,-0.014,0.016)*impulse
					target.head+=Vector3(reaction.y*0.09,0.012,0.095)*impulse
					target.shoulder+=Vector3(reaction.y*0.055,-0.008,0.060)*impulse
					target.twist+=reaction.y*0.20*impulse
		if reaction.x>=0.25:
			reaction=Vector3.ZERO
		actor.set_meta("boxing_reaction",reaction)
	if fighter.state!=Fighter.STAGGER and Vector3(actor.get_meta("boxing_reaction",Vector3.ZERO)).z<=0.0:
		actor.set_meta("boxing_reaction_zone","")
	var model=actor.anatomical_model
	var loaded: bool=is_instance_valid(model) and model.loaded
	if loaded:
		model.update_growth(muscles)
		if attacking and fighter.state!=Fighter.FINISH:
			var anchors: Array=actor.get_meta("boxing_anchors",[])
			if anchors.size()==2:
				for i in range(2):
					var nominal: Vector3=target.ankles[i]
					var locked: Vector3=actor.to_local(Vector3(anchors[i]))
					var offset:=Vector3(locked.x-nominal.x,0,locked.z-nominal.z).limit_length(0.14)
					target.ankles[i]=nominal+offset*(1.0-smoothstep(0.74,1.0,clip_time(fighter)))
		elif fighter.state in [Fighter.IDLE,Fighter.DODGE]:
			lock_steps(actor,target,phase,speed,entering)
		separate_feet(target)
		ground_feet(actor,target,model)
	var elapsed: float=float(actor.get_meta("combat_pose_time",0.0))+maxf(dt,0.0)
	actor.set_meta("combat_pose_time",elapsed)
	var transition: float=0.105 if attacking else 0.125 if fighter.state==Fighter.STAGGER else 0.14 if fighter.state==Fighter.DODGE else 0.20
	if elapsed<transition:
		var start: Dictionary=actor.get_meta("combat_pose_from",{})
		var w:=smoothstep(0.0,transition,elapsed)*clampf(blend,0.0,1.0)
		var gait:=blend_gait(start.get("gait",{}),target.gait,w)
		target=actor.blend_targets(start,target,w)
		target.gait=gait
	if loaded:
		fit_rig(target,model)
		var rig=actor.get_meta("combat_ragdoll") if actor.has_meta("combat_ragdoll") else null
		if rig==null:
			rig=Ragdoll.new()
			rig.setup(actor,muscles)
			actor.set_meta("combat_ragdoll",rig)
		var motor:=lerpf(0.66,1.0,clampf(float(fighter.stamina)/maxf(float(fighter.max_stamina),1.0),0.0,1.0))
		if fighter.state==Fighter.STAGGER:
			motor*=0.42
		target=rig.drive(actor,target,dt,motor)
	actor.draw_targets(target,muscles,-1,0,0.0)
	var feet: Array=[]
	for ankle in target.ankles:
		feet.append(actor.to_global(Vector3(ankle)))
	actor.set_meta("boxing_last_feet",feet)
	actor.show_weights(-1,0.0,Vector3.ZERO,Vector3.ZERO,false)
