extends RefCounted
const Fighter=preload("res://combat_fighter.gd")
const Life=preload("res://npc_life.gd")
const COUNT=30
const BASE_ELO=1000

static func elo(p: Dictionary) -> int:
	var value: Variant=p.get("arena_elo",BASE_ELO)
	if not (value is int or value is float) or not is_finite(float(value)):
		return BASE_ELO
	return clampi(int(value),100,3000)

static func rated_result(roster: Array,ids: Array,winner: int) -> int:
	if ids.size()!=2 or ids[0]==ids[1] or winner not in ids:
		return 0
	var loser:=int(ids[1] if winner==int(ids[0]) else ids[0])
	if winner<0 or winner>=roster.size() or loser<0 or loser>=roster.size():
		return 0
	var a: Dictionary=roster[winner]
	var b: Dictionary=roster[loser]
	var ra:=elo(a)
	var rb:=elo(b)
	var expected:=1.0/(1.0+pow(10.0,float(rb-ra)/400.0))
	var delta:=mini(roundi(32.0*(1.0-expected)),mini(3000-ra,rb-100))
	a.arena_elo=ra+delta
	b.arena_elo=rb-delta
	a.arena_ranked_wins=mini(100000,int(a.get("arena_ranked_wins",0))+1)
	b.arena_ranked_losses=mini(100000,int(b.get("arena_ranked_losses",0))+1)
	return delta

static func skills(raw: Variant) -> Array:
	var result: Array=[0.0,0.0,0.0]
	if raw is Array:
		for i in range(mini(3,raw.size())):
			if (raw[i] is int or raw[i] is float) and is_finite(float(raw[i])):
				result[i]=clampf(float(raw[i]),0.0,100.0)
	return result

static func merged(p: Dictionary,personal: Array=[]) -> Array:
	var result:=skills(p.get("arena_skill",[]))
	var own:=skills(personal)
	for i in range(3):
		result[i]=maxf(float(result[i]),float(own[i]))
	return result

static func relation(p: Dictionary,other: int) -> Dictionary:
	if not p.get("arena_relations") is Dictionary:
		p.arena_relations={}
	var key:=str(other)
	if not p.arena_relations.get(key) is Dictionary:
		p.arena_relations[key]={"wins":0,"losses":0,"draws":0,"respect":0.0,"rivalry":0.0}
	return p.arena_relations[key]

static func remember_result(roster: Array,ids: Array,fighters: Array,winner: int) -> void:
	if ids.size()!=2 or fighters.size()!=2 or ids[0]==ids[1] or winner not in ids:
		return
	for side in range(2):
		var id:=int(ids[side])
		var other:=int(ids[1-side])
		if id<0 or id>=roster.size() or other<0 or other>=roster.size():
			continue
		var p: Dictionary=roster[id]
		var f: Fighter=fighters[side]
		var rel:=relation(p,other)
		var key: String="wins" if winner==id else "losses"
		rel[key]=mini(100000,int(rel.get(key,0))+1)
		rel.respect=minf(100.0,float(rel.get("respect",0.0))+2.0)
		rel.rivalry=minf(100.0,float(rel.get("rivalry",0.0))+4.0)
		if not p.get("neighbors") is Dictionary:
			p.neighbors={}
		Life.remember(p,other)
		var fatigue: Array=f.workout_fatigue()
		for k in range(6):
			p.fatigue[k]=clampf(float(p.fatigue[k])+float(fatigue[k]),0.0,100.0)
		p.power_fatigue=clampf(float(p.get("power_fatigue",0.0))+float(fatigue[6]),0.0,100.0)
		var current:=skills(p.get("arena_skill",[]))
		var gains: Array=[minf(4.0,float(f.clean_hits)*0.45),minf(4.0,float(f.blocks)*0.55),minf(3.0,f.energy_spent*0.018)*minf(1.0,float(f.clean_hits+f.blocks)/8.0)]
		for k in range(3):
			current[k]=minf(100.0,float(current[k])+float(gains[k])*(1.0-0.75*float(current[k])/100.0))
		p.arena_skill=current

static func remember_dispute(roster: Array,ids: Array,reason: int,escalated: bool) -> void:
	if ids.size()!=2 or ids[0]==ids[1]:
		return
	for side in range(2):
		var id:=int(ids[side])
		var other:=int(ids[1-side])
		if id<0 or id>=roster.size() or other<0 or other>=roster.size():
			continue
		var p: Dictionary=roster[id]
		var rel:=relation(p,other)
		rel.arguments=mini(100000,int(rel.get("arguments",0))+1)
		rel.last_dispute=clampi(reason,0,4)
		rel.grudge=clampf(float(rel.get("grudge",0.0))+(12.0 if escalated else -3.0),0.0,100.0)
		if escalated:
			rel.rivalry=minf(100.0,float(rel.get("rivalry",0.0))+5.0)
		if not p.get("neighbors") is Dictionary:
			p.neighbors={}
		Life.remember(p,other)

static func preference(p: Dictionary,other: Dictionary,j: int) -> float:
	var rel: Dictionary=p.get("arena_relations",{}).get(str(j),{})
	var score:=float(Life.familiar(p,j))*0.3+float(rel.get("respect",0.0))*0.12
	if str(p.get("faction",""))!="" and p.get("faction")==other.get("faction",""):
		score+=8.0
	if Life.home(p)==Life.home(other):
		score+=2.0
	return score-float(rel.get("grudge",0.0))*0.14

static func rematch_weight(p: Dictionary,j: int) -> float:
	var rel: Dictionary=p.get("arena_relations",{}).get(str(j),{})
	return minf(6.0,float(rel.get("rivalry",0.0))*0.06)+minf(2.0,float(Life.familiar(p,j))*0.10)+minf(4.0,float(rel.get("grudge",0.0))*0.04)
