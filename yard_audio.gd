extends Node3D
# Original procedural foley. No external recordings, downloads or licences.
# Finite PCM samples are made once per session; playback is spatial and
# pitch-varied. Audio is cosmetic and never changes gameplay statistics.
const RATE = 32000
const TAU_F = 6.28318530718
var rng := RandomNumberGenerator.new()
var samples := {}
var ambience: AudioStreamPlayer
var emitters: Array[AudioStreamPlayer3D] = []
var bird_timer := 2.0
var traffic_timer := 5.0
var breath_timer := 0.0
var step_distance := 0.0
var muted := false

func _ready() -> void:
	rng.randomize()
	for kind in ["step_rubber","step_concrete","grip","metal","landing","breath","bird","traffic","cloth"]:
		var variants: Array[AudioStreamWAV] = []
		for i in range(3 if kind in ["step_rubber","step_concrete","metal","breath","bird"] else 1):
			variants.append(make_sample(kind, i))
		samples[kind] = variants
	ambience = AudioStreamPlayer.new()
	ambience.stream = make_sample("wind", 0)
	ambience.volume_db = -25.0
	add_child(ambience)
	ambience.play()
	for i in range(12):
		var player := AudioStreamPlayer3D.new()
		player.unit_size = 3.0
		player.max_distance = 55.0
		player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		player.max_db = 0.0
		add_child(player)
		emitters.append(player)

func make_sample(kind: String, variant: int) -> AudioStreamWAV:
	var duration := 0.26
	match kind:
		"wind": duration = 9.0
		"traffic": duration = 4.8
		"bird": duration = 0.86 + float(variant) * 0.12
		"metal": duration = 0.58
		"landing": duration = 0.42
		"breath": duration = 0.68 + float(variant) * 0.10
		"cloth": duration = 0.35
		"grip": duration = 0.19
		"step_rubber","step_concrete": duration = 0.24 + float(variant) * 0.025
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
			"metal":
				var ring := sin(TAU_F * (387.0 + variant * 19.0) * t) * 0.15 * exp(-t * 13.0)
				ring += sin(TAU_F * (927.0 + variant * 45.0) * t) * 0.10 * exp(-t * 19.0)
				ring += sin(TAU_F * 1743.0 * t) * 0.065 * exp(-t * 32.0)
				ring += sin(TAU_F * 2821.0 * t) * 0.035 * exp(-t * 40.0)
				sample = ring + (high * 0.23 + mid * 0.24) * exp(-t * 100.0)
				sample += sin(TAU_F * 142.0 * t) * 0.13 * exp(-t * 35.0)
			"step_rubber","step_concrete","landing":
				var hard := kind == "step_concrete"
				var heavy := kind == "landing"
				var thump := sin(TAU_F * (67.0 + variant * 10.0) * t) * exp(-t * (24.0 if heavy else 39.0))
				var heel := exp(-t * 36.0)
				var toe := exp(-absf(t - 0.095) * 42.0)
				sample = thump * (0.50 if heavy else 0.28) + mid * (0.55 if hard else 0.35) * (heel + toe * 0.35)
				sample += high * (0.20 if hard else 0.055) * (heel + toe * 0.45)
			"breath":
				var air := pow(sin(PI * u), 1.7)
				var flutter := 0.78 + 0.16 * sin(TAU_F * 17.0 * t) + 0.06 * sin(TAU_F * 29.0 * t)
				sample = (mid * 0.85 + (fast - mid) * 0.30 + high * 0.035 + slow * 0.13) * air * flutter
			"grip","cloth":
				var envelope := sin(PI * u) * exp(-u * 1.1)
				sample = (mid * 0.32 + (fast - mid) * 0.30 + high * 0.11) * envelope * (0.7 + 0.3 * sin(TAU_F * 21.0 * t))
		# Fade endpoints to suppress clicks, including loop seam.
		var edge := 0.18 if kind == "wind" else 0.004
		var fade := minf(1.0, minf(t / edge, (duration - t) / edge))
		pcm.encode_s16(i * 2, roundi(clampf(sample * fade, -0.97, 0.97) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.stereo = false
	stream.data = pcm
	if kind == "wind":
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_begin = 0
		stream.loop_end = count
	return stream

func play_at(kind: String, point: Vector3, volume: float = -12.0, pitch: float = 1.0) -> void:
	if muted or not samples.has(kind):
		return
	for player in emitters:
		if player.playing:
			continue
		var variants: Array = samples[kind]
		player.stream = variants[rng.randi_range(0, variants.size() - 1)]
		player.global_position = point
		player.volume_db = volume
		player.pitch_scale = pitch * rng.randf_range(0.92, 1.08)
		player.play()
		return

func set_muted(value: bool) -> void:
	muted = value
	if is_instance_valid(ambience):
		ambience.stream_paused = value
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

func exert(dt: float, position: Vector3, effort: bool, fatigue: float) -> void:
	breath_timer = maxf(0.0, breath_timer - dt)
	if breath_timer > 0.0:
		return
	if effort or fatigue > 18.0:
		var strain := clampf(fatigue / 100.0, 0.0, 1.0)
		breath_timer = lerpf(2.5, 0.85, strain) * rng.randf_range(0.85,1.15)
		play_at("breath", position, lerpf(-22.0,-11.0,strain), 1.0 if effort else 0.88)

func _process(dt: float) -> void:
	if muted:
		return
	bird_timer -= dt
	traffic_timer -= dt
	if bird_timer <= 0.0:
		bird_timer = rng.randf_range(5.0, 15.0)
		play_at("bird", Vector3(rng.randf_range(-7.0,7.0),2.8,-3.5), -21.0)
	if traffic_timer <= 0.0:
		traffic_timer = rng.randf_range(13.0, 32.0)
		play_at("traffic", Vector3(rng.randf_range(-12.0,12.0),0.3,-13.0), -15.0)
