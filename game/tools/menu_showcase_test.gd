extends SceneTree
const Showcase=preload("res://menu_showcase.gd")
const Athlete=preload("res://athlete.gd")
var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		push_error(msg)
func _run() -> void:
	var preview:=Showcase.new()
	root.add_child(preview)
	check(Showcase.CLIPS.size()==6,"Six existing exercise examples")
	var seen: Array=[]
	var actor:=Athlete.new()
	root.add_child(actor)
	for clip in Showcase.CLIPS:
		var ex: int=int(clip.ex)
		var period: float=float(clip.period)
		check(ex not in seen and ex>=0 and ex<Athlete.Balance.EXERCISE_COUNT,"Distinct supported exercise")
		seen.append(ex)
		check(is_zero_approx(Showcase.phase_for(clip,0.0)) and is_zero_approx(Showcase.phase_for(clip,period)),"Loop joins at starting pose")
		check(is_equal_approx(Showcase.phase_for(clip,period*0.5),1.0),"Loop reaches complete movement")
		check(is_zero_approx(fposmod(Showcase.duration_for(clip)+0.000001,period)) or fposmod(Showcase.duration_for(clip)+0.000001,period)<0.00001,"Carousel switches at full cycle boundary")
		actor.walk(0.0,0.0,preview.growth)
		for frame in range(25):
			var t: float=period*float(frame)/24.0
			var phase: float=Showcase.phase_for(clip,t)
			actor.pose(ex,phase,0.0,1.0,float(clip.mass),preview.growth,0,false,1.0,1.0/24.0,ex)
			check(Vector3(actor.last_pose.hip).is_finite() and Vector3(actor.last_pose.head).is_finite(),"Finite preview exercise pose")
	preview.step_clip(-1)
	check(preview.clip_index==Showcase.CLIPS.size()-1,"Previous wraps at first clip")
	preview.step_clip(1)
	check(preview.clip_index==0,"Next wraps at last clip")
	preview.toggle_pause()
	check(preview.paused and not preview.is_processing(),"Pause disables updates")
	preview.set_suspended(false)
	check(not is_instance_valid(preview.viewport),"Headless smoke test never allocates a render target")
	preview.set_suspended(true)
	check(not preview.is_processing() and not is_instance_valid(preview.viewport),"Suspension releases preview")
	actor.queue_free()
	preview.queue_free()
	await process_frame
	print("Menu showcase failures=",failures)
	quit(0 if failures==0 else 1)
