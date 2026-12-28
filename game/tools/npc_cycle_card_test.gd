extends SceneTree
const Game=preload("res://game.gd")
const Crowd=preload("res://npc_crowd.gd")
const Slots=preload("res://save_slots.gd")
const Book=preload("res://journal/record_data.gd")
var checks:=0
var failures:=0
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;push_error(msg)
func frames(n:=3)->void:
	for i in n:await process_frame
func enter()->void:
	for down in [true,false]:
		var key:=InputEventKey.new();key.physical_keycode=KEY_ENTER;key.keycode=KEY_ENTER;key.pressed=down
		root.push_input(key,true)
func _initialize()->void:call_deferred("run")
func row_text(card)->Array:
	var out:=[]
	for row:Label in card.cycle_rows.get_children():out.append(row.text)
	return out
func expected(p:Dictionary)->Array:
	var out:=[]
	var plan:Array=Crowd.Origins.plan(p)
	for i in plan.size():out.append("%d. %s"%[i+1,Book.EXERCISES[plan[i]]])
	return out
func marker(p:Dictionary)->String:
	var plan:Array=Crowd.Origins.plan(p)
	var i:=int(p.cursor)%plan.size()
	return "Следующий пункт цикла · %d/%d: %s"%[i+1,plan.size(),Book.EXERCISES[plan[i]]]
func open(card)->void:
	card.detail_button.button_pressed=true;card.detail_kind.select(2);card.show_detail_kind(2)
	card.cycle_button.button_pressed=true
