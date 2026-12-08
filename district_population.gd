extends Node3D
# Static roster + shared-clock routines. These are ambient district residents,
# separate from the five authoritative, persistent competitive athletes.
const Athlete = preload("res://athlete.gd")
const Balance = preload("res://training_balance.gd")
const Train = preload("res://npc_training.gd")
const Fighter = preload("res://combat_fighter.gd")
const BoxingAnimation = preload("res://combat_animation.gd")
const District = preload("res://district_map.gd")
const COUNT = 25
const FULL_BUDGET = 8
const FULL_RADIUS = 19.0
const LABEL_RADIUS = 8.0
const VISIBLE_RADIUS = 45.0
# Name, role, zone, personality, reputation, strength bonus, primary position, rest position.
const ROSTER = [
	["Глеб","Атлет","gym","Упорный",30,18,Vector2(-3,-11),Vector2(-2,-14)],
	["Стас","Атлет","gym","Спокойный",23,12,Vector2(0,-11),Vector2(0,-14)],
	["Марат","Атлет","gym","Амбициозный",38,24,Vector2(3,-11),Vector2(2,-14)],
	["Руслан","Атлет","gym","Общительный",19,8,Vector2(-2,-13),Vector2(-3,-10)],
	["Борис","Тренер","gym","Требовательный",65,32,Vector2(2,-13),Vector2(3,-10)],
	["Виктор","Боксёр","boxing","Сдержанный",40,19,Vector2(21.5,24),Vector2(20,30)],
	["Арсен","Боксёр","boxing","Напористый",35,22,Vector2(24.5,26),Vector2(26,30)],
	["Тихон","Боксёр","boxing","Упрямый",26,12,Vector2(16.5,22.5),Vector2(17,29)],
	["Семён","Тренер по боксу","boxing","Внимательный",71,28,Vector2(29.5,23.5),Vector2(29,29)],
	["Алексей","Житель","peace_park","Дружелюбный",12,0,Vector2(-22,19),Vector2(-22,28)],
	["Фёдор","Житель","peace_park","Молчаливый",8,2,Vector2(-29,26),Vector2(-24,33)],
	["Валерий","Житель","peace_park","Разговорчивый",15,3,Vector2(-15,26),Vector2(-20,33)],
	["Гриша","Житель","north_square","Любопытный",10,0,Vector2(-4,-23),Vector2(-10,-21)],
	["Леонид","Житель","north_square","Спокойный",14,4,Vector2(4,-23),Vector2(10,-21)],
	["Виталий","Житель","central_square","Весёлый",11,2,Vector2(-3,24),Vector2(-2,33)],
	["Ярослав","Житель","central_square","Серьёзный",17,5,Vector2(3,30),Vector2(2,21)],
	["Костя","Запад","west_gang","Суровый",54,22,Vector2(-22,48),Vector2(-27,46)],
	["Сергей","Запад","west_gang","Лояльный",34,14,Vector2(-30,48),Vector2(-30,42)],
	["Андрей","Запад","west_gang","Нервный",22,7,Vector2(-14,48),Vector2(-15,42)],
	["Назар","Восток","east_gang","Хладнокровный",55,23,Vector2(22,48),Vector2(27,46)],
	["Тарас","Восток","east_gang","Самоуверенный",32,13,Vector2(30,48),Vector2(30,42)],
	["Вова","Восток","east_gang","Осторожный",20,6,Vector2(14,48),Vector2(15,42)],
	["Юрий","Судья","arena","Справедливый",60,10,Vector2(0,42),Vector2(0,54)],
	["Василий","Прохожий","street","Наблюдательный",9,1,Vector2(-9,16),Vector2(-9,38)],
	["Пётр","Прохожий","street","Общительный",10,2,Vector2(9,38),Vector2(9,16)]
]
var game: Node
var profiles: Array[Dictionary] = []
var plans: Array[Dictionary] = []
var actors: Dictionary = {}
var markers: Array[Node3D] = []
var free_actors: Array[Node3D] = []
var samples: Array[Dictionary] = []
var grid := AStarGrid2D.new()
var selection_clock := 1.0

