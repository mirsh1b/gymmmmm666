extends SceneTree
const Catalog = preload("res://cosmetic_catalog.gd")
const Athlete = preload("res://athlete.gd")
const Remote = preload("res://remote_athlete.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func _run() -> void:
	var a := Athlete.new()
	root.add_child(a)
	var remote := Remote.new()
	root.add_child(remote)
	check(Catalog.clean([9,8,7,6])==[9,8,7,6],"new IDs accepted")
	check(Catalog.clean([10,-1,2.5,true])==[0,0,0,0],"invalid IDs rejected")
	check(Catalog.unlocked_outfit([9,9,9,9],{})==[0,0,0,0],"achievement gates")
	check(Catalog.unlocked_outfit([4,4,4,4],{})==[4,4,4,4],"starter expansion")
	for category in range(4):
		check(Catalog.ITEMS[category].size()==Catalog.REQUIREMENTS[category].size() and Catalog.ITEMS[category].size()==Catalog.COLORS[category].size(),"catalog table lengths")
	for i in range(10):
		var value := [i,i,i,i]
		a.anatomical_model.set_outfit(value)
		remote.set_outfit(value)
		check(a.anatomical_model.outfit==value and remote.actor.anatomical_model.outfit==value,"local and remote variants")
		var m: ShaderMaterial = a.anatomical_model.material_slots[0]
		check(bool(m.get_shader_parameter("pants"))==(i in Catalog.LONG_BOTTOMS),"correct shorts/pants classification")
		var h = a.anatomical_model.cosmetic_head
		check(int(h.cap.visible)+int(h.beanie.visible)+int(h.band.visible)+int(h.visor.visible)+int(h.bucket.visible)==(0 if i==0 else 1),"exactly one headwear model")
		check(int(h.headphones.visible)+int(h.buds.visible)==(0 if i==0 else 1),"exactly one audio accessory")
		a.walk(0.016,1.4,[0.65,0.65,0.65,0.65,0.65,0.65])
	a.anatomical_model.set_outfit([0,0,0,0])
	check(not a.anatomical_model.cosmetic_head.cap.visible and not a.anatomical_model.cosmetic_head.buds.visible,"reset legacy outfit")
	for i in range(5):
		check(Catalog.unlocked_outfit(Catalog.npc_outfit({"style":i,"records":{}}),{})==Catalog.npc_outfit({"style":i,"records":{}}),"NPC starters unlocked")
	a.queue_free()
	remote.queue_free()
	await process_frame
	print("Wardrobe failures: ",failures)
	quit(0 if failures==0 else 1)