func run()->void:
	var path:=OS.get_user_data_dir().replace("\\","/")
	if not (path.get_file().begins_with("DvorAudit_") or "/dvor-workout-qa." in path or "/dvor-npc-card-qa." in path):
		printerr("Use an isolated dvor-npc-card-qa.<unique> data root or project_audit.");quit(2);return
	if DisplayServer.get_name()!="headless" and not OS.get_cmdline_user_args().has("--benchmark"):
		printerr("Run headless or pass --benchmark, not a normal career.");quit(2);return
	seed(8751)
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(1280,720)
	var g:=Game.new();g.save_store=Slots.new("user://cycle_card_%d"%OS.get_process_id(),"");g.slot_index=-1
	root.add_child(g);g.set_process(false);g.set_physics_process(false)
	var c:Crowd=g.npc_crowd;var card=g.npc_info
	var snapshots:Array=c.snapshots();var saved:Array=c.profiles.duplicate(true);var wallet:Dictionary=g.economy.snapshot().duplicate(true)
	ck(c.profiles.size()==30 and snapshots.size()==30,"Existing thirty-resident population")
	# Presentation-only projections of all 30 genuine profiles, not a claim that every one is in view.
	for i in c.profiles.size():
		var p:Dictionary=c.profiles[i]
		var row:={"id":i,"profile":p,"state":snapshots[i]}
		card.render(row,false);open(card)
		ck(row_text(card)==expected(p),"Every authored item and repeated movement, in exact order: "+str(i))
		ck(card.cycle_next.text==marker(p),"Actual unmodified cursor for slot "+str(i))
		ck(card.detail_kind.item_count==3 and card.iron_values.size()==3,"Existing third results tab kept")
		for n in 3:card.render(row,false)
	ck(c.profiles==saved and g.economy.snapshot()==wallet,"Repeated opening and reading all cards changed no resident or wallet")
	var id:=2;var p:Dictionary=c.profiles[id];var old:=int(p.cursor)
	c.render_roster(c.profiles,c.snapshots());g.start_npc_watch(id);g.update_npc_features(.16);open(card)
	ck(g.watch_id==id and card.heading.text.contains("Кирилл") and card.cycle_next.text==marker(p),"World watch initially shows Kirill's real pointer")
	# Advance the normal full population. Do not select an exercise, assign a timer or write a cursor.
	var elapsed:=0
	for tick in 21600:
		c.simulate(1./60.,[]);elapsed=tick+1
		if int(p.cursor)!=old:break
	c.render_roster(c.profiles,c.snapshots());g.update_npc_features(.16)
	ck(int(p.cursor)>old and card.cycle_next.text==marker(p),"World update reflects ordinary autonomous movement through the program")
	print("CYCLE_WORLD ",p.name," pointer ",old," -> ",p.cursor," at ",elapsed," ticks; ",card.cycle_next.text,"; phase ",c.agents[id].phase)
	var detached:Dictionary=c.conversation_data(id).duplicate(true);var sample:Dictionary=detached.profile
	var plan:Array=Crowd.Origins.plan(sample);var after:Array=c.profiles.duplicate(true);wallet=g.economy.snapshot().duplicate(true)
	sample.cursor=plan.size();card.render(detached,true);ck(card.cycle_next.text==marker(sample) and card.cycle_next.text.contains("1/"),"Cycle wraps exactly to first item, not an earned set")
	for broken in [-1,0.5,NAN,INF,"1",false,null,1.0e24]:
		sample.cursor=broken;card.render(detached,true)
		ck(card.cycle_next.text=="Позиция в цикле неизвестна" and row_text(card)==expected(sample),"Malformed cursor leaves order known but pointer unknown")
	sample.erase("cursor");card.render(detached,true);ck(card.cycle_next.text=="Позиция в цикле неизвестна","Missing pointer is not first")
	sample.cursor=0;sample.origin_slot=3;card.render(detached,true)
	ck(card.cycle_rows.get_child_count()==0 and card.cycle_next.text=="Личная программа неизвестна","Mismatched resident id never borrows someone else's program")
	sample.erase("origin_slot");card.render(detached,true);ck(card.cycle_rows.get_child_count()==0,"No authored origin, no invented style plan")
	card.render_player(p,detached.state,"guest");ck(card.detail_kind.item_count==2 and not card.cycle_panel.is_visible_in_tree() and card.cycle_rows.get_child_count()==0,"Remote player has no NPC menu or retained data")
	g.start_npc_watch(3);g.update_npc_features(.16);open(card)
	ck(card.heading.text.contains("Илья") and row_text(card)==expected(c.profiles[3]) and card.cycle_next.text==marker(c.profiles[3]),"Selecting another real resident replaces both order and marker")
	card.cycle_button.grab_focus();enter();await frames()
	ck(card.cycle_button.has_focus() and not card.cycle_panel.is_visible_in_tree(),"Actual Enter folds the focused program button")
	enter();await frames()
	ck(card.cycle_panel.is_visible_in_tree() and row_text(card)==expected(c.profiles[3]),"Second physical Enter opens Ilya's program, without moving his pointer")
	for dim in [Vector2i(800,600),Vector2i(1280,720)]:
		root.size=dim;await frames()
		for zoom in [0,2]:
			g.hud_text_index=zoom;g.apply_hud_text_scale();await frames(5)
			ck(g.hud_root.get_global_rect().grow(1.).encloses(card.get_global_rect()),"Expanded real card inside screen "+str(dim)+" scale "+str(zoom))
			for cell:Label in [card.cycle_next,card.cycle_rows.get_child(-1)]:
				card.detail_scroll.ensure_control_visible(cell);await frames()
				ck(cell.is_visible_in_tree() and card.detail_scroll.get_global_rect().grow(2.).encloses(cell.get_global_rect()),"Marker and final authored exercise scroll into view")
	card.cycle_button.button_pressed=false;ck(not card.cycle_panel.is_visible_in_tree() and card.iron_values[0].is_visible_in_tree(),"Fold hides only program, leaving actual recorded results untouched")
	card.render({},false);ck(not card.visible and card.cycle_rows.get_child_count()==0,"Leaving view clears cached rows even when folded")
	ck(c.profiles==after and g.economy.snapshot()==wallet,"Detached damaged samples and repeated UI reads never write any real profile, record, money or cursor")
	print("NPC cycle card: ",checks," checks, ",failures," failures");g.free();quit(1 if failures else 0)