func setup(owner: Node) -> void:
	game = owner
	build_routes()
	for i in range(COUNT):
		var marker := make_marker(profiles[i])
		add_child(marker)
		markers.append(marker)
		marker.hide()

func cell(point: Vector2) -> Vector2i:
	return Vector2i(roundi(point.x*2.0),roundi(point.y*2.0))

func point(id: Vector2i) -> Vector3:
	return Vector3(float(id.x)*0.5,0,float(id.y)*0.5)

func open_cell(at: Vector2) -> Vector2i:
	var id := cell(at)
	for radius in range(0,7):
		for x in range(-radius,radius+1):
			for z in range(-radius,radius+1):
				var c := id+Vector2i(x,z)
				if grid.region.has_point(c) and not grid.is_point_solid(c):
					return c
	return Vector2i(0,12)

func build_routes() -> void:
	grid.region = Rect2i(int(District.MIN_X*2),int(District.MIN_Z*2),int((District.MAX_X-District.MIN_X)*2)+1,int((District.MAX_Z-District.MIN_Z)*2)+1)
	grid.cell_size = Vector2(0.5,0.5)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	for x in range(grid.region.position.x,grid.region.end.x):
		for z in range(grid.region.position.y,grid.region.end.y):
			var id := Vector2i(x,z)
			if game.walk_blocked(point(id)):
				grid.set_point_solid(id,true)
	for i in range(COUNT):
		var row: Array = ROSTER[i]
		var strength: Array = Balance.BASE_STRENGTH.duplicate()
		var endurance: Array = Balance.BASE_ENDURANCE.duplicate()
		var growth: Array = []
		var bonus := float(row[5])
		for channel in range(6):
			var variation := float((i*3+channel*5)%7)-3.0
			strength[channel] = maxf(10.0,float(strength[channel])+bonus+variation)
			endurance[channel] = maxf(10.0,float(endurance[channel])+bonus*0.65+variation)
			growth.append(clampf(bonus*0.007+variation*0.004,0.0,1.0))
		var faction := str(row[1]) if i in range(16,22) else ""
		var outfit := [i%4,(i/2)%4,(i/3)%4,(i/5)%4]
		if faction=="Запад":
			outfit=[3,2,i%2,0]
		elif faction=="Восток":
			outfit=[2,1,i%2,0]
		var profile := {"id":"district_%02d"%i,"name":str(row[0]),"role":str(row[1]),"home":str(row[2]),"personality":str(row[3]),"reputation":int(row[4]),"strength":strength,"endurance":endurance,"growth":growth,"fatigue":[0.0,0.0,0.0,0.0,0.0,0.0],"grip":78.0+bonus,"grip_endurance":32.0+bonus*0.7,"grip_fatigue":0.0,"power":32.0+bonus*0.8,"hair":i%10,"outfit":outfit,"faction":faction,"records":{}}
		Train.migrate(profile)
		profile.mass=Train.mass(profile)
		profiles.append(profile)
		var primary := open_cell(row[6])
		var rest := open_cell(row[7])
		var route := grid.get_id_path(primary,rest)
		var way: Array[Vector3] = []
		var cumulative: Array[float] = [0.0]
		for id in route:
			var p := point(id)
			if not way.is_empty():
				cumulative.append(cumulative.back()+way.back().distance_to(p))
			way.append(p)
		if way.is_empty():
			push_error("Missing district route %d"%i)
			way.append(point(primary))
		var speed := 1.1+float(i%5)*0.14
		var distance := float(cumulative.back())
		plans.append({"way":way,"lengths":cumulative,"distance":distance,"speed":speed,"travel":distance/speed,"work":18.0+float(i%6)*3.0,"rest":8.0+float(i%4)*4.0,"offset":float(i*17+3),"start":way.front(),"end":way.back()})

