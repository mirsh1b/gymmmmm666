extends Node3D
# Original procedural foley. No external recordings, downloads or licences.
# Finite PCM samples are made once per session; playback is spatial and
# pitch-varied. Audio is cosmetic and never changes gameplay statistics.
const RATE = 32000
const TAU_F = 6.28318530718
var rng := RandomNumberGenerator.new()
var samples := {}
var ambience: AudioStreamPlayer
var rain_bed: AudioStreamPlayer
var city_bed: AudioStreamPlayer
var listener: Vector3=Vector3.ZERO
var environment_zone: String="workout"
var previous_support: Array[bool]=[false,false]
var step_initialized: bool=false
var contact_count: int=0
var resident_contact_count: int=0
var resident_contacts: Dictionary={}
var resident_foley: Dictionary={}
var resident_breath_count: int=0
var resident_equipment_count: int=0
var resident_voice_start:=8
var emitters: Array[AudioStreamPlayer3D] = []
var bird_timer := 2.0
var traffic_timer := 5.0
var breath_timer := 0.0
var step_distance := 0.0
var muted := false
var daylight: float = 1.0
var weather_mode: int = 0
var creak_timer: float = 0.0
var last_load: float = 0.0
static var shared_samples: Dictionary = {}
static var wind_stream: AudioStreamWAV
static var rain_stream: AudioStreamWAV
static var city_stream: AudioStreamWAV

func _ready() -> void:
	rng.randomize()
	if shared_samples.is_empty():
		build_samples()
	samples=shared_samples
	ambience = AudioStreamPlayer.new()
	ambience.stream = wind_stream
	ambience.volume_db = -25.0
	add_child(ambience)
	ambience.play()
	rain_bed=loop_player(rain_stream,-70.0)
	city_bed=loop_player(city_stream,-28.0)
	var native_audio:=not OS.has_feature("web") and DisplayServer.get_name()!="headless"
	for i in range(24 if native_audio else 12):
		var player := AudioStreamPlayer3D.new()
		player.unit_size = 3.0
		player.max_distance = 55.0
		player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		player.max_db = 0.0
		add_child(player)
		emitters.append(player)

func loop_player(stream: AudioStreamWAV,db: float) -> AudioStreamPlayer:
	var player:=AudioStreamPlayer.new()
	player.stream=stream
	player.volume_db=db
	add_child(player)
	player.play()
	return player

func build_samples() -> void:
	for kind in ["step_rubber","step_concrete","grip","metal","landing","breath","bird","traffic","cloth","bar_creak","plate_clink","night_insects","step_asphalt","step_grass","step_wet","step_snow"]:
		var variants: Array[AudioStreamWAV] = []
		for i in range(3 if kind in ["step_rubber","step_concrete","metal","breath","bird","bar_creak","plate_clink","step_asphalt","step_grass","step_wet","step_snow"] else 1):
			variants.append(make_sample(kind, i))
		shared_samples[kind] = variants
	wind_stream=make_sample("wind",0)
	rain_stream=make_sample("rain_bed",0)
	city_stream=make_sample("city_bed",0)

