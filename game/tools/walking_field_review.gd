extends "res://tools/physique_field_review.gd"
# Deterministic native stage. Movement, foot locks, NPC snapshot path, court
# material, apparatus and regular meshes are production classes. Camera tracks
# the body but not its vertical motion; floor seams show world-space planting.
const RemoteWalker=preload("res://remote_athlete.gd")
class CourtSlice extends "res://yard.gd":
	func _ready()->void:pass
	func _process(_dt:float)->void:pass
func _render_weight_sheets()->void:
	var stage:=actor.get_parent()
	var court:=CourtSlice.new();stage.add_child(court)
	court.box_at(Vector3(0,-0.032,0),Vector3(24,.061,30),Color("#ae6c50"))
	if court.has_method("build_bar"):court.call("build_bar",Vector3(-3.7,0,-0.8),1)
	else:court.call("build_equipment_row",Vector3(-3.7,0,-0.8),0)
	for n in range(-9,6):
		court.box_at(Vector3(0,-0.001,n*.6),Vector3(18,.002,.012),Color("#8b5744"))
	var folder:=OS.get_environment("DVOR_MODEL_CAPTURE_DIR")
	DirAccess.make_dir_recursive_absolute(folder)
	var selected_ids:=OS.get_environment("DVOR_WALK_IDS").split(",")
	if selected_ids[0]=="":selected_ids=["0","1"]
	for key in selected_ids:
		var id:=int(key);var npc:bool=id!=0
		var growth:=_growth_level(0.0 if id==2 else (1.6 if npc else 0.60))
		var kg:=int(Balance.body_mass(growth))
		var groups:=_scaled_groups(MAIN_PROFILE_GROUPS,float(growth[0]))
		var appearance:Dictionary={"tone":4 if npc else 2,"fat":15.0,"groups":groups}
		var person:=actor
		var resident:RemoteWalker
		if npc:
			actor.free();resident=RemoteWalker.new();stage.add_child(resident);resident.set_process(false)
			actor=resident.actor
			person=resident.actor
			person.set_height_cm(186 if id==1 else 166);person.set_walk_style(3,17)
			person.anatomical_model.set_physique(appearance,growth);person.anatomical_model.apply_skin_quality(2,true)
		else:
			actor.show();person.set_height_cm(176);person.set_walk_style(0,0)
			person.anatomical_model.set_physique(appearance,growth)
		var dt:=1.0/60;var pos:=Vector3(0.45,0,3.8);var now:=0
		for i in 208:
			var t:=float(i)*dt
			var speed:float=(1.34 if npc else 1.65)*smoothstep(0.0,.38,t)*(1.0-smoothstep(2.85,3.18,t))
			var yaw:float=deg_to_rad(49)*smoothstep(1.46,2.52,t)
			pos+=Vector3.FORWARD.rotated(Vector3.UP,yaw)*speed*dt
			if npc:
				var snap:Array=[pos.x,pos.y,pos.z,yaw,0,0,0,0,1.0,0.0,0,0,0.0,growth,2,-1.0,speed,0,0.0]
				now+=17;resident.set_npc_snapshot(snap,"","",true,false);resident.tag.hide();resident._process(dt)
			else:
				person.position=pos;person.rotation.y=yaw;person.set_gait_direction(Vector2(0,-1));person.walk(dt,speed,growth)
			if i%4!=0:continue
			var pivot:Vector3=pos+Vector3.UP*.94
			camera.size=2.32;camera.position=pivot+Vector3(3.2,.29,-2.5);camera.look_at(pivot)
			header_label.text=("%s · %d кг"%["Житель" if npc else "Игрок",kg])
			await process_frame
			await RenderingServer.frame_post_draw
			var img:=root.get_texture().get_image();img.convert(Image.FORMAT_RGBA8)
			_check(img.save_png(folder.path_join("walk_%d_%03d.png"%[id,i/4]))==OK,"walk frame")
		print("Native walking stage: ",kg," kg, npc=",npc," 52 frames / 60Hz simulation")
		if resident and id!=int(selected_ids[-1]):
			resident.free();actor=Athlete.new();stage.add_child(actor);await process_frame
	actor.show()
func _render_profile_sheets()->void:pass
func _render_relief_comparison()->void:pass