func route_sample(plan: Dictionary, distance: float, backwards: bool) -> Dictionary:
	var way: Array = plan.way
	var lengths: Array = plan.lengths
	if way.size()<2:
		return {"position":way[0],"yaw":0.0,"speed":0.0}
	var d := clampf(distance,0.0,float(plan.distance))
	var index := 1
	while index<lengths.size()-1 and float(lengths[index])<d:
		index+=1
	var a: Vector3 = way[index-1]
	var b: Vector3 = way[index]
	var direction := (b-a).normalized()
	var weight := (d-float(lengths[index-1]))/maxf(0.0001,float(lengths[index])-float(lengths[index-1]))
	if backwards:
		direction=-direction
	return {"position":a.lerp(b,weight),"yaw":atan2(-direction.x,-direction.z),"speed":float(plan.speed)}

# Identical on all clients for the same server time; no local random decisions.
func sample(id: int, seconds: float) -> Dictionary:
	var plan: Dictionary = plans[id]
	var travel := float(plan.travel)
	var work := float(plan.work)
	var rest := float(plan.rest)
	var t := fposmod(seconds+float(plan.offset),work+rest+2.0*travel)
	var result: Dictionary
	if t<work:
		var activity := "Отдыхает"
		if id<4:
			activity="Разминка"
		elif id==4 or id==8:
			activity="Наблюдает"
		elif id<8:
			activity="Боксирует"
		elif id in range(16,22):
			activity="На районе"
		elif id==22:
			activity="Следит за ареной"
		var yaw := float(id%8)*TAU/8.0
		if id==5 or id==6:
			var direction: Vector3 = plans[11-id].start-plan.start
			yaw=atan2(-direction.x,-direction.z)
		elif id==7:
			yaw=PI
		result={"position":plan.start,"yaw":yaw,"speed":0.0,"activity":activity,"phase":t}
	elif t<work+travel:
		result=route_sample(plan,(t-work)*float(plan.speed),false)
		result.activity="Идёт"
	elif t<work+travel+rest:
		result={"position":plan.end,"yaw":float(id%8)*TAU/8.0,"speed":0.0,"activity":"Отдыхает","phase":t}
	else:
		result=route_sample(plan,float(plan.distance)-(t-work-travel-rest)*float(plan.speed),true)
		result.activity="Идёт"
	return result

func make_marker(profile: Dictionary) -> Node3D:
	var root := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color=Color("#8d9496") if str(profile.faction).is_empty() else (Color("#77454a") if profile.faction=="Запад" else Color("#4c6b83"))
	var torso := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius=0.25
	mesh.height=1.38
	mesh.radial_segments=6
	mesh.rings=2
	torso.mesh=mesh
	torso.material_override=mat
	torso.position.y=0.78
	root.add_child(torso)
	var head := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius=0.14
	sphere.height=0.28
	sphere.radial_segments=6
	sphere.rings=3
	head.mesh=sphere
	head.position.y=1.6
	var skin := StandardMaterial3D.new()
	skin.albedo_color=Color("#ac927e")
	head.material_override=skin
	root.add_child(head)
	return root

func acquire(id: int) -> void:
	var model: Node3D
	if free_actors.is_empty():
		model=Node3D.new()
		var actor := Athlete.new()
		model.add_child(actor)
		var tag := Label3D.new()
		tag.name="Tag"
		tag.font_size=32
		tag.pixel_size=0.004
		tag.billboard=BaseMaterial3D.BILLBOARD_ENABLED
		tag.outline_size=7
		tag.position.y=2.16
		model.add_child(tag)
		add_child(model)
	else:
		model=free_actors.pop_back()
	var profile: Dictionary = profiles[id]
	var actor: Athlete = model.get_child(0)
	actor.anatomical_model.set_hairstyle(int(profile.hair))
	actor.anatomical_model.set_outfit(profile.outfit)
	var fighter := Fighter.new()
	fighter.configure(profile)
	model.set_meta("fighter",fighter)
	model.show()
	actors[id]=model