func make_sample(kind: String, variant: int) -> AudioStreamWAV:
	var duration := 0.26
	match kind:
		"wind": duration = 9.0
		"rain_bed": duration=5.0
		"city_bed": duration=7.0
		"traffic": duration = 4.8
		"bird": duration = 0.86 + float(variant) * 0.12
		"metal": duration = 0.58
		"bar_creak": duration = 0.45+variant*0.08
		"plate_clink": duration = 0.82
		"night_insects": duration = 1.6
		"landing": duration = 0.42
		"breath": duration = 0.68 + float(variant) * 0.10
		"cloth": duration = 0.35
		"grip": duration = 0.19
		"step_rubber","step_concrete","step_asphalt","step_grass","step_wet","step_snow": duration = 0.24 + float(variant) * 0.025
	var count := int(duration * RATE)
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	var slow := 0.0
	var mid := 0.0
	var fast := 0.0
	var phase := 0.0
	for i in range(count):
		var t := float(i) / RATE
		var u := t / duration
		var noise := rng.randf_range(-1.0, 1.0)
		slow = lerpf(slow, noise, 0.008)
		mid = lerpf(mid, noise, 0.075)
		fast = lerpf(fast, noise, 0.36)
		var high := noise - fast
		var sample := 0.0
		match kind:
			"wind":
				var gust := 0.75 + 0.17 * sin(TAU_F * 2.0 * u) + 0.08 * sin(TAU_F * 5.0 * u)
				sample = (slow * 1.45 + mid * 0.27 + high * 0.035) * gust * 0.65
			"rain_bed":
				var hiss: float=0.16*(fast-mid)+0.085*high+0.22*mid
				var tick: float=0.17*high if absf(noise)>0.98 else 0.0
				sample=(hiss+tick)*(0.88+0.12*sin(TAU_F*3.0*u))
			"city_bed":
				sample=(slow*0.78+mid*0.17+sin(TAU_F*57.0*t)*0.014+sin(TAU_F*83.0*t)*0.009)*(0.88+0.12*sin(TAU_F*2.0*u))
			"traffic":
				var drive := sin(PI * u)
				phase += TAU_F * (65.0 + 34.0 * drive - 23.0 * u) / RATE
				sample = (slow * 0.9 + mid * 0.21 + sin(phase) * 0.035 + sin(phase * 2.0) * 0.016) * drive * drive
			"bird":
				var chirp := u * (3.0 if variant == 1 else 2.0)
				var local := fposmod(chirp, 1.0)
				var gate := sin(PI * clampf(local / 0.64, 0.0, 1.0))
				var hz := 2150.0 + float(variant) * 310.0 + 1250.0 * sin(local * PI) - 460.0 * local
				phase += TAU_F * hz / RATE
				sample = (sin(phase) * 0.32 + sin(phase * 2.0) * 0.036 + high * 0.013) * gate * gate
			"bar_creak":
				var envelope: float=pow(sin(PI*u),1.2)
				phase+=TAU_F*(170.0+variant*36.0+90.0*sin(PI*u)+45.0*sin(TAU_F*4.0*u))/RATE
				sample=(sin(phase)*0.095+sin(phase*2.43)*0.045+mid*0.25+high*0.035)*envelope*(0.65+0.35*sin(TAU_F*16.0*t))
			"plate_clink":
				var t2: float=maxf(0.0,t-0.065)
				var attack: float=exp(-t*75.0)+(exp(-t2*90.0)*(1.0 if t>=0.065 else 0.0)*0.46)
				sample=(sin(TAU_F*(310.0+variant*17.0)*t)*0.19+sin(TAU_F*(811.0+variant*41.0)*t)*0.13+sin(TAU_F*1627.0*t)*0.075)*exp(-t*8.0)+(mid*0.33+high*0.16)*attack
			"night_insects":
				var pulse: float=pow(maxf(0.0,sin(TAU_F*6.0*t)),5.0)*sin(PI*u)
				sample=(sin(TAU_F*3370.0*t)*0.11+sin(TAU_F*3510.0*t)*0.055)*pulse
			"metal":
				var ring := sin(TAU_F * (387.0 + variant * 19.0) * t) * 0.15 * exp(-t * 13.0)
				ring += sin(TAU_F * (927.0 + variant * 45.0) * t) * 0.10 * exp(-t * 19.0)
				ring += sin(TAU_F * 1743.0 * t) * 0.065 * exp(-t * 32.0)
				ring += sin(TAU_F * 2821.0 * t) * 0.035 * exp(-t * 40.0)
				sample = ring + (high * 0.23 + mid * 0.24) * exp(-t * 100.0)
				sample += sin(TAU_F * 142.0 * t) * 0.13 * exp(-t * 35.0)
			"step_rubber","step_concrete","step_asphalt","step_grass","step_wet","step_snow","landing":
				var hard := kind in ["step_concrete","step_asphalt"]
				var heavy := kind == "landing"
				var thump := sin(TAU_F * (67.0 + variant * 10.0) * t) * exp(-t * (24.0 if heavy else 39.0))
				var heel := exp(-t * 36.0)
				var toe := exp(-absf(t - 0.095) * 42.0)
				sample = thump * (0.50 if heavy else 0.28) + mid * (0.55 if hard else 0.35) * (heel + toe * 0.35)
				sample += high * (0.20 if hard else 0.055) * (heel + toe * 0.45)
				if kind=="step_asphalt":
					sample+=high*0.14*exp(-absf(t-0.032)*28.0)
				elif kind=="step_grass":
					sample=sample*0.48+(fast-mid)*0.48*sin(PI*u)*exp(-u*2.0)
				elif kind=="step_wet":
					sample=sample*0.52+(fast-mid)*0.65*exp(-absf(t-0.045)*24.0)
				elif kind=="step_snow":
					sample=sample*0.42+mid*0.62*sin(PI*u)*(0.65+0.35*sin(TAU_F*47.0*t))
			"breath":
				var air := pow(sin(PI * u), 1.7)
				var flutter := 0.78 + 0.16 * sin(TAU_F * 17.0 * t) + 0.06 * sin(TAU_F * 29.0 * t)
				sample = (mid * 0.85 + (fast - mid) * 0.30 + high * 0.035 + slow * 0.13) * air * flutter
			"grip","cloth":
				var envelope := sin(PI * u) * exp(-u * 1.1)
				sample = (mid * 0.32 + (fast - mid) * 0.30 + high * 0.11) * envelope * (0.7 + 0.3 * sin(TAU_F * 21.0 * t))
		# Fade endpoints to suppress clicks, including loop seam.
		var edge := 0.004
		var fade := minf(1.0, minf(t / edge, (duration - t) / edge))
		pcm.encode_s16(i * 2, roundi(clampf(sample * (1.0 if kind in ["wind","rain_bed","city_bed"] else fade), -0.97, 0.97) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = false
	if kind in ["wind","rain_bed","city_bed"]:
		# Overlap-add the last 0.35 s and the beginning, then start the
		# loop after the overlapped head. No periodic silence at the seam.
		var overlap: int=int(RATE*0.35)
		for n in range(overlap):
			var q: float=smoothstep(0.0,1.0,float(n)/float(overlap-1))
			var tail: int=(count-overlap+n)*2
			var sample: float=lerpf(float(pcm.decode_s16(tail)),float(pcm.decode_s16(n*2)),q)
			pcm.encode_s16(tail,roundi(sample))
		pcm=pcm.slice(overlap*2)
		stream.loop_mode=AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin=0
		stream.loop_end=count-overlap
	stream.data = pcm
	return stream

func play_at(kind: String, point: Vector3, volume: float = -12.0, pitch: float = 1.0, resident: bool=false) -> void:
	if muted or not samples.has(kind):
		return
	# Ambient calls cannot consume the final four reserved foley voices.
	var background: bool=kind in ["bird","traffic","night_insects"]
	var limit: int=8 if background else (emitters.size()-4 if resident else emitters.size())
	var start: int=resident_voice_start if resident and emitters.size()>12 else 0
	for i in range(start,limit):
		var player: AudioStreamPlayer3D=emitters[i]
		if player.playing:
			continue
		var variants: Array = samples[kind]
		player.stream = variants[rng.randi_range(0, variants.size() - 1)]
		# Every pooled voice gets fresh spatial parameters on reuse.
		player.unit_size = 1.5 if kind=="breath" else (2.4 if resident else 3.0)
		player.max_distance = 13.0 if kind=="breath" else (24.0 if resident else 55.0)
		player.attenuation_filter_cutoff_hz=4500.0 if resident else 10000.0
		player.global_position = point
		player.volume_db = volume
		player.pitch_scale = pitch * rng.randf_range(0.92, 1.08)
		player.play()
		return

func set_muted(value: bool) -> void:
	muted = value
	if is_instance_valid(ambience):
		ambience.stream_paused = value
	if is_instance_valid(rain_bed):
		rain_bed.stream_paused=value
		city_bed.stream_paused=value
	if value:
		for player in emitters:
			player.stop()

func walk(dt: float, speed: float, position: Vector3) -> void:
	if speed <= 0.01:
		step_distance = 0.0
		return
	step_distance += speed * dt
	if step_distance >= 0.62:
		step_distance -= 0.62
		var rubber := absf(position.x) < 5.0 and position.z > -2.5 and position.z < 4.0
		play_at("step_rubber" if rubber else "step_concrete", position + Vector3(0,0.06,0), -11.0)

func footstep_kind(surface: String) -> String:
	if weather_mode==2:
		return "step_snow"
	if weather_mode==1 and surface!="grass":
		return "step_wet"
	return "step_"+surface

# Match the visible stance transition instead of an unrelated fixed
# stride length. Preserve the old walk() method for external callers.
func walk_pose(actor,speed: float,park) -> void:
	if speed<0.20 or actor.motion_mode!=-1:
		step_initialized=false
		return
	var supports: Array=actor.gait_was_support
	if not step_initialized:
		for i in range(2):
			previous_support[i]=bool(supports[i])
		step_initialized=true
		return
	for i in range(2):
		var on_floor: bool=bool(supports[i])
		if on_floor and not previous_support[i]:
			var point: Vector3=actor.to_global(Vector3(actor.last_pose.ankles[i]))
			contact_count+=1
			var kind: String=footstep_kind(park.surface_at(point))
			play_at(kind,point,-14.0+clampf(speed/4.0,0.0,1.0)*5.0)
		previous_support[i]=on_floor

# Each resident has its own support latch. Unlike a distance-based
# step timer, this uses the same solved foot contacts as the player.
func resident_walk_pose(actor,id: int,speed: float,park) -> void:
	var position: Vector3=actor.global_position
	if speed<0.20 or actor.motion_mode!=-1 or position.distance_to(listener)>22.0 or actor.last_pose.is_empty():
		resident_contacts.erase(id)
		return
	var supports: Array=actor.gait_was_support
	var prior: Dictionary=resident_contacts.get(id,{})
	resident_contacts[id]={"position":position,"supports":supports.duplicate()}
	if prior.is_empty() or position.distance_to(Vector3(prior.position))>1.5:
		return
	for side in range(2):
		if bool(supports[side]) and not bool(prior.supports[side]):
			var point: Vector3=actor.to_global(Vector3(actor.last_pose.ankles[side]))
			resident_contact_count+=1
			play_at(footstep_kind(park.surface_at(point)),point,-20.0+clampf(speed/4.0,0.0,1.0)*5.0,1.0,true)

# Local presentation only: snapshot-derived equipment contacts and recovery
# breaths. No network fields, progression, or NPC decisions are changed.
func resident_training_foley(id: int,state: Array,phase: String,point: Vector3,head: Vector3,dt: float) -> void:
	var mounted: bool=int(state[4])==1 and float(state[12])>=0.95
	var exercise: int=int(state[5])
	var reps: int=int(state[17])
	var prev: Dictionary=resident_foley.get(id,{})
	var was_mounted: bool=bool(prev.get("mounted",false))
	var same: bool=was_mounted and mounted and int(prev.get("exercise",-1))==exercise
	var recovery: float=maxf(0.0,float(prev.get("recovery",0.0))-dt)
	var breath: float=maxf(0.0,float(prev.get("breath",0.2+float(id%7)*0.13))-dt)
	if mounted and phase=="train" and int(state[11])==0:
		recovery=8.0
	if not prev.is_empty() and mounted and not was_mounted:
		play_at("grip" if exercise not in [1,6,14,15,16] else "cloth",point,-21.0,1.0,true)
		resident_equipment_count+=1
	elif same and reps>int(prev.get("reps",reps)):
		play_at("plate_clink" if exercise==6 or float(state[9])>0.0 else "cloth",point,-20.0,1.0,true)
		resident_equipment_count+=1
	if breath<=0.0 and (recovery>0.0 or phase=="train"):
		breath=rng.randf_range(1.2,2.1) if mounted else rng.randf_range(2.0,3.0)
		play_at("breath",head,-18.0 if mounted else -23.0,0.94+float(id%5)*0.035,true)
		resident_breath_count+=1
	resident_foley[id]={"mounted":mounted,"exercise":exercise,"reps":reps,"recovery":recovery,"breath":breath}

func update_residents(actors: Array,park,dt: float=0.016667) -> void:
	for i in range(actors.size()):
		var resident=actors[i]
		if not is_instance_valid(resident) or not resident.visible or not is_instance_valid(resident.actor) or resident.snapshot.size()!=19:
			resident_contacts.erase(i)
			resident_foley.erase(i)
			continue
		var point: Vector3=resident.actor.global_position
		if point.distance_to(listener)<=22.0:
			var head: Vector3=point+Vector3(0,1.6,0)
			var equipment: Vector3=point+Vector3(0,1.1,0)
			var pose: Dictionary=resident.actor.last_pose
			if not pose.is_empty():
				head=resident.actor.to_global(Vector3(pose.head))
				equipment=resident.actor.to_global((Vector3(pose.hands[0])+Vector3(pose.hands[1]))*0.5)
			resident_training_foley(i,resident.snapshot,str(resident.social_state.get("phase","")),equipment,head,dt)
		else:
			resident_foley.erase(i)
		if int(resident.snapshot[4])==1:
			resident_contacts.erase(i)
		else:
			resident_walk_pose(resident.actor,i,resident.visual_speed,park)
	for id in resident_contacts.keys():
		if int(id)>=actors.size():
			resident_contacts.erase(id)
	for id in resident_foley.keys():
		if int(id)>=actors.size():
			resident_foley.erase(id)

func exert(dt: float, position: Vector3, effort: bool, fatigue: float) -> void:
	breath_timer = maxf(0.0, breath_timer - dt)
	if breath_timer > 0.0:
		return
	if effort or fatigue > 18.0:
		var strain := clampf(fatigue / 100.0, 0.0, 1.0)
		breath_timer = lerpf(2.5, 0.85, strain) * rng.randf_range(0.85,1.15)
		play_at("breath", position, lerpf(-22.0,-11.0,strain), 1.0 if effort else 0.88)

func set_environment(light: float,weather: int,position: Vector3=Vector3.ZERO,zone: String="workout") -> void:
	listener=position
	environment_zone=zone
	daylight=clampf(light,0.0,1.0)
	weather_mode=weather
	# Mix levels are updated smoothly in _process, not snapped every frame.

func loaded_bar(dt: float,point: Vector3,load: float,gripped: bool) -> void:
	creak_timer=maxf(0.0,creak_timer-dt)
	if not gripped:
		last_load=0.0
		return
	var change: float=absf(load-last_load)
	last_load=load
	if creak_timer<=0.0 and (change>0.018 or load>0.65):
		creak_timer=rng.randf_range(0.62,1.25)
		play_at("bar_creak",point,-19.0+clampf(load,0.0,1.0)*5.0)

func _process(dt: float) -> void:
	if muted:
		return
	var mix: float=1.0-exp(-dt*2.5)
	var park_quiet: float=7.0 if environment_zone=="peace_park" else 0.0
	var indoor: float=7.0 if environment_zone=="gym" else 0.0
	ambience.volume_db=lerpf(ambience.volume_db,lerpf(-30.0,-23.0,daylight)+(4.0 if weather_mode==1 else 0.0)-indoor,mix)
	rain_bed.volume_db=lerpf(rain_bed.volume_db,-22.0-indoor if weather_mode==1 else -70.0,mix)
	city_bed.volume_db=lerpf(city_bed.volume_db,lerpf(-37.0,-29.0,daylight)-park_quiet-indoor,mix)
	bird_timer -= dt
	traffic_timer -= dt
	if bird_timer <= 0.0:
		bird_timer = rng.randf_range(3.5,11.0) if daylight>0.4 else rng.randf_range(8.0,17.0)
		if weather_mode!=1:
			play_at("bird" if daylight>0.4 else "night_insects",listener+Vector3(rng.randf_range(-11.0,11.0),2.8,rng.randf_range(-10.0,8.0)),-21.0 if daylight>0.4 else -27.0)
	if traffic_timer <= 0.0:
		traffic_timer = rng.randf_range(9.0,22.0) if daylight>0.4 else rng.randf_range(22.0,50.0)
		play_at("traffic", listener+Vector3(rng.randf_range(-12.0,12.0),0.3,-13.0), -15.0-park_quiet-indoor)
