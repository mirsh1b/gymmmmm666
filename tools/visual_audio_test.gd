extends SceneTree
# Test generated audio, spatial emitter pool and camera mode transitions.
const Yard = preload("res://yard.gd")
const YardAudio = preload("res://yard_audio.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func _run() -> void:
	var sound := YardAudio.new()
	root.add_child(sound)
	check(sound.samples.size() == 12 and sound.emitters.size() == 12, "All foley families and spatial emitters must exist")
	for kind in sound.samples:
		for stream in sound.samples[kind]:
			var wav := stream as AudioStreamWAV
			check(wav.mix_rate == 32000 and wav.data.size() > 0, "PCM data must be present: " + kind)
			var peak := 0
			for i in range(0, wav.data.size(), 2):
				peak = maxi(peak, absi(wav.data.decode_s16(i)))
			check(peak > 100 and peak < 32767, "Sample must not be silent or clipped: " + kind)
	check(sound.ambience.stream.loop_mode == AudioStreamWAV.LOOP_FORWARD, "Wind bed should loop")
	check(sound.samples.has("bar_creak") and sound.samples.has("plate_clink"),"Separate equipment foley")
	sound.set_environment(0.0,0)
	check(sound.daylight==0.0 and sound.ambience.volume_db< -25.0,"Night ambience")
	sound.play_at("plate_clink", Vector3(1,1,1))
	sound.set_muted(true)
	check(sound.muted and sound.ambience.stream_paused, "Mute must pause ambience")
	sound.set_muted(false)
	var yard := Yard.new()
	root.add_child(yard)
	yard.target = Vector3(0,1.5,0)
	yard.set_camera_context(true, 0)
	yard._update_camera(1.0)
	check(absf(yard.rendered_yaw - 0.93) < 0.01, "Auto camera must frame pull-ups")
	check(yard.cycle_camera() == "Свободная", "Free orbit mode should be selectable")
	check(yard.cycle_camera() == "Сбоку", "Side mode should be selectable")
	yard._update_camera(1.0)
	check(absf(yard.rendered_yaw - PI * 0.5) < 0.01, "Side camera must align with exercise")
	yard.locker_view = true
	yard.yaw = PI
	yard.zoom = 0.8
	yard._update_camera(0.1)
	check(absf(yard.rendered_zoom - 0.8) < 0.01, "Wardrobe close-up must still work")
	sound.queue_free()
	yard.queue_free()
	await process_frame
	if failures == 0:
		print("Visual/audio smoke test OK")
	quit(0 if failures == 0 else 1)
