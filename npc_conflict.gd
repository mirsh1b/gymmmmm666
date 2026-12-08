extends RefCounted
const Life=preload("res://npc_life.gd")
const District=preload("res://district_map.gd")
const Relations=preload("res://arena_relationships.gd")
const CAUSES=["Толкнулись","Очередь к снаряду","Неудачная шутка","Старый спор","Спор группировок"]
const OPENERS=["Ты чего толкаешься?","Эй, я следующий на снаряд!","Повтори свою шутку ещё раз.","Опять начинаешь? Прошлый раз не забыл.","Что ты тут командуешь?"]
const REPLIES=["Сам смотри, куда идёшь!","Я тоже жду, не командуй.","Да пошутил я, чего завёлся?","И ты мне про прошлый раз?","Это общий район, не твой."]
static func temper(p: Dictionary) -> float:
	var name:=str(p.get("personality",""))
	if name in ["Нервный","Напористый","Самоуверенный","Суровый","Упрямый"]:
		return 0.80
	if name in ["Осторожный","Спокойный","Хладнокровный","Дружелюбный","Сдержанный","Справедливый"]:
		return 0.12
	return [0.20,0.32,0.60,0.24][Life.temperament(p)]

static func opposed(a: Dictionary,b: Dictionary) -> bool:
	var faction:=str(a.get("faction",""))
	var other:=str(b.get("faction",""))
	return faction!="" and other!="" and faction!=other

static func cause(a: Dictionary,b: Dictionary,pa: Dictionary,pb: Dictionary,j: int) -> int:
	if opposed(pa,pb):
		return 4
	var rel: Dictionary=pa.get("arena_relations",{}).get(str(j),{})
	if float(rel.get("grudge",0.0))>=15.0 or float(rel.get("rivalry",0.0))>=16.0:
		return 3
	if str(a.phase)=="social_walk" or str(b.phase)=="social_walk":
		return 0
	if Life.training_zone(District.zone_at(a.pos)) and Life.training_zone(District.zone_at(b.pos)):
		return 1
	return 2

static func chance(pa: Dictionary,pb: Dictionary,i: int,j: int,reason: int) -> float:
	var ra: Dictionary=pa.get("arena_relations",{}).get(str(j),{})
	var rb: Dictionary=pb.get("arena_relations",{}).get(str(i),{})
	var anger:=maxf(float(ra.get("grudge",0.0)),float(rb.get("grudge",0.0)))/100.0
	var familiar:=minf(float(Life.familiar(pa,j)+Life.familiar(pb,i))*0.008,0.18)
	var fatigue:=maxf(Life.fatigue(pa),Life.fatigue(pb))
	var value:=0.035+0.38*temper(pa)+0.23*temper(pb)+0.30*anger-familiar
	if reason==4:
		value+=0.12
	elif reason==3:
		value+=0.07
	if fatigue>35.0:
		value-=0.16
	if str(pa.get("role","")).begins_with("Тренер") or str(pb.get("role","")).begins_with("Тренер") or str(pa.get("role",""))=="Судья" or str(pb.get("role",""))=="Судья":
		value*=0.12
	return clampf(value,0.02,0.72)

static func available(crowd,i: int) -> bool:
	if i<0 or i>=crowd.agents.size():
		return false
	var a: Dictionary=crowd.agents[i]
	if crowd.talk_busy(i) or bool(a.away) or int(a.station)>=0 or bool(a.get("challenge",false)) or bool(a.get("arena_fighting",false)) or int(a.get("arena_ring",-1))>=0 or float(a.get("conflict_cooldown",0.0))>0.0 or float(a.get("arena_cooldown",0.0))>0.0:
		return false
	if str(a.social_kind) in ["sit","invite","arena_prepare","argument","chat_wait","watch","arena_watch"]:
		return false
	if crowd.world_duel_active() and int(crowd.world_duel.id)==i:
		return false
	return str(a.phase) in ["rest","social","social_walk"] and Life.fatigue(crowd.profiles[i])<60.0

static func pick(crowd,rng: RandomNumberGenerator) -> Array:
	var pool: Array=[]
	for i in range(crowd.agents.size()):
		if not available(crowd,i):
			continue
		for j in range(i+1,crowd.agents.size()):
			if not available(crowd,j):
				continue
			var a: Dictionary=crowd.agents[i]
			var b: Dictionary=crowd.agents[j]
			var gap: float=Vector3(a.pos).distance_to(Vector3(b.pos))
			if gap<0.6 or gap>2.6 or not crowd.clear_view(a.pos,b.pos):
				continue
			var pa: Dictionary=crowd.profiles[i]
			var pb: Dictionary=crowd.profiles[j]
			var reason:=cause(a,b,pa,pb,j)
			var score:=chance(pa,pb,i,j,reason)*2.0+rng.randf()*0.8
			pool.append([i,j,reason,score])
	if pool.is_empty():
		return []
	pool.sort_custom(func(a,b): return float(a[3])>float(b[3]))
	return pool[0].slice(0,3)
