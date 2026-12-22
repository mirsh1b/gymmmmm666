extends SceneTree
## The actual yard session performs both admission and release. No fake poses or NPC removal.
const Session=preload("res://game.gd")
const Slots=preload("res://save_slots.gd")
const Stations=preload("res://station_layout.gd")
const DT:=1./60.
const SIZE:=Vector2i(336,300)
var g:Session
var eye:Camera3D
var out:=""
var bad:=0
var count:=0
var detail_frames:=0
func _initialize()->void:call_deferred("run")
func check(v:bool,msg:String)->void:
	if not v:bad+=1;push_error(msg)
func run()->void:
	out=OS.get_environment("DVOR_MODEL_CAPTURE_DIR")
	if not out.is_absolute_path() or OS.get_environment("XDG_DATA_HOME").find("qa-data")<0 or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
		printerr("Needs an isolated QA profile and a real Forward+ viewport");quit(2);return
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED;root.min_size=Vector2i.ZERO;root.size=SIZE
	g=Session.new();g.save_store=Slots.new("user://entry-review","user://unused.json");g.slot_index=1;root.add_child(g)
	await process_frame;await process_frame
	if not g.session_ready:quit(3);return
	g.set_process(false);g.set_physics_process(false);g.yard.set_process(false)
	for c in g.get_children():
		if c is CanvasLayer:c.visible=false
	if is_instance_valid(g.hud_root):g.hud_root.hide()
	eye=Camera3D.new();eye.fov=38.;root.add_child(eye)
	var receipt:Array=[]
	for cm:int in [167,195]:
		var progress:=.0 if cm==167 else 1.6
		g.growth.fill(progress);g.athlete.set_height_cm(cm);g.athlete.anatomical_model.set_physique({"groups":[progress,progress,progress,progress,progress,progress,progress,progress,progress,progress,progress,progress,progress,progress,progress,progress],"fat":14.},g.growth)
		for floor_entry:bool in [false,true]:
			var place:Vector3=Stations.FLOOR_POINTS[0] if floor_entry else Stations.center(1)
			place.y=g.yard.park.footing.height_at(place)
			g.mounted=false;g.dismounting=false;g.athlete.ground_motion.reset();g.athlete.reset_gait_contacts()
			g.athlete.position=place if floor_entry else place+Vector3(0,0,.62)
			g.athlete.rotation=Vector3(0,.62 if floor_entry else 1.05,0)
			g.athlete.walk(DT,0.,g.growth);g.net_walk_speed=0.
			if floor_entry:g.start_floor()
			else:g.station_id=1;g.station=Stations.station_type(1);g.exercise=5;g.mount_here()
			check(g.mounted,"Real station admission failed")
			if not g.mounted:continue
			var focus:=place+Vector3(0,.92 if floor_entry else 1.05,.28)
			eye.position=focus+(Vector3(3.2,.95,-2.62) if floor_entry else Vector3(3.2,.78,-3.23));eye.look_at(focus);eye.make_current()
			var sheet:=Image.create(SIZE.x*9,SIZE.y,false,Image.FORMAT_RGBA8)
			var slug:=("floor" if floor_entry else "dips")+"-entry-exit-"+str(cm)
			var k:=0;var metrics:Array=[]
			var sequence:=out.path_join(slug);if floor_entry:DirAccess.make_dir_recursive_absolute(sequence)
			var entry_ticks:=ceili((Session.Athlete.FloorPushup.ENTRY_SECONDS if floor_entry else Session.EQUIPMENT_MOUNT_DURATION)/DT)
			var exit_ticks:=ceili((Session.Athlete.FloorPushup.EXIT_SECONDS if floor_entry else Session.EQUIPMENT_DISMOUNT_DURATION)/DT)
			var leave:=entry_ticks+8
			var expose:=[0,roundi(entry_ticks*.24),roundi(entry_ticks*.45),roundi(entry_ticks*.71),leave-1,leave+roundi(exit_ticks*.25),leave+roundi(exit_ticks*.48),leave+roundi(exit_ticks*.74),leave+exit_ticks+2]
			for t in range(leave+exit_ticks+5):
				if t<leave:g._physics_process(DT)
				else:
					if t==leave:g.toggle_mount();check(g.dismounting,"Real exit did not start")
					if g.dismounting:g.dismount_step(DT)
				var detail:=floor_entry and t%4==0
				if t not in expose and not detail:continue
				eye.make_current();await process_frame;await RenderingServer.frame_post_draw
				var im:=root.get_texture().get_image();check(im!=null and not im.is_empty(),"No pixels from viewport")
				if im==null or im.is_empty():continue
				im.convert(Image.FORMAT_RGBA8)
				if detail:
					check(im.save_png(sequence.path_join("%03d.png"%t))==OK,"Frame save failed");detail_frames+=1
				if t not in expose:continue
				sheet.blit_rect(im,Rect2i(Vector2i.ZERO,SIZE),Vector2i(k*SIZE.x,0));k+=1;count+=1
				metrics.append({"tick":t,"blend":g.mount_blend,"position":str(g.athlete.position),"yaw":g.athlete.rotation.y})
			check(not g.mounted and k==9,"Real exit or exposure incomplete");check(sheet.save_png(out.path_join(slug+".png"))==OK,"Film save failed")
			receipt.append({"slug":slug,"frames":metrics})
	var f:=FileAccess.open(out.path_join("motion-entry.json"),FileAccess.WRITE);if f:f.store_string(JSON.stringify(receipt,"  "))
	print("FORWARD_FILM films=",receipt.size()," frames=",count," additional_15fps=",detail_frames," render=",RenderingServer.get_current_rendering_method()," adapter=",RenderingServer.get_video_adapter_name()," failures=",bad)
	g.free();eye.free();quit(1 if bad else 0)
