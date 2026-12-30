extends RefCounted
## Small, purposeful outings during a resident's own leisure decisions. A stop
## is a real observation point paired with the object one can see from there.
## No new phase, packet/save field, scene object, income or training reward.
const District=preload("res://district_map.gd")
const Life=preload("res://npc_life.gd")
const VIEW={
	"fruit_s":[Vector3(-6.40,0,16.3),Vector3(-7.70,0,16.3),"Отсюда хорошо видно, что на лотке."],
	"fruit_n":[Vector3(-6.40,0,21.7),Vector3(-7.70,0,21.7),"Я только яблоки смотрю. Проходи."],
	"sport_s":[Vector3(11.25,0,17.4),Vector3(13.40,0,17.7),"Посмотрю, что выставили на стойке."],
	"sport_n":[Vector3(11.25,0,20.6),Vector3(13.40,0,20.3),"Отсюда витрину лучше видно."],
	"board_s":[Vector3(15.85,0,2.55),District.EVENT_BOARD,"Гляну, что нового на доске турниров."],
	"board_n":[Vector3(15.85,0,5.45),District.EVENT_BOARD,"Я только расписание смотрю, в очередь не встаю."],
	"gate_map":[Vector3(-4.3,0,32.45),Vector3(-4.3,0,31.),"Здесь на схеме весь двор виден."],
	"plaza_map":[Vector3(4.,0,16.45),Vector3(4.,0,15.),"Вот тут поворот к залу, за площадкой."]
}
# Existing immutable roster slots. Neighbours in the same district need not
# share an errand: e.g. the caretaker alternates his noticeboard and gate rounds.
# Regulars 0..9 keep their training quota unchanged.
const ROUTINES=[
	["sport_s","board_s"], ["board_n","sport_s"], ["sport_n","plaza_map"], ["board_s","sport_n"],
	["fruit_s","plaza_map"], ["fruit_n","gate_map"], ["plaza_map","fruit_n"],
	["board_n","plaza_map"], ["gate_map","board_n"], ["fruit_s","sport_s"], ["sport_n","fruit_n"],
	["board_s","fruit_n"], ["fruit_n","board_n"], ["gate_map","fruit_s"],
	["sport_s","gate_map"], ["board_n","sport_n"], ["plaza_map","sport_s"],
	["board_s","gate_map"], ["gate_map","plaza_map"], ["fruit_s","plaza_map"]
]
const MAX_VIEWERS=4
const TAG_VISIT="visit:"
const TAG_BACK="back:"

static func tag(a:Dictionary,prefix:String)->String:
	var value:=str(a.get("social_next",""))
	if not value.begins_with(prefix):return ""
	var key:=value.trim_prefix(prefix)
	return key if VIEW.has(key) else ""

static func owns(a:Dictionary)->bool:
	if not str(a.get("phase","")) in ["social","social_walk"]:return false
	return (a.social_kind=="lookaround" and not tag(a,TAG_VISIT).is_empty()) or (a.social_kind=="stroll" and not tag(a,TAG_BACK).is_empty())

static func clear(a:Dictionary)->void:
	if a.get("social_next","")=="":return
	if not tag(a,TAG_VISIT).is_empty() or not tag(a,TAG_BACK).is_empty():
		a.social_next=""

static func at_home(c,i:int,zone:String,home:String)->bool:
	if zone==home:return true
	# "street" is the unlabelled circulation network, not one polygon. In
	# particular Vasily's real home point overlaps the central square; sending
	# him to that same point forever prevents every proper leisure decision.
	if home!="street":return false
	var pos:Vector3=c.agents[i].pos
	return pos.distance_to(c.local_point(i,false))<.70 or pos.distance_to(c.local_point(i,true))<.70

static func spot_free(c,i:int,point:Vector3)->bool:
	var n:=0
	for person in c.human_points.values():
		if Vector3(person).distance_to(point)<1.15:return false
	for j in c.agents.size():
		if i==j:continue
		var other:Dictionary=c.agents[j]
		if bool(other.get("away",false)) or bool(other.get("population_absent",false)):continue
		if Vector3(other.pos).distance_to(point)<1.05:return false
		if str(other.phase) in ["walk","social_walk"] and not other.path.is_empty() and Vector3(other.path[-1]).distance_to(point)<1.05:return false
		if str(other.phase) in ["social","social_walk"] and str(other.social_kind)=="lookaround" and not tag(other,TAG_VISIT).is_empty():n+=1
	return n<MAX_VIEWERS

