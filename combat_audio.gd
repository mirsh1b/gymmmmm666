extends Node3D
# Original, layered mono foley; cached samples, positional voices, no assets
# or third-party licenses. Separate from ambient/training audio.
const RATE = 32000
const VOICES = 12
const KINDS = ["quick","heavy","guard","swing","dodge","fall","step","breath","ko","round"]
var samples: Dictionary = {}
var pool: Array[AudioStreamPlayer3D] = []
var priorities: Array[int] = []
var rng := RandomNumberGenerator.new()
var muted := false
var events: Dictionary = {}
var step_distance := [0.0,0.0]
var breath_delay := [0.0,0.0]

func _ready() -> void:
	rng.randomize()
	for kind in KINDS:
		var variants: Array[AudioStreamWAV] = []
		for i in range(4 if kind in ["quick","heavy","guard","swing","step"] else 3):
			variants.append(make_sample(kind,i))
		samples[kind] = variants
	for i in range(VOICES):
		var voice := AudioStreamPlayer3D.new()
		voice.unit_size = 3.8
		voice.max_distance = 22.0
		voice.max_db = -2.0
		voice.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(voice)
		pool.append(voice)
		priorities.append(0)

static func make_sample(kind: String, variant: int) -> AudioStreamWAV:
	var random := RandomNumberGenerator.new()
	random.seed = 98371+variant*1021+KINDS.find(kind)*7919
	var length := 0.26
	match kind:
		"quick": length = 0.17
		"heavy": length = 0.25
		"guard": length = 0.19
		"swing": length = 0.20
		"dodge": length = 0.30
		"fall": length = 0.48
		"step": length = 0.20
		"breath": length = 0.48
		"ko": length = 0.36
		"round": length = 0.58
	length += variant*0.006
	var count := roundi(length*RATE)
	var values := PackedFloat32Array()
	values.resize(count)
	var slow := 0.0
	var mid := 0.0
	var fast := 0.0
	var phase := 0.0
	var peak := 0.001
	var variant_pitch := 1.0+float(variant-1)*0.07
	for i in range(count):
		var t := float(i)/RATE
		var u := t/length
		var n := random.randf_range(-1.0,1.0)
		slow = lerpf(slow,n,0.035)
		mid = lerpf(mid,n,0.12)
		fast = lerpf(fast,n,0.42)
		var high := n-fast
		var band := fast-slow
		var sample := 0.0
		match kind:
			"quick","heavy","ko":
				var weight := 1.0 if kind=="quick" else (1.45 if kind=="heavy" else 1.7)
				var hz := (116.0/weight+55.0*exp(-t*48.0))*variant_pitch
				phase += TAU*hz/RATE
				var low := (sin(phase)+sin(phase*1.83)*0.23)*exp(-t*(38.0/weight))
				var crack := (high*0.48+band*0.70)*exp(-t*(115.0/weight))
				var slap := band*0.46*exp(-absf(t-0.012)*82.0)
				var tail := (slow*0.55+mid*0.22)*exp(-t*22.0)
				sample = low*(0.57 if kind=="quick" else 0.83)+crack+slap+tail
				if kind!="quick":
					var impact_body := sin(TAU*62.0*variant_pitch*t)*0.24*exp(-t*32.0)
					sample+=impact_body
				if kind=="ko":
					sample += sin(TAU*48.0*t)*0.17*exp(-t*15.0)
			"guard":
				var snap := (band*0.85+high*0.22)*exp(-t*82.0)
				var pad := sin(TAU*143.0*variant_pitch*t)*0.25*exp(-t*48.0)
				sample = snap+pad+mid*0.40*exp(-absf(t-0.035)*35.0)
			"swing","dodge":
				var env := pow(maxf(0.0,sin(PI*u)),2.0)*exp(-u*0.75)
				var sweep := lerpf(mid,band,smoothstep(0.1,0.7,u))
				sample = (sweep*0.83+high*0.16)*env
				if kind=="dodge":
					sample += mid*0.22*sin(PI*u)*sin(TAU*17.0*t)
			"fall":
				var thump := sin(TAU*(68.0*variant_pitch)*t)*0.75*exp(-t*21.0)
				var first := (mid*0.52+high*0.16)*exp(-t*55.0)
				var second := (mid*0.45+sin(TAU*92.0*t)*0.19)*exp(-absf(t-0.085)*36.0)
				var scrape := band*0.16*sin(PI*u)*exp(-u*1.8)
				sample = thump+first+second+scrape
			"step":
				var heel := exp(-t*60.0)
				var toe := exp(-absf(t-0.068)*54.0)
				sample = sin(TAU*97.0*variant_pitch*t)*0.38*heel+(mid*0.75+high*0.16)*(heel+0.33*toe)
			"breath":
				var env := pow(maxf(0.0,sin(PI*u)),1.6)
				sample = (mid*0.75+band*0.25+slow*0.12)*env*(0.78+0.22*sin(TAU*18.0*t))
			"round":
				var ring := sin(TAU*870.0*t)*0.33*exp(-t*7.5)
				ring += sin(TAU*1327.0*t)*0.16*exp(-t*10.0)
				ring += sin(TAU*2115.0*t)*0.08*exp(-t*18.0)
				sample = ring+high*0.1*exp(-t*90.0)
		var fade := minf(1.0,minf(t/0.003,float(count-1-i)/RATE/0.016))
		sample *= fade
		values[i] = sample
		peak = maxf(peak,absf(sample))
	var pcm := PackedByteArray()
	pcm.resize(count*2)
	for i in range(count):
		# Normalized headroom; playback level is chosen by event.
		pcm.encode_s16(i*2,roundi(clampf(values[i]/peak*0.77,-0.77,0.77)*32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = false
	stream.data = pcm
	return stream

func reset_round() -> void:
	stop_all()
	events.clear()
	step_distance = [0.0,0.0]
	breath_delay = [0.5,0.8]

func stop_all() -> void:
	for voice in pool:
		voice.stop()

func set_muted(value: bool) -> void:
	muted = value
	if value:
		stop_all()

func play(kind: String, point: Vector3, volume: float = -10.0, priority: int = 1, pitch: float = 1.0) -> void:
	if muted or not samples.has(kind):
		return
	events[kind] = int(events.get(kind,0))+1
	var index := -1
	var lowest := priority
	for i in range(pool.size()):
		if not pool[i].playing:
			index = i
			break
		if priorities[i]<lowest:
			index = i
			lowest = priorities[i]
	if index<0:
		return
	var voice := pool[index]
	voice.stop()
	var variants: Array = samples[kind]
	voice.stream = variants[rng.randi_range(0,variants.size()-1)]
	voice.global_position = point
	voice.volume_db = volume
	voice.pitch_scale = pitch*rng.randf_range(0.94,1.06)
	priorities[index] = priority
	voice.play()

func movement(index: int, point: Vector3, speed: float, stamina: float, dt: float, alive: bool) -> void:
	if not alive:
		return
	step_distance[index] += speed*dt
	if step_distance[index]>=0.46:
		step_distance[index] = fposmod(step_distance[index],0.46)
		play("step",point+Vector3(0,0.06,0),-19.0,0,1.0+speed*0.04)
	breath_delay[index] -= dt
	if stamina<0.58 and breath_delay[index]<=0.0:
		breath_delay[index] = lerpf(1.35,2.7,stamina)*rng.randf_range(0.88,1.12)
		play("breath",point+Vector3(0,1.45,0),lerpf(-14.0,-23.0,stamina),0,1.0 if index==0 else 0.89)
