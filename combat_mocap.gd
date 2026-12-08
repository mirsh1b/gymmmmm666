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
	var a: Array=frames[i]
	var b: Array=frames[i+1]
	var n:=joint*3
	return Vector3(float(a[n]),float(a[n+1]),float(a[n+2])).lerp(Vector3(float(b[n]),float(b[n+1]),float(b[n+2])),x-float(i))*0.001

# Select by action and direction, without changing damage, AI or input.
static func select(fighter,travel: Vector3,speed: float,guard: float,phase: float) -> String:
	if fighter.state==Fighter.QUICK:
		return "jab_left" if fighter.side<0 else "cross_right"
	if fighter.state==Fighter.HEAVY:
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

static func apply(p: Dictionary,fighter,travel: Vector3,speed: float,guard: float,phase: float,clock: float,attack_phase: float) -> String:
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
	# Vary the residual motion by style without moving the timed contact.
	# Neutral player/reference poses retain the original weight.
	if fighter.visual_family>=0:
		var factor: float=0.90+float(fighter.visual_family)*0.05
		if fighter.state in [Fighter.QUICK,Fighter.HEAVY]:
			var contact_fade: float=1.0-smoothstep(0.12,0.34,t)*(1.0-smoothstep(0.59,0.82,t))
			factor=lerpf(1.0,factor,contact_fade)
		w*=factor
	apply_track(p,name,t,w,upper_only)
	return name
