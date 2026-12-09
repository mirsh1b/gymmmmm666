extends RefCounted
# ACCAD / Ohio State University, CC BY 3.0. Converted joint tracks are
# committed alongside the game; no network or BVH parsing at runtime.
const DATA = "res://assets/combat/accad_tracks.json"
const Fighter = preload("res://combat_fighter.gd")
static var clips: Dictionary={}
static var attempted:=false

static func valid_clip(value: Variant) -> bool:
	if not value is Dictionary or not value.get("samples") is Array:
		return false
	var frames: Array=value.samples
	if frames.size()<2:
		return false
	for frame in frames:
		if not frame is Array or frame.size()!=33:
			return false
		for coordinate in frame:
			if not (coordinate is float or coordinate is int) or not is_finite(float(coordinate)):
				return false
	return true

static func load_tracks() -> Dictionary:
	if attempted:
		return clips
	attempted=true
	if not FileAccess.file_exists(DATA):
		push_warning("Combat capture asset missing; using authored animation")
		return clips
	var document: Variant=JSON.parse_string(FileAccess.get_file_as_string(DATA))
	if document is Dictionary and int(document.get("schema",0))==1 and document.get("clips") is Dictionary:
		# Validate only once. A damaged or partial capture falls back to
		# authored motion without breaking the remaining valid clips.
		for name in document.clips:
			if valid_clip(document.clips[name]):
				clips[name]=document.clips[name]
			else:
				push_warning("Ignoring malformed combat capture: "+str(name))
	return clips

static func sample(name: String,t: float,joint: int) -> Vector3:
	var library:=load_tracks()
	if not library.has(name) or joint<0 or joint>=11:
		return Vector3.ZERO
	var frames: Array=library[name].samples
	var x:=clampf(t,0.0,1.0)*float(frames.size()-1)
	var i:=mini(int(x),frames.size()-2)
	var n:=joint*3
	var a:=sample_vector(frames[maxi(0,i-1)],n)
	var b:=sample_vector(frames[i],n)
	var c:=sample_vector(frames[i+1],n)
	var d:=sample_vector(frames[mini(frames.size()-1,i+2)],n)
	var u:=x-float(i)
	var u2:=u*u
	var u3:=u2*u
	# Bounded cubic interpolation removes velocity steps at 25-key boundaries.
	# Clamp each component to the adjacent source samples to avoid overshoot.
	var value:=0.5*((2.0*b)+(-a+c)*u+(2.0*a-5.0*b+4.0*c-d)*u2+(-a+3.0*b-3.0*c+d)*u3)
	return Vector3(clampf(value.x,minf(b.x,c.x),maxf(b.x,c.x)),clampf(value.y,minf(b.y,c.y),maxf(b.y,c.y)),clampf(value.z,minf(b.z,c.z),maxf(b.z,c.z)))*0.001

static func sample_vector(row: Array,n: int) -> Vector3:
	return Vector3(float(row[n]),float(row[n+1]),float(row[n+2]))

# Heavy-shot variation is driven by the existing deterministic attack counter.
# It is presentation only: contact still uses the same right-hand collision.
static func heavy_style(fighter) -> int:
	return posmod(maxi(0,int(fighter.attacks_started)-1),3)

# Select by action and direction, without changing damage, AI or input.
static func select(fighter,travel: Vector3,speed: float,guard: float,phase: float) -> String:
	if fighter.state==Fighter.QUICK:
		return "jab_left" if fighter.side<0 else "cross_right"
	if fighter.state==Fighter.HEAVY:
		match heavy_style(fighter):
			1: return "upper_cut_right"
			2: return "body_hook_right"
		return "hook_right"
	if fighter.state==Fighter.DODGE:
		if absf(travel.x)>0.42:
			return "dodge_left" if travel.x<0.0 else "dodge_right"
		return "duck_left" if travel.z<0.0 else "duck_right"
	if fighter.state!=Fighter.IDLE:
		return ""
	if speed>0.25:
		if absf(travel.x)>absf(travel.z):
			return "side_step_left" if travel.x<0.0 else "side_step_right"
		if travel.z<0.0:
			return "quick_advance" if speed>1.7 else "advance"
		return "quick_retreat" if speed>1.7 else "retreat"
	if guard>0.05:
		return "block_middle_high"
	return "bounce"

