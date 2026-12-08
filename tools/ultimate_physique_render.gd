extends SceneTree
const Studio=preload("res://physique_studio.gd")
const Physique=preload("res://anatomical_physique.gd")
class Fixture extends RefCounted:
	var growth: Array=[0.58,0.52,0.48,0.58,0.50,0.42]
	var height_cm:=178
	var physique: Dictionary=Physique.clean({},growth)
	var outfit: Array=[0,0,0,0]
	var hairstyle:=2
	var face_damage: Array=[]
	var local_pump: Array=[0.6,0.45,0.45,0.7,0.35,0.3]
	var skin_sweat:=0.30
	var online_connection=null
	var slot_index:=0
	func body_mass() -> float:
		return Physique.Balance.body_mass(growth)

func _initialize() -> void:
	call_deferred("_run")

func capture(path: String) -> bool:
	await create_timer(0.18).timeout
	for i in range(5):
		await process_frame
	await RenderingServer.frame_post_draw
	var frame:=root.get_texture().get_image()
	return not frame.is_empty() and frame.save_png(path)==OK

func _run() -> void:
	if RenderingServer.get_current_rendering_method()!="forward_plus":
		push_error("Expected actual Forward+ renderer")
		quit(1)
		return
	root.size=Vector2i(1280,720)
	var studio:=Studio.new()
	root.add_child(studio)
	studio.open_studio(Fixture.new())
	studio.select_pose(1)
	studio.pose_select.select(1)
	for i in range(60):
		studio._process(1.0/60.0)
	print("Renderer: ",RenderingServer.get_current_rendering_method())
	var ok: bool=await capture("ultimate-preview/studio.png")
	studio.anatomy_toggle.set_pressed_no_signal(true)
	studio.show_anatomy(true)
	studio._process(1.0/60.0)
	ok=(await capture("ultimate-preview/muscles.png")) and ok
	studio.anatomy_toggle.set_pressed_no_signal(false)
	studio.show_anatomy(false)
	studio.folder="user://ultimate_render_test_%d/"%Time.get_ticks_usec()
	studio.take_photo()
	for i in range(10):
		await process_frame
	if studio.pending_photo or studio.photos.size()!=1:
		push_error("Actual photo capture did not complete")
		ok=false
	var directory:=DirAccess.open(studio.folder)
	if directory!=null:
		for filename in directory.get_files():
			directory.remove(filename)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(studio.folder))
	studio.close_studio()
	studio.queue_free()
	await process_frame
	quit(0 if ok else 1)
