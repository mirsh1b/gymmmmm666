extends SceneTree
## Actual career readiness layout and immediate/queued destruction with pending
## deferred signals. Use only a private QA profile, not a user's save data.
const Game=preload("res://game.gd")
const Slots=preload("res://save_slots.gd")
var checks:=0
var bad:=0

func _initialize()->void:
	call_deferred("run")

func ck(ok:bool, msg:String)->void:
	checks+=1
	if not ok:
		bad+=1
		push_error(msg)

func frames(n:int)->void:
	for i in range(n):
		await process_frame

func run()->void:
	var name:="APPDATA" if OS.get_name()=="Windows" else "XDG_DATA_HOME"
	var profile:=OS.get_environment(name).replace("\\","/").simplify_path()
	var actual:=OS.get_user_data_dir().replace("\\","/").simplify_path()
	if not profile.is_absolute_path() or not profile.contains("dvor-editorial-field-qa") or not actual.begins_with(profile.trim_suffix("/")+"/"):
		push_error("Dedicated dvor-editorial-field-qa profile required")
		quit(2)
		return
	for i in range(4):
		var g:=Game.new()
		g.save_store=Slots.new("user://training_teardown_%d_%d"%[OS.get_process_id(),i],"")
		g.slot_index=-1
		root.add_child(g)
		g.set_process(false)
		g.set_physics_process(false)
		var panel:Control=g.readiness_panel
		ck(is_instance_valid(panel) and panel.is_inside_tree(),"Real readiness panel in fresh career")
		panel.hide()
		panel.custom_minimum_size=Vector2.ZERO
		panel.show()
		await frames(4)
		ck(panel.visible and panel.custom_minimum_size.y>0.0,"Actual deferred fit grows visible readiness panel")
		# Visibility changes queue the genuine production fit callback. Destroy
		# before the message queue drains, reproducing the NPC iron quit path.
		panel.hide()
		panel.show()
		var session_ref: WeakRef = weakref(g)
		if i%2==0:
			g.free()
		else:
			g.queue_free()
		await frames(4)
		ck(session_ref.get_ref()==null,"Session fully destroyed, no stale deferred fit")
	print("READINESS TEARDOWN ",checks," checks, ",bad," failures; immediate=2 queued=2")
	quit(1 if bad else 0)
