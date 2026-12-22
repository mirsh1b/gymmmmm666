extends SceneTree
# Full game/saves test. Never load a personal settings.cfg, NPC roster or a career slot.
const Main=preload("res://main.tscn")
const Slots=preload("res://save_slots.gd")
const District=preload("res://district_map.gd")
var checks:=0
var failures:=0
func check(ok:bool,msg:String)->bool:
	checks+=1
	if not ok:
		failures+=1
		push_error(msg)
	return ok
func _initialize()->void: call_deferred("run")
func run()->void:
	var folder:=OS.get_user_data_dir()
	var audit_name:=folder.get_file().trim_prefix("DvorAudit_")
	var safe_audit:=folder.get_file().begins_with("DvorAudit_") and audit_name.length()==32 and audit_name.is_valid_hex_number(false)
	if not folder.contains("dvor-weather-qa") and not safe_audit:
		printerr("Set XDG_DATA_HOME / APPDATA to a fresh dvor-weather-qa directory.")
		quit(2);return
	var app=Main.instantiate()
	var path:="user://weather_slot_%d"%OS.get_process_id()
	app.store=Slots.new(path,path+"/legacy.json")
	if not check(app.store.write_slot(0,{"nickname":"WeatherQA","height_cm":178,"yard_population":30,"strength":[30,30,30,30,30,30],"endurance":[20,20,20,20,20,20]})==OK,"temporary slot"):
		app.free();quit(1);return
	root.add_child(app)
	await app.start_slot(0)
	if not check(is_instance_valid(app.game) and app.game.session_ready,"actual main.tscn started"):
		quit(1);return
	var g=app.game
	g.set_process(false);g.set_physics_process(false)
	var c=g.npc_crowd
	var w=g.yard.weather
	check(c.agents.size()==30 and c.population_count(c.profiles)==30,"30 simulated residents in real session")
	check(g.weather_select.item_count==8 and g.weather_select.get_item_text(1)=="Дождь" and g.weather_select.get_item_text(2)=="Снег","UI retains legacy choices")
	g.weather_select.select(1)
	g.weather_select.item_selected.emit(1)
	check(w.mode==1 and w.rain.emitting,"actual settings signal starts rain")
	var a:Dictionary=c.agents[0]
	a.pos=Vector3(-7.3,0,19)
	a.phase="rest";a.station=-1;a.visit_left=90.;a.life.leisure_left=3;a.life.breaks=0
	var old_pos:Vector3=a.pos
	var old_sets:int=c.profiles[0].sets
	check(c.begin_social(0,[]) and str(a.phase)=="social_walk" and a.social_kind=="lookaround" and not a.path.is_empty(),"resident selects a real normal navigation path during a break")
	check(a.pos==old_pos and not a.path.is_empty() and District.sheltered_at(a.path.back()),"shelter route ends within existing public building; no teleport")
	for tick in 600:
		if a.phase!="social_walk": break
		c.social_tick(0,1.0/60.0,[])
	check(str(a.phase)=="social" and District.sheltered_at(a.pos),"real resident walks through doorway and reaches cover")
	check(c.profiles[0].sets==old_sets and c.population_count(c.profiles)==30,"no invented sets, population reduction or career side effects")
	w.advance_time(28.)
	check(g.save_game() and app.store.read_slot(0).get("yard_climate",{}).get("wetness",0.0)>.55,"offline career slot checkpoints the physical front")
	var during:Dictionary=a.duplicate(true)
	g.change_weather(0)
	check(a==during,"ending rain does not jump or cancel the current resident activity")
	check(g.yard.weather.climate.selection==0,"menu may return to clear")
	print("WEATHER RESIDENT SCENE %d checks, %d failures"%[checks,failures])
	app.free()
	quit(1 if failures else 0)
