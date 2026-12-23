extends SceneTree
const Game=preload("res://game.gd")
const Slots=preload("res://save_slots.gd")
const D=preload("res://district_map.gd")
const Staff=preload("res://world/shop_staff.gd")
var failures:=0
func ck(ok:bool,why:String)->void:
	if not ok:failures+=1;push_error(why)
func _initialize()->void:call_deferred("_run")
func _run()->void:
	var g:=Game.new()
	g.slot_index=-1;g.save_store=Slots.new("user://shop_staff_%d"%OS.get_process_id(),"")
	root.add_child(g);g.set_process(false);g.set_physics_process(false)
	var c=g.npc_crowd
	var staff=g.get_node("ShopStaff")
	var original:Array=staff.staff.duplicate()
	for n in [30,1,16,30]:
		ck(g.request_npc_count(n),"Host slider rejected %d"%n)
		c._render_local_roster(true)
		ck(int(g.npc_count_settings().current)==n,"Changed resident count")
		var actual:=0
		for resident in c.actors:
			if is_instance_valid(resident):actual+=1
		ck(actual==n and staff.staff.size()==2,"Exactly %d residents and two independent traders"%n)
		for i in 2:
			var actor=staff.staff[i]
			var id:String=Staff.STORES[i]
			ck(actor==original[i] and actor.global_position==Staff.POSITIONS[i],"Named clerk never despawns")
			ck(D.zone_at(actor.position)==id,"Seller behind the correct counter")
			ck(D.shop_at(D.SHOP_POINTS[id])==id and not g.walk_static_blocked(D.SHOP_POINTS[id]),"Customer interaction accessible")
			ck(g.walk_static_blocked(actor.position),"Cannot enter body of seller")
			ck(actor.height_cm==Staff.HEIGHT[i] and is_equal_approx(float(actor.get_meta("game_mass_kg")),Staff.MASS[i]),"Actual physique mass and height")
			ck(actor.anatomical_model.material_slots[0].next_pass!=null,"Staff uniform is equipped")
	print("SHOP_STAFF failures=",failures," sliders=30/1/16/30, sellers=2, cm=",Staff.HEIGHT," kg=",Staff.MASS)
	g.free();quit(0 if failures==0 else 1)