# A bounded residual layer preserves authored hit timing, planted feet and
# the anatomical IK fit. Capture trajectories are normalized to the source
# baseline; they are not absolute positions or world/root translations.
static func apply_track(p: Dictionary,name: String,t: float,weight: float,upper_only: bool=false) -> void:
	if name.is_empty() or not load_tracks().has(name) or weight<=0.0:
		return
	var w:=clampf(weight,0.0,1.0)
	var pelvis:=sample(name,t,0).limit_length(0.10)*w
	p.hip+=pelvis
	p.shoulder+=sample(name,t,1).limit_length(0.12)*w
	p.head+=sample(name,t,2).limit_length(0.13)*w
	for i in range(2):
		p.hands[i]=Vector3(p.hands[i])+sample(name,t,7+i).limit_length(0.16)*w
		var bend:=sample(name,t,9+i)-sample(name,t,1)
		var pole: Vector3=p.gait.arm_poles[i]
		var corrected:=pole+bend.limit_length(0.25)*w
		if corrected.length_squared()>0.0001:
			p.gait.arm_poles[i]=corrected.normalized()
		if not upper_only:
			p.knees[i]=Vector3(p.knees[i])+sample(name,t,3+i).limit_length(0.10)*w
			p.ankles[i]=Vector3(p.ankles[i])+sample(name,t,5+i).limit_length(0.06)*w

# Retarget recorded body and elbow motion onto the authored contact-aware
# reference. The source bank stores baseline-relative deltas, not absolute
# skeleton poses; the reference must remain available for safe reach limits.
static func apply_contact_motion(p: Dictionary,reference: Dictionary,name: String,t: float,fighter,phase: float,speed: float) -> void:
	var action: int=fighter.state
	var attacking: bool=action in [Fighter.QUICK,Fighter.HEAVY]
	var dodging: bool=action==Fighter.DODGE
	var active:=sin(PI*clampf(t,0.0,1.0))
	var w:=0.58*active if attacking else (0.50*active if dodging else 0.38)
	var impact_lock:=smoothstep(0.24,0.43,t)*(1.0-smoothstep(0.48,0.67,t)) if attacking else 0.0
	for j in range(3):
		var key: String=["hip","shoulder","head"][j]
		var old: Vector3=p[key]
		var base: Vector3=reference[key]
		var measured:=base+sample(name,t,j).limit_length([0.13,0.18,0.19][j])
		var target:=old.lerp(measured,w*(1.0-0.64*impact_lock))
		p[key]=old+(target-old).limit_length(0.055 if attacking else 0.065)
	for i in range(2):
		var striking: bool=attacking and i==(0 if action==Fighter.QUICK and fighter.side<0 else 1)
		var hand: Vector3=p.hands[i]
		var captured_hand: Vector3=Vector3(reference.hands[i])+sample(name,t,7+i).limit_length(0.34)
		# The contact key is not altered. Outside impact, the real recorded
		# chamber and recovery shape the fist path; the other hand stays near guard.
		var hand_weight:=w*(1.0-impact_lock) if striking else w*0.52
		var candidate:=hand.lerp(captured_hand,hand_weight)
		var hand_limit: float=0.035
		if striking:
			hand_limit=0.12 if name in ["upper_cut_right","body_hook_right"] else 0.075
		p.hands[i]=hand+(candidate-hand).limit_length(hand_limit)
		var pole: Vector3=p.gait.arm_poles[i]
		var captured_elbow:=sample(name,t,9+i)-sample(name,t,1)
		var adjusted:=pole+captured_elbow.limit_length(0.33)*w*1.6
		if adjusted.length_squared()>0.0001:
			p.gait.arm_poles[i]=adjusted.normalized()
		var knee: Vector3=p.knees[i]
		var measured_knee: Vector3=Vector3(reference.knees[i])+sample(name,t,3+i).limit_length(0.13)
		p.knees[i]=knee+(knee.lerp(measured_knee,w)-knee).limit_length(0.055)
		# Preserve both planted feet on punches, and the support foot during
		# locomotion. Only the free swing can inherit a capture displacement.
		var cycle:=fposmod(phase+float(i)*0.5,1.0)
		if not attacking and speed>0.25 and cycle>0.61:
			var swing:=sin(PI*clampf((cycle-0.61)/0.39,0.0,1.0))
			var ankle: Vector3=p.ankles[i]
			ankle+=sample(name,t,5+i).limit_length(0.055)*w*swing*swing
			ankle.y=maxf(0.074,ankle.y)
			p.ankles[i]=ankle

