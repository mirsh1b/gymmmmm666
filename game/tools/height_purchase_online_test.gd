extends SceneTree
# Real co-op local mirror/outbox, no network identity and no owner's saves.
const Game=preload("res://game.gd")
const C=preload("res://career_composition.gd")
const P=preload("res://anatomical_physique.gd")
const H=preload("res://core/height_purchase.gd")
const Shop=preload("res://campus_shop.gd")
const Mirror=preload("res://online_slots.gd")
const Client=preload("res://online_client.gd")
const Map=preload("res://district_map.gd")
const Athlete=preload("res://athlete.gd")
var checks:=0
var bad:=0
func ck(ok:bool,what:String)->void:
	checks+=1
	if not ok:bad+=1;push_error(what)
func _initialize()->void:call_deferred("run")
func remove_tree(path:String)->void:
	var absolute:=ProjectSettings.globalize_path(path)
	if not DirAccess.dir_exists_absolute(absolute):return
	var access:=DirAccess.open(path)
	if access==null:return
	access.list_dir_begin()
	var name:=access.get_next()
	while not name.is_empty():
		if name not in [".",".."]:
			var child:=path.path_join(name)
			if access.current_is_dir():remove_tree(child)
			else:DirAccess.remove_absolute(ProjectSettings.globalize_path(child))
		name=access.get_next()
	access.list_dir_end()
	DirAccess.remove_absolute(absolute)
func run()->void:
	var folder:="user://height_coop_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	var net:=Client.new();root.add_child(net);net.set_process(false);net.key="f".repeat(48);net.role="guest";net.ready_online=false
	var slot:=Mirror.new();ck(slot.configure(net,folder)==OK,"configured isolated real co-op local store")
	var g:=Game.new();g.save_store=slot;g.slot_index=0;g.online_connection=net;g.session_ready=true;g.nickname="Тест роста";g.height_cm=191;g.athlete=Athlete.new();g.athlete.set_height_cm(191);g.athlete.position=Map.SHOP_POINTS.sports;g.campus_shop=Shop.new();g.campus_shop.game=g;g.campus_shop.store="sports";g.campus_shop.visible=true
	g.growth=[1.,1.,1.,1.,1.,1.];g.physique=P.clean({"fat":17.},g.growth);g.economy.balance=1500;g.economy.stock={"meal":1};g.economy.owned={"1:1":true}
	ck(g.save_game() and slot.has_pending_local_backups(),"actual initial co-op slot")
	var original:Dictionary=slot.read_slot(0)
	ck(H.purchase(g) and g.height_cm==192 and g.economy.balance==1000 and slot.read_meta(0).revision==2,"normal co-op purchase")
	ck(H.durable_commit(g) and slot.has_pending_local_backups(),"wallet+height+composition in same verified local outbox")
	# The full mirror replacement can succeed before writing its outbox
	# manifest. Make precisely that later path unwritable in the private fixture.
	var broken:=ProjectSettings.globalize_path(slot.metadata_path(0)+".tmp")
	ck(DirAccess.make_dir_absolute(broken)==OK,"fault injection only sync manifest path")
	ck(H.purchase(g) and g.height_cm==193 and g.athlete.height_cm==193 and g.economy.balance==500,"durable purchase not falsely rolled back if later sync manifest fails")
	ck(H.durable_commit(g) and g.message.contains("синхронизация не подтверждена"),"verified local commit, no server confirmation claim")
	var reopened:=Mirror.new();ck(reopened.configure(net,folder)==OK,"restart isolated mirror")
	var r:=Game.new();r.save_store=reopened;r.slot_index=0;r.load_game();var old:=C.stats(original.composition_v1,191,g.growth,g.physique);var new:=C.stats(r.composition_v1,r.height_cm,r.growth,r.physique)
	ck(r.height_cm==193 and r.economy.balance==500 and r.composition_v1.frame_cm==191 and r.body_mass()==g.body_mass() and old.muscle_kg==new.muscle_kg and old.fat_kg==new.fat_kg,"restart reads the complete atomic purchase")
	# If the mirror itself fails, there is no verified new purchase and both
	# memory state and last known durable snapshot are left intact.
	DirAccess.remove_absolute(broken)
	var blocked:=ProjectSettings.globalize_path(slot.mirror.path_for(0)+".tmp")
	ck(DirAccess.make_dir_absolute(blocked)==OK,"fault injection mirror write path")
	var wallet:Dictionary=g.economy.snapshot();var comp:Dictionary=g.composition_v1.duplicate(true);var before:Dictionary=slot.read_slot(0)
	ck(not H.purchase(g) and g.height_cm==193 and g.athlete.height_cm==193 and H.same_json(g.economy.snapshot(),wallet) and H.same_json(g.composition_v1,comp),"mirror failure rolls actual state back")
	ck(H.same_json(slot.read_slot(0),before),"last durable position and wallet unchanged")
	DirAccess.remove_absolute(blocked)
	ck(H.purchase(g) and g.height_cm==194 and g.economy.balance==0 and H.durable_commit(g),"recovered local write, no duplicated payment")
	ck(not H.purchase(g),"no unfinanced fourth purchase")
	g.athlete.free();g.campus_shop.free();g.free();r.free();net.queue_free();await process_frame
	remove_tree(folder)
	print("HEIGHT COOP: ",checks," checks, ",bad," failures")
	quit(1 if bad else 0)
