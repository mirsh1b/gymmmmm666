extends SceneTree
## Real online local mirror/outbox fixture; separately replay exact saved
## JSON in the actual Python WebSocket host test. No user's network identity.
const G=preload("res://game.gd")
const C=preload("res://career_composition.gd")
const Mirror=preload("res://online_slots.gd")
const Client=preload("res://online_client.gd")
class CaptureClient:
	extends "res://online_client.gd"
	var last_packet:Dictionary={}
	func send(data:Dictionary)->Error:
		last_packet=data.duplicate(true)
		return OK
const DT=1./60.
var checks:=0;var bad:=0
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:bad+=1;printerr("FAIL ",msg)
func near(a:float,b:float)->bool:return absf(a-b)<1.e-7
func _initialize()->void:call_deferred("go")
func go()->void:
	var folder:="user://nutrition-online-%d"%Time.get_ticks_usec()
	var net:=CaptureClient.new();root.add_child(net);net.set_process(false);net.key="f".repeat(48);net.role="guest";net.ready_online=false
	var store:=Mirror.new();ck(store.configure(net,folder)==OK,"actual co-op local mirror configured")
	var g:=G.new();g.save_store=store;g.slot_index=0;g.online_connection=net;g.nickname="Сушка QA";g.height_cm=167;g.growth.fill(.6);g.physique=G.Physique.clean({"fat":18.},g.growth);g.strength.fill(73.);g.endurance.fill(140.);g.nutrition.restore({"kcal":0.});g.economy.balance=200
	ck(g.save_game() and store.has_pending_local_backups(),"real initial durable co-op slot")
	var start:=C.stats(g.composition_v1,g.height_cm,g.growth,g.physique)
	ck(g.economy.purchase_stock("meal","Обед") and g.economy.consume_stock("meal") and g.nutrition.consume("meal"),"real paid food and quality reserve")
	g.exercise=1;g.mass=0.;g.reset_set();g.active=true
	for tick in range(3600):
		if g.failed or g.reps>=5:break
		g.control_cooldown=maxf(0.,g.control_cooldown-DT);g.decay_training_dose(DT);g.dynamic_step(DT,not g.reached_top,g.sway>=.34 and g.control_cooldown<=0.);g.total_training+=DT
	ck(g.reps==5 and not g.failed,"actual five paid clean units");g.finish_set()
	var end:=C.stats(g.composition_v1,g.height_cm,g.growth,g.physique);var packet:=G.Physique.packet(g.physique,g.local_pump,g.skin_sweat)
	ck(end.fat_kg<start.fat_kg and end.muscle_kg>=start.muscle_kg and g.nutrition.quality_kcal>0. and g.economy.balance==182,"paid cut in co-op, no old muscle loss")
	ck(packet.size()==25 and G.Physique.unpack(packet,g.growth)==g.physique and near(float(end.total_kg),g.body_mass()),"same remote packet length and canonical physical mass")
	var revision:=int(store.read_meta(0).revision);var actual:=store.read_slot(0)
	ck(revision>=2 and actual.has("composition_v1") and actual.composition_v1.has("nutrition_frame") and actual.nutrition.has("quality_kcal") and not actual.nutrition.has("fat_mode"),"older schema plus optional validated fields, no derived UI metadata")
	var reopened:=Mirror.new();ck(reopened.configure(net,folder)==OK,"reopen existing co-op mirror")
	var reader:=G.new();reader.save_store=reopened;reader.slot_index=0;reader.load_game();var recovered:=C.stats(reader.composition_v1,reader.height_cm,reader.growth,reader.physique)
	ck(near(end.total_kg,recovered.total_kg) and near(end.fat_kg,recovered.fat_kg) and near(end.muscle_kg,recovered.muscle_kg) and near(g.nutrition.quality_kcal,reader.nutrition.quality_kcal) and reader.economy.balance==182,"actual durable local co-op reopen")
	net.ready_online=true
	ck(net.write_slot(0,actual)==OK and net.last_packet.type=="save" and net.last_packet.data._coop_revision is int,"actual client write_slot normalizes mirror revision and generates transport packet")
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--wire="):
			var f:=FileAccess.open(a.trim_prefix("--wire="),FileAccess.WRITE)
			ck(f!=null,"exact actual wire fixture opened")
			if f!=null:f.store_string(JSON.stringify({"slot":net.last_packet.data,"motion":{"physique":packet,"height_cm":g.height_cm},"mass":end.total_kg},"",true,true));f.close()
	g.free();reader.free();net.queue_free();await process_frame
	print("NUTRITION ONLINE MIRROR ",checks," checks ",bad," failures");quit(1 if bad else 0)
