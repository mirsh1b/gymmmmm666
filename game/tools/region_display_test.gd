extends SceneTree
# A measured appearance can differ from six strength/endurance values and from
# the network fallback. Every player-facing surface must report the same units.
const Game=preload("res://game.gd")
const Slots=preload("res://save_slots.gd")
const Body=preload("res://anatomical_physique.gd")
const ROSTER=["Грудь","Спина","Плечи","Пресс","Бицепс","Трицепс","Предплечья","Ноги"]
var checks:=0
var failed:=0
func expect(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failed+=1;push_error(msg)
func _initialize()->void:call_deferred("run")
func run()->void:
	var g:=Game.new();var d:="user://region_ui_%d"%Time.get_ticks_usec()
	g.save_store=Slots.new(d,d.path_join("unused.json"));g.slot_index=1;root.add_child(g);await process_frame
	g.set_process(false);g.set_physics_process(false)
	var raw:Array=[]
	for i in 16:raw.append(float(i+1)/10.0)
	g.physique=Body.clean({"groups":raw},g.growth)
	var expected:=[.1,.25,1.05,.45,1.25,1.45,1.6,.75]
	expect(Body.REGION_NAMES==ROSTER,"Exactly the owner's eight names in the same order")
	g.open_character_menu()
	expect(g.character_bars.size()==8 and g.character_values.size()==8,"Only eight body development rows")
	for i in 8:
		expect(g.character_values[i].text=="%.1f%%"%(expected[i]/1.6*100.0),"Player development "+ROSTER[i])
	root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85
	for dim in [Vector2i(800,600),Vector2i(1280,720),Vector2i(1920,1080)]:
		root.size=dim;for wait in 5:await process_frame
		var px:=root.get_stretch_transform().get_scale().y
		expect(g.card_shell.get_global_rect().grow(1).encloses(g.character_summary.get_global_rect()) and g.character_values[0].get_theme_font_size("font_size")*px>=14.0,"Profile physical typography and header "+str(dim))
		if dim.x==800:
			expect(g.card_buttons.visible and g.profile_sheets[0].visible and not g.profile_sheets[1].visible,"Eight groups first in small window")
			g.card_buttons.get_child(1).pressed.emit();expect(g.profile_sheets[1].visible and not g.profile_sheets[0].visible,"Small window switches to actual functional figures")
		elif dim.x==1920:expect(g.profile_sheets[0].visible and g.profile_sheets[1].visible,"Desktop displays both cards")
	g.close_character_menu()
	g.toggle_physique_studio()
	for i in 8:
		expect(g.physique_studio.development_labels[i].text==g.character_values[i].text,"Mirror equals profile "+ROSTER[i])
	for dim in [Vector2i(800,600),Vector2i(1280,720)]:
		root.size=dim;for wait in 5:await process_frame
		var px:=root.get_stretch_transform().get_scale().y
		expect(g.physique_studio.development_labels[0].get_theme_font_size("font_size")*px>=14 and g.physique_studio.mirror_sidebar.size.x*px>=245,"Mirror measurements remain readable "+str(dim))
	g.physique_studio.close_studio()
	g.toggle_record_book();expect(g.record_book.body_regions.size()==8,"Journal receives this athlete's authoritative region data")
	g.record_book.toggle_regions()
	for i in 8:
		var ok:=false
		for label in g.record_book.list.find_children("*","Label",true,false):
			if label.text!=ROSTER[i]:continue
			for sibling in label.get_parent().get_children():
				if sibling is Label and sibling.text==g.character_values[i].text:ok=true
		expect(ok,"Expanded journal "+ROSTER[i])
	g.record_book.hide()
	var p:Dictionary=g.npc_crowd.profiles[0].duplicate(true);p.physique=g.physique
	var state:Array=g.npc_crowd.snapshots()[0]
	var card=g.npc_info
	card.render({"profile":p,"state":state,"id":0},false)
	card.detail_button.button_pressed=true;card.detail_kind.select(0);card.show_detail_kind(0)
	for i in 8:expect(card.region_labels[i].text==g.character_values[i].text,"Resident "+ROSTER[i])
	var netp:=p.duplicate();netp.erase("physique")
	card.render_player(netp,state,"guest");expect(card.detail_kind.is_item_disabled(0) and card.condition_details.visible,"No appearance data does not fabricate percentages")
	card.render_player(netp,state,"guest",Body.packet(g.physique,Body.zero6(),0.0));card.detail_kind.select(0);card.show_detail_kind(0)
	for i in 8:expect(card.region_labels[i].text==g.character_values[i].text,"Known remote packet "+ROSTER[i])
	expect(card.rows.size()==6 and not card.rows[0].text.contains("%"),"Strength/endurance values do not impersonate eight development percentages")
	g.queue_free();await create_timer(.2).timeout;print("Region display: %d checks, %d failures"%[checks,failed]);quit(int(failed>0))
