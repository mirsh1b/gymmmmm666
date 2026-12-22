extends SceneTree
# Record the real stereo master. An explicit output path is required. This is
# a deterministic cue audition, not a purported recording of player activity.
const YardAudio=preload("res://yard_audio.gd")
const Mixer=preload("res://audio/sport_mixer.gd")
class Listeners extends Node:
	var agents=[{"pos":Vector3(2.9,0,-5)},{"pos":Vector3(4.0,0,-5)}]
func _initialize()->void:call_deferred("_run")
func pause(seconds:float)->void:
	await create_timer(seconds).timeout
func _run()->void:
	var path:=OS.get_environment("DVOR_SPORT_AUDIO_WAV")
	if not path.is_absolute_path() or not path.ends_with(".wav"):
		push_error("Specify an absolute .wav path using DVOR_SPORT_AUDIO_WAV");quit(2);return
	var scene:=Node3D.new();root.add_child(scene)
	# Godot's 3D playback traverses current-camera viewports. A listener
	# alone without an active camera only records the non-spatial UI buses.
	var camera:=Camera3D.new();scene.add_child(camera);camera.make_current()
	root.audio_listener_enable_3d=true
	var ears:=AudioListener3D.new();scene.add_child(ears);ears.make_current()
	print("Spatial native camera=",root.get_camera_3d()==camera," listener=",ears.is_current()," enable=",root.audio_listener_enable_3d)
	var audio:=YardAudio.new();scene.add_child(audio);audio.rng.seed=1234
	audio.ambience.stop();audio.rain_bed.stop();audio.city_bed.stop()
	audio.set_process(false);audio.sport.rng.seed=5678
	var neighbors:=Listeners.new();root.add_child(neighbors);audio.sport.audience_node=neighbors
	var rec:=AudioEffectRecord.new();rec.format=AudioStreamWAV.FORMAT_16_BITS
	var slot:=AudioServer.get_bus_effect_count(0);AudioServer.add_bus_effect(0,rec)
	await pause(.15);rec.set_recording_active(true)
	var left:=Vector3(-1.6,0,-2.1);var right:=Vector3(1.6,0,-2.1)
	await pause(.14)
	audio.play_at("step_grass",left,-7);await pause(.31);audio.play_at("step_grass",left,-7)
	await pause(.39);audio.play_at("step_concrete",right,-8);await pause(.32);audio.play_at("step_concrete",right,-8)
	await pause(.34);audio.play_at("grip",right,-7);await pause(.23);audio.play_at("bar_creak",right,-8)
	await pause(.38);audio.play_at("breath",left,-9);await pause(.70);audio.play_at("effort",left,-8)
	await pause(.40);audio.play_at("landing",Vector3(0,0,-2),-7)
	await pause(.52);audio.sport_event("crowd_start",Vector3.ZERO)
	await pause(.94);audio.sport_event("victory",Vector3.ZERO)
	await pause(1.04);audio.sport_event("record",Vector3.ZERO);await pause(.78)
	rec.set_recording_active(false);var wave:=rec.get_recording();AudioServer.remove_bus_effect(0,slot)
	if wave==null or wave.data.size()<40000 or wave.save_to_wav(path)!=OK:
		push_error("The active audio driver did not deliver a stereo mix");quit(3);return
	# A mono UI-only recording would pass a simple finite-output check. In
	# the first half, the left grass and right concrete/rail sources must
	# produce substantial independent stereo samples before any UI chime.
	var diff_energy:=0.0;var total_energy:=0.0;var peak:=0
	var bytes:=wave.data
	for i in range(0,(bytes.size()/2 as int)-4,32):
		var l:=bytes.decode_s16(i);var r:=bytes.decode_s16(i+2)
		diff_energy+=float(l-r)*(l-r);total_energy+=float(l*l+r*r)
		peak=maxi(peak,maxi(absi(l),absi(r)))
	if not wave.stereo or total_energy<1000000.0 or diff_energy<total_energy*0.003 or peak>32300:
		push_error("No distinct left/right world signal, or a clipped master");quit(4);return
	print("Spatial channels difference/energy=",diff_energy/total_energy," peak=",peak)
	print("SPORT MIX files=",path.get_file()," channels=",2 if wave.stereo else 1," sample_rate=",wave.mix_rate," bytes=",wave.data.size())
	quit()
