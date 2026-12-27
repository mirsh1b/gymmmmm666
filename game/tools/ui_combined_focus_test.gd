extends SceneTree
const G=preload("res://game.gd");const Store=preload("res://save_slots.gd");const S=preload("res://station_layout.gd")
var checks:=0;var bad:=0
func _initialize():call_deferred("go")
func ck(ok:bool,s:String):
	checks+=1
	if not ok:bad+=1;printerr("FAIL ",s)
func tap(k:Key):
	for on in [true,false]:var x:=InputEventKey.new();x.keycode=k;x.physical_keycode=k;x.pressed=on;Input.parse_input_event(x);Input.flush_buffered_events()
func go():
	var g=G.new();var d:="user://combined-"+str(Time.get_ticks_usec());g.save_store=Store.new(d,d+"/legacy.json");g.slot_index=1;root.add_child(g);await process_frame;g.set_process(false);g.set_physics_process(false)
	ck(not g.status_board.is_processing() and not g.load_workbench.is_processing(),"closed overlays start inert and cannot take keyboard focus")
	var shortcut:Button=g.hud_visual_row.get_node("DashboardShortcut");g.toggle_field_tools();g.refresh_hud();await process_frame
	ck(shortcut.is_visible_in_tree() and shortcut.text.contains("Tab"),"discoverable stats shortcut in Tools")
	shortcut.pressed.emit();ck(g.status_board.visible,"click opens the live dashboard");tap(KEY_ESCAPE);ck(not g.status_board.visible,"Esc from the clickable dashboard");g.toggle_field_tools()
	var id:=S.TYPES.find(6);g.walk_pos=S.center(id)+Vector3(0,0,1.05);g.athlete.position=g.walk_pos;g.refresh_hud();g.toggle_mount();for i in 90:g._physics_process(1./60.)
	g.refresh_hud();var w=g.load_workbench;var b=g.status_board;ck(g.mounted and g.exercise==6,"actual bench");w.trigger.pressed.emit();ck(w.visible and not b.visible,"workbench opened");var old:float=g.mass;w.chips[0].pressed.emit();ck(is_equal_approx(g.mass,old+2.5),"actual pair");tap(KEY_TAB);ck(w.visible and b.visible and b.z_index>w.z_index,"Tab opens on top of load menu");tap(KEY_ESCAPE);ck(w.visible and not b.visible and g.mass==old+2.5,"Esc returns to workbench without touching weight");tap(KEY_ESCAPE);ck(not b.visible and not w.visible and g.mounted and not g.active,"next Esc returns to real prep");tap(KEY_TAB);ck(b.visible and not w.visible,"Tab from prep");tap(KEY_TAB);ck(not b.visible and not w.visible,"Tab toggles back");g.queue_free();await process_frame;await process_frame;print("COMBINED RESULT ",checks," checks, ",bad," failures");quit(1 if bad else 0)
