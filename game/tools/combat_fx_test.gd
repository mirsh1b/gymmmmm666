extends SceneTree
const FX=preload("res://combat_fx.gd")
const Session=preload("res://combat_session.gd")
const BodyModel=preload("res://body_model.gd")
var failures:=0

func _initialize() -> void:
	call_deferred("_run")

func check(value: bool,message: String) -> void:
	if not value:
		failures+=1
		push_error(message)

func _run() -> void:
	var fx=FX.new()
	root.add_child(fx)
	await process_frame
	fx.hit(Vector3(0,0.8,0),Vector3.FORWARD,true,false)
	check(fx.droplets.size()==27,"Heavy hit emits a stronger visible blood spray")
	fx.finish_burst(Vector3(0,0.7,-0.2),false,Vector3.BACK,2)
	check(fx.droplets.size()==89,"Finisher emits a larger directional burst")
	check(fx.marks.size()>=7,"Finisher creates a larger floor splatter")
	for i in range(8):
		fx.finish_burst(Vector3(0,0.6,-0.2),false,Vector3.BACK,i%5)
	check(fx.droplets.size()<=FX.MAX_DROPS,"Blood particle budget remains bounded")
	check(fx.marks.size()<=FX.MAX_MARKS,"Blood stain budget remains bounded")
	fx.set_blood(false)
	check(fx.droplets.is_empty(),"Blood toggle removes active blood particles")
	check(fx.marks.is_empty(),"Blood toggle removes floor stains")
	fx.landing(Vector3.ZERO)
	check(fx.droplets.size()==10,"Blood toggle preserves non-blood landing dust")
	var saved_preference: bool=BodyModel.preferred_blood_visible
	var session=Session.new()
	root.add_child(session)
	session.effects=fx
	BodyModel.preferred_blood_visible=false
	session.sync_blood_preference()
	check(not session.blood_enabled and not fx.enabled,"Fight inherits the saved blood visibility preference")
	session.set_blood_preference(true)
	check(session.blood_enabled and BodyModel.preferred_blood_visible and fx.enabled,"Combat blood toggle enables effects and persists the preference")
	session.set_blood_preference(false)
	check(not session.blood_enabled and not BodyModel.preferred_blood_visible and not fx.enabled,"Combat blood toggle disables effects and persists the preference")
	BodyModel.preferred_blood_visible=saved_preference
	session.sync_blood_preference()
	session.queue_free()
	fx.queue_free()
	await process_frame
	print("Combat FX tests: ",failures," failures")
	quit(0 if failures==0 else 1)
