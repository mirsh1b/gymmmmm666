extends RefCounted
const Place=preload("res://world/posing_stage.gd")
const Motion=preload("res://athlete_modules/posing_motion.gd")
const RATE_SECONDS=10.0
const PAY=2
const RESERVATION_SECONDS=42.0
var active:=false
var pose_id:=0
var clock:=0.0
var paid:=0
var bank:=0.0
var renderer=Motion.new()
var attendance_clock:=0.0
var reservations:Dictionary={}
var cooloffs:Dictionary={}

func eligible(g)->bool:
	return g.session_ready and not is_instance_valid(g.online_connection) and not g.mounted and not g.dismounting and not g.active and not g.resting and not g.returning_to_menu and not g.wardrobe_open and g.watch_id<0 and g.death_time<=0.0 and g.slip_time<=0.0 and g.collision_fall_time<0.0 and not g.modal_ui_open() and not g.npc_crowd.duel_active() and not g.weekly_auto_runner.active and (g.sport_meet.meet.registered<0 or g.sport_meet.meet.finalized)

func near(g)->bool:
	return Place.near(g.athlete.position) if is_instance_valid(g.athlete) and not is_instance_valid(g.online_connection) else false

func toggle(g)->bool:
	if active:
		stop(g)
		return true
	if not near(g):return false
	if not eligible(g):
		g.toast="Сцена: закончи текущее действие или турнир."
		g.toast_time=3.0
		return true
	active=true
	pose_id=0;clock=0.0;paid=0;bank=0.0
	renderer=Motion.new()
	# Only render outfit; the saved career's outfit array never changes.
	g.athlete.anatomical_model.set_posing_attire(true)
	g.net_walk_speed=0.0
	g.walk_angular_velocity=0.0
	g.refresh_hud()
	return true

func stop(g)->void:
	if not active:return
	active=false
	bank=0.0
	g.athlete.anatomical_model.set_posing_attire(false)
	g.toast="Показ завершён · +%d ₽"%paid
	g.toast_time=3.0
	g.refresh_hud()

func cycle(g,amount:int)->void:
	if active:
		pose_id=posmod(pose_id+amount,Motion.NAMES.size())
		g.refresh_hud()

func caption()->String:
	return "ПОЗИНГ · %d/12 %s · +%d ₽\n[←/→] Поза · [E] Завершить"%( [pose_id+1,Motion.NAMES[pose_id],paid] )

func step(g,dt:float)->bool:
	if not active:return false
	if not eligible(g) or not near(g):
		stop(g)
		return false
	g.net_walk_speed=0.0
	g.yard.target=g.athlete.position+Vector3(0,1.20,0)
	renderer.render(g.athlete,pose_id,dt,g.growth,Place.YAW)
	# Reward only completed, rendered active play slices; no OS/world-time catchup,
	# no saved fractional progress or active state, and no earnings during menus.
	var elapsed:float=clampf(dt,0.0,0.1)
	clock+=elapsed
	bank+=elapsed
	if bank>=RATE_SECONDS:
		var old:Dictionary=g.economy.snapshot()
		var amount:int=g.economy.credit(PAY,"Позинг · показ")
		if g.save_game():
			paid+=amount;bank-=RATE_SECONDS
		else:
			g.economy.restore(old,g.records,g.outfit,g.total_training)
			stop(g)
			return false
	g.message=caption()
	return true

func release(crowd,i:int)->void:
	if i<crowd.agents.size():
		var a:Dictionary=crowd.agents[i]
		if str(a.get("social_kind","")) in ["pose_stage","pose_watch"]:
			a.phase="rest";a.social_kind="";a.path=[];a.speed=0.0;a.timer=3.0
	if reservations.has(i):cooloffs[i]=18.0
	reservations.erase(i)

func attendance(g,dt:float)->void:
	var c=g.npc_crowd
	if not is_instance_valid(c) or c.online or not c.authority or not c.navigation_ready:return
	attendance_clock+=minf(dt,0.2)
	if attendance_clock<1.6:return
	attendance_clock=0.0
	for i in cooloffs.keys():
		cooloffs[i]=float(cooloffs[i])-1.6
		if float(cooloffs[i])<=0.0:cooloffs.erase(i)
	for i in reservations.keys():
		var a:Dictionary=c.agents[i]
		if bool(a.get("population_absent",false)) or c.protected_resident(i) or str(a.get("social_kind","")) not in ["pose_stage","pose_watch"]:
			release(c,i)
	# Nearby free residents independently seek the stage. One slot always
	# remains reserved for the player, even when nobody is currently posing.
	var candidates:Array=[]
	for i in c.agents.size():
		var a:Dictionary=c.agents[i]
		if reservations.has(i) or cooloffs.has(i) or bool(a.get("population_absent",false)) or bool(a.get("away",false)) or str(a.phase)!="rest" or c.protected_resident(i) or int(a.get("party_id",0))>0:continue
		if int(c.profiles[i].get("age",18))<18:continue
		var distance:float=Vector3(a.pos).distance_to(Place.CENTER)
		if distance<28.0:candidates.append([distance,i])
	candidates.sort_custom(func(a,b):return float(a[0])<float(b[0]))
	for spot_index in range(Place.SPOTS.size()+Place.AUDIENCE.size()):
		if reservations.values().any(func(row):return int(row.slot)==spot_index):continue
		var performer:=spot_index<Place.SPOTS.size()
		var target:Vector3=Place.SPOTS[spot_index] if performer else Place.AUDIENCE[spot_index-Place.SPOTS.size()]
		for row in candidates:
			var i:int=row[1]
			if reservations.has(i):continue
			if not c.social_route(i,target,"pose_stage" if performer else "pose_watch",RESERVATION_SECONDS):continue
			if c.agents[i].path.is_empty() or Vector3(c.agents[i].path[-1]).distance_to(target)>0.12:
				c.abandon_walk(i)
				continue
			reservations[i]={"slot":spot_index,"target":target,"left":RESERVATION_SECONDS,"performer":performer}
			break

func resident_tick(c,i:int,dt:float)->bool:
	var a:Dictionary=c.agents[i]
	if not reservations.has(i):
		# Stale checkpoint after a load cannot retain a stage reservation.
		if str(a.get("social_kind","")) in ["pose_stage","pose_watch"]:release(c,i)
		return false
	var row:Dictionary=reservations[i]
	if str(a.get("social_kind","")) not in ["pose_stage","pose_watch"] or c.protected_resident(i):
		release(c,i);return false
	row.left=float(row.left)-dt
	if float(row.left)<=0.0:
		release(c,i);return false
	c.Train.recover(c.profiles[i],dt)
	if str(a.phase)=="social_walk":
		if c.advance_path(i,dt,c.Life.walk_speed(c.profiles[i],i,true)):
			if Vector3(a.pos).distance_to(row.target)>0.12:
				release(c,i);return false
			a.phase="social";a.speed=0.0;a.social_time=0.0
		return true
	if str(a.phase)!="social":
		release(c,i);return false
	a.social_time=float(a.social_time)+dt
	c.face_point(a,Vector3(a.pos)+Vector3(0,0,1 if row.performer else -1),dt)
	return true