# The locomotion bank contains discrete recorded directions and speeds.
# Blend the residuals by continuous velocity, keeping the support foot
# unchanged. This avoids clip snapping at diagonal/reversal boundaries.
static func step_weights(travel: Vector3,speed: float) -> Dictionary:
	var movement:=smoothstep(0.10,0.65,speed)
	var x:=absf(travel.x)
	var z:=absf(travel.z)
	var total:=maxf(x+z,0.0001)
	var lateral:=x/total
	var longitudinal:=z/total
	var fast:=smoothstep(1.25,2.1,speed)
	var forward: String="advance" if travel.z<=0.0 else "retreat"
	var quick: String="quick_advance" if travel.z<=0.0 else "quick_retreat"
	var side: String="side_step_left" if travel.x<0.0 else "side_step_right"
	return {side:movement*lateral,forward:movement*longitudinal*(1.0-fast),quick:movement*longitudinal*fast}

static func apply_step_track(p: Dictionary,name: String,phase: float,weight: float) -> void:
	if weight<=0.0001 or not load_tracks().has(name):
		return
	apply_track(p,name,phase,weight,true)
	for i in range(2):
		var cycle:=fposmod(phase+float(i)*0.5,1.0)
		var swing:=sin(PI*clampf((cycle-0.61)/0.39,0.0,1.0))
		var envelope:=swing*swing
		p.knees[i]=Vector3(p.knees[i])+sample(name,phase,3+i).limit_length(0.10)*weight
		if cycle>0.61:
			var foot: Vector3=p.ankles[i]
			foot+=sample(name,phase,5+i).limit_length(0.055)*weight*envelope
			foot.y=maxf(0.074,foot.y)
			p.ankles[i]=foot

static func apply_locomotion(p: Dictionary,travel: Vector3,speed: float,guard: float,phase: float,clock: float) -> void:
	var weights:=step_weights(travel,speed)
	var moving:=0.0
	for name in weights:
		var w: float=weights[name]
		moving+=w
		apply_step_track(p,str(name),phase,0.28*w*(1.0-0.30*guard))
	var still:=1.0-clampf(moving,0.0,1.0)
	apply_track(p,"bounce",fposmod(clock*0.65,1.0),0.18*(1.0-guard)*still,true)
	apply_track(p,"block_middle_high",0.45,0.24*guard,true)

static func block_reaction(p: Dictionary,side: float,phase: float,weight: float,zone: String="guard") -> void:
	# Match the forearm path to the actual incoming height. Feet and strike
	# timing remain untouched; only the presentation layer changes.
	var height: String="middle"
	if zone in ["head","neck"]:
		height="high"
	elif zone in ["body","hips"]:
		height="low"
	var name: String="block_left_%s" % height if side<0.0 else "block_right_%s" % height
	apply_track(p,name,clampf(phase,0.0,1.0),0.28*clampf(weight,0.0,1.0),true)

static func apply(p: Dictionary,fighter,travel: Vector3,speed: float,guard: float,phase: float,clock: float,attack_phase: float,reference: Dictionary={}) -> String:
	var name:=select(fighter,travel,speed,guard,phase)
	if name.is_empty() or not load_tracks().has(name):
		return ""
	var t:=phase
	var w:=0.22
	var upper_only:=false
	if fighter.state in [Fighter.QUICK,Fighter.HEAVY]:
		t=attack_phase
		# Keep the already-tested fist arc at contact; capture adds torso
		# rotation/weight transfer and smaller variations in the wrists.
		w=0.25
		upper_only=true
	elif fighter.state==Fighter.DODGE:
		t=clampf(float(fighter.age)/maxf(float(fighter.duration),0.001),0.0,1.0)
		w=0.18
	elif speed<=0.25:
		t=0.45 if guard>0.05 else fposmod(clock*0.65,1.0)
		w=0.18*guard if guard>0.05 else 0.13
		upper_only=true
	if not reference.is_empty() and fighter.state in [Fighter.QUICK,Fighter.HEAVY,Fighter.DODGE]:
		apply_contact_motion(p,reference,name,t,fighter,phase,speed)
	elif fighter.state==Fighter.IDLE:
		apply_locomotion(p,travel,speed,guard,phase,clock)
	else:
		apply_track(p,name,t,w,upper_only)
	return name
