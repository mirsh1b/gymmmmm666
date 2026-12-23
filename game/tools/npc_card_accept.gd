extends SceneTree
# Actual on-map card, derived percentages, live viewport. Controlled profile solely to reproduce a reported layout.
const G=preload("res://game.gd")
const S=preload("res://save_slots.gd")
const B=preload("res://anatomical_physique.gd")
const NAMES=["Грудь","Спина","Плечи","Пресс","Бицепс","Трицепс","Предплечья","Ноги"]
const VALUES=[19.3,45.9,30.4,40.4,9.0,100.0,0.0,72.1]
var base:=false
var output:=""
var checks:=0
var bad:=0
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:bad+=1;push_error(msg)
func frames(n:=5)->void:
	for it in n:await process_frame
func snap(name:String)->void:
	if output.is_empty():return
	await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image()
	ck(im!=null and not im.is_empty() and im.save_png(output.path_join(name+".png"))==OK,"actual camera "+name)
func _initialize()->void:call_deferred("go")
func go()->void:
	for arg in OS.get_cmdline_user_args():
		if arg=="--before":base=true
		if arg.begins_with("--png="):output=arg.trim_prefix("--png=")
	if not output.is_empty():
		if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":push_error("Real Vulkan needed");quit(2);return
		DirAccess.make_dir_recursive_absolute(output)
		print("RENDERING: ",RenderingServer.get_current_rendering_method()," ",RenderingServer.get_video_adapter_name())
	seed(1988);root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(1280,720)
	var dir:="user://npc_card_fixture_%d"%Time.get_ticks_usec()
	var g:Node=G.new();g.save_store=S.new(dir,dir+"/unused.json");g.slot_index=1
	root.add_child(g);await frames(8);g.set_process(false);g.set_physics_process(false)
	var p:Dictionary=g.npc_crowd.profiles[0].duplicate(true)
	p.growth.fill(.544);p.name="Александр Васильев";p.physique=B.clean({},p.growth)
	for r in 8:
		for i in B.REGION_CHANNELS[r]:p.physique.groups[i]=VALUES[r]*B.Balance.MAX_GROWTH/100.
	var row:Dictionary={"profile":p,"state":g.npc_crowd.snapshots()[0],"id":0}
	var card=g.npc_info;card.render(row,false);card.detail_button.button_pressed=true;card.detail_kind.select(0);card.show_detail_kind(0);g.contact_panel.show()
	for dim in [Vector2i(800,600),Vector2i(1280,720),Vector2i(1920,1080)]:
		root.size=dim;await frames()
		for zoom in 3:
			g.hud_text_index=zoom;g.apply_hud_text_scale();card.render(row,false);await frames()
			for i in 8:
				var val:Label=card.region_labels[i]
				ck(val.text=="%.1f%%"%VALUES[i],"authoritative percentage "+NAMES[i])
				ck(val.get_parent().get_child(0).text==NAMES[i],"real group "+NAMES[i])
				if not base:
					ck(val.get_line_count()==1 and val.autowrap_mode==TextServer.AUTOWRAP_OFF,"no digit wraps "+str(val.text))
					var txtwidth:=val.get_theme_font("font").get_string_size(val.text,HORIZONTAL_ALIGNMENT_LEFT,-1,val.get_theme_font_size("font_size")).x
					ck(val.size.x+.5>=txtwidth,"value column has its measured width")
					ck(val.get_parent().get_child(0).get_global_rect().end.x<=val.get_global_rect().position.x+1,"distinct muscle and value columns")
			if not base:
				ck(card.body_weight.text=="77.2 кг" and card.body_weight.get_line_count()==1,"kilograms indivisible")
				ck(card.heading.get_global_rect().end.x<=card.body_weight.get_global_rect().position.x+1,"long name never covers mass")
				ck(g.hud_root.get_global_rect().grow(1).encloses(card.get_global_rect()),"card contained "+str(dim))
				ck(not card.get_global_rect().intersects(g.contact_panel.get_global_rect()),"contact actions unobstructed "+str(dim))
			if zoom==2 and dim.x!=1920:
				print("CARD ",dim," virtual height ",card.size.y," numeric column ",card.region_labels[0].size.x," lines ",card.region_labels[0].get_line_count())
				await snap("npc-rows-%dx%d"%[dim.x,dim.y])
	card.detail_kind.select(1);card.show_detail_kind(1);await frames()
	ck(card.condition_details.visible and not card.muscle_details.visible,"alternate section unchanged")
	card.detail_button.button_pressed=false;await frames();ck(not card.body_details.visible,"collapses")
	g.queue_free();await frames();print("NPC CARD ","BEFORE" if base else "AFTER",": ",checks," checks, ",bad," failures");quit(1 if bad else 0)