func release(id: int) -> void:
	var model: Node3D = actors[id]
	model.hide()
	actors.erase(id)
	free_actors.append(model)

func district_time() -> float:
	var net = game.online_connection
	if is_instance_valid(net):
		return net.district_time()
	return Time.get_unix_time_from_system()

func _process(dt: float) -> void:
	if not is_instance_valid(game) or not is_instance_valid(game.athlete):
		return
	var seconds := district_time()
	if seconds<0.0 or not is_visible_in_tree():
		hide_models()
		return
	var viewer: Vector3 = game.athlete.position
	samples.clear()
	for i in range(COUNT):
		var state := sample(i,seconds)
		samples.append(state)
		var marker: Node3D = markers[i]
		marker.position=state.position
		marker.rotation.y=state.yaw
		marker.visible=not actors.has(i) and viewer.distance_to(marker.position)<VISIBLE_RADIUS
	selection_clock+=dt
	if selection_clock>=0.25:
		selection_clock=0.0
		select_nearby(viewer)
	for id in actors:
		var model: Node3D = actors[id]
		var state: Dictionary = samples[id]
		var profile: Dictionary = profiles[id]
		model.position=state.position
		var actor: Athlete = model.get_child(0)
		actor.rotation.y=lerp_angle(actor.rotation.y,float(state.yaw),1.0-exp(-dt*12.0))
		var tag: Label3D = model.get_node("Tag")
		tag.visible=viewer.distance_to(model.position)<LABEL_RADIUS
		var title := "%s · %s\n%s"%[profile.name,profile.role,state.activity]
		if tag.text!=title:
			tag.text=title
		if state.activity=="Разминка":
			var phase := fposmod(float(state.phase),2.3)/2.3
			actor.pose(1,0.5-0.5*cos(phase*TAU),0.0,1.0,0.0,profile.growth,0,false,1.0,dt)
		elif state.activity=="Боксирует":
			var fighter = model.get_meta("fighter")
			var phase := fposmod(float(state.phase),1.6)
			fighter.state=Fighter.QUICK if phase<0.5 else Fighter.IDLE
			fighter.duration=0.5
			fighter.contact=0.19
			fighter.age=phase
			fighter.side=1 if int(float(state.phase)/1.6)%2==0 else -1
			fighter.guarding=phase>=0.5
			BoxingAnimation.pose(actor,fighter,profile.growth,float(state.phase),0.0,dt,1.0,0.0)
		else:
			actor.walk(dt,float(state.speed),profile.growth)

func select_nearby(viewer: Vector3) -> void:
	var ranking: Array = []
	for i in range(COUNT):
		var p: Vector3 = samples[i].position
		var distance := viewer.distance_to(p)
		# Hysteresis prevents churn at the detail cutoff.
		if distance<FULL_RADIUS+(2.0 if actors.has(i) else 0.0):
			ranking.append([distance-(1.0 if actors.has(i) else 0.0),i])
	ranking.sort_custom(func(a,b): return a[0]<b[0])
	var wanted: Array[int] = []
	for i in range(mini(FULL_BUDGET,ranking.size())):
		wanted.append(int(ranking[i][1]))
	for id in actors.keys():
		if not id in wanted:
			release(id)
	for id in wanted:
		if not actors.has(id):
			acquire(id)
		markers[id].hide()

func hide_models() -> void:
	for marker in markers:
		marker.hide()
	for id in actors.keys():
		release(id)
	selection_clock=1.0

# Read-only API for dialogue/faction developers. No changes to the old duel IDs.
func nearby_profiles(origin: Vector3, radius: float = 3.0) -> Array:
	var result: Array = []
	var seconds := district_time()
	if seconds<0.0:
		return result
	for i in range(COUNT):
		var state := sample(i,seconds)
		if origin.distance_to(state.position)<=radius:
			var data := profiles[i].duplicate(true)
			data["position"]=state.position
			data["activity"]=state.activity
			result.append(data)
	return result