static func try_depart(c,i:int)->bool:
	if not c.authority or not c.navigation_ready or i<10 or i>=10+ROUTINES.size():return false
	var a:Dictionary=c.agents[i]
	var p:Dictionary=c.profiles[i]
	if str(a.phase)!="rest" or not str(a.get("social_next","")).is_empty() or float(a.life.training_left)<34. or Life.fatigue(p)>42.:return false
	# Use the counter already advanced by a genuine break, not wall-clock
	# time. Saving/reopening cannot advance the round or repeat its window.
	var first:=1+posmod(i*7,4)
	var cadence:=4+posmod(i+Life.temperament(p),4)
	var count:=int(a.life.breaks)-first
	if count<0 or posmod(count,cadence)!=0 or not c.can_chat(i) or c.protected_resident(i):return false
	var game:Node=c.owner_game
	if is_instance_valid(game) and "yard" in game and is_instance_valid(game.yard) and "weather" in game.yard and game.yard.weather.mode in [1,2]:return false
	var habit:Array=ROUTINES[i-10]
	var index:=floori(float(count)/float(cadence))%habit.size()
	# One real alternate, no retry loop when an approach/doorway is congested.
	for n in habit.size():
		var key:String=habit[(index+n)%habit.size()]
		var point:Vector3=VIEW[key][0]
		if Vector3(a.pos).distance_to(point)<2.0 or not spot_free(c,i,point):continue
		var dwell:=5.0+float((i+index)%4)
		if c.social_route(i,point,"lookaround",dwell,true):
			a.social_next=TAG_VISIT+key
			a.life.last_kind="lookaround"
			return true
	return false

static func hearer_near(c,i:int)->bool:
	var a:Dictionary=c.agents[i]
	for human in c.human_points.values():
		if Vector3(human).distance_to(a.pos)<4.0 and c.clear_view(a.pos,human):return true
	for j in c.agents.size():
		if j==i:continue
		var b:Dictionary=c.agents[j]
		if not bool(b.away) and Vector3(b.pos).distance_to(a.pos)<3.15 and c.clear_view(a.pos,b.pos):return true
	return false

static func arrived(c,i:int)->void:
	var a:Dictionary=c.agents[i]
	var key:=tag(a,TAG_VISIT)
	if key.is_empty():
		# The return path is the ordinary stroll; it needs no further action.
		if not tag(a,TAG_BACK).is_empty():clear(a)
		return
	if a.social_kind!="lookaround" or Vector3(a.pos).distance_to(VIEW[key][0])>.15:
		clear(a)
		return
	# No narrated transaction. Only an outgoing resident or the caretaker
	# addresses somebody actually within earshot (never during another line).
	if (Life.temperament(c.profiles[i])==1 or i==27) and float(a.speech_left)<=0. and hearer_near(c,i):
		c.say(i,str(VIEW[key][2]),3.4)

static func observe(c,i:int,dt:float)->bool:
	var a:Dictionary=c.agents[i]
	var key:=tag(a,TAG_VISIT)
	if key.is_empty():return false
	if str(a.social_kind)!="lookaround" or Vector3(a.pos).distance_to(VIEW[key][0])>.40:
		clear(a);return false
	c.face_point(a,VIEW[key][1],dt)
	var finished:=float(a.social_time)>=float(a.social_duration)
	var gives_way:=false
	# A visitor makes room for a person approaching the same display. Check at
	# most twice a second; when the escape is blocked nobody is pushed aside.
	if not finished and floori(float(a.social_time)*2.)>floori((float(a.social_time)-dt)*2.):
		for human in c.human_points.values():
			if Vector3(human).distance_to(a.pos)<1.02:
				gives_way=true
				break
	if not finished and not gives_way:return false
	# Rejoin the resident's own route instead of picking another shop or
	# snapping home. The usual pedestrian solver owns every single step.
	for alternate in [false,true]:
		var home_point:Vector3=c.local_point(i,alternate)
		if Vector3(a.pos).distance_to(home_point)<.65:continue
		if c.social_route(i,home_point,"stroll",1.3,true):
			a.social_next=TAG_BACK+key
			if gives_way and float(a.speech_left)<=0. and Life.temperament(c.profiles[i])==1:
				c.say(i,"Проходи, я уже посмотрел.",2.2)
			return true
	if finished:clear(a)
	return false
