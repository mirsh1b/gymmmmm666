extends RefCounted
const Train = preload("res://npc_training.gd")
const Balance = preload("res://training_balance.gd")
const COUNT = 30
const ROSTER = [
	["Глеб","Атлет","gym","Упорный",30,18,Vector2(-3,-11),Vector2(-2,-14)],
	["Стас","Атлет","gym","Спокойный",23,12,Vector2(0,-11),Vector2(0,-14)],
	["Марат","Атлет","gym","Амбициозный",38,24,Vector2(3,-11),Vector2(2,-14)],
	["Руслан","Атлет","gym","Общительный",19,8,Vector2(-2,-13),Vector2(-3,-10)],
	["Борис","Тренер","gym","Требовательный",65,32,Vector2(2,-13),Vector2(3,-10)],
	["Виктор","Атлет","mobility_walk","Сдержанный",40,19,Vector2(21.5,18.6),Vector2(20,23.8)],
	["Арсен","Атлет","mobility_walk","Напористый",35,22,Vector2(24.5,20.9),Vector2(26,23.8)],
	["Тихон","Атлет","mobility_walk","Упрямый",26,12,Vector2(16.5,17.2),Vector2(17,24.6)],
	["Семён","Тренер","mobility_walk","Внимательный",71,28,Vector2(29.5,18.2),Vector2(29,24.6)],
	["Алексей","Житель","peace_park","Дружелюбный",12,0,Vector2(-22,15.5),Vector2(-22,24)],
	["Фёдор","Житель","peace_park","Молчаливый",8,2,Vector2(-29,20.9),Vector2(-24,25)],
	["Валерий","Житель","peace_park","Разговорчивый",15,3,Vector2(-19.4,20.9),Vector2(-20,25)],
	["Гриша","Житель","north_square","Любопытный",10,0,Vector2(-4,-23),Vector2(-10,-21)],
	["Леонид","Житель","north_square","Спокойный",14,4,Vector2(4,-23),Vector2(10,-21)],
	["Виталий","Житель","central_square","Весёлый",11,2,Vector2(-3,18.6),Vector2(-2,25)],
	["Ярослав","Житель","central_square","Серьёзный",17,5,Vector2(3,23.8),Vector2(2,16.5)],
	["Костя","Житель","west_walk","Суровый",54,22,Vector2(-22,31),Vector2(-27,30)],
	["Сергей","Житель","west_walk","Лояльный",34,14,Vector2(-30,31),Vector2(-30,28.2)],
	["Андрей","Житель","west_walk","Нервный",22,7,Vector2(-14,31),Vector2(-15,28.2)],
	["Назар","Житель","east_walk","Хладнокровный",55,23,Vector2(22,31),Vector2(27,30)],
	["Тарас","Житель","east_walk","Самоуверенный",32,13,Vector2(30,31),Vector2(30,28.2)],
	["Вова","Житель","east_walk","Осторожный",20,6,Vector2(14,31),Vector2(15,28.2)],
	["Юрий","Смотритель","gate_lawn","Справедливый",60,10,Vector2(0,28.2),Vector2(0,33)],
	["Василий","Прохожий","street","Наблюдательный",9,1,Vector2(-7.5,14.4),Vector2(-9,26.3)],
	["Пётр","Прохожий","street","Общительный",10,2,Vector2(9,26.3),Vector2(7.5,14.4)]
]
# Keep already earned stats, cosmetics and the original district/identity.
# Archive old metadata rather than deleting the player's historical record.
static func civilian_profile(p: Dictionary) -> void:
	if not str(p.get("faction","")).is_empty() and not p.has("retired_affiliation"):
		p.retired_affiliation=p.faction
	if p.has("faction"): p.faction=""
	# Normalize an incoming profile, never expose the former districts in new rosters.
	const FORMER_HOMES={"boxing":"mobility_walk","arena":"gate_lawn","west_gang":"west_walk","east_gang":"east_walk"}
	if FORMER_HOMES.has(p.get("home","")): p.home=FORMER_HOMES[p.home]
	match str(p.get("role","")):
		"Запад","Восток": p.role="Житель"
		"Боксёр": p.role="Атлет"
		"Тренер по боксу": p.role="Тренер"

static func make_profiles() -> Array:
	var result: Array = []
	for i in range(ROSTER.size()):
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
		var faction := ""
		var outfit := [i%4, floori(float(i)/2.0)%4, floori(float(i)/3.0)%4, floori(float(i)/5.0)%4]
		var style := 2 if i<3 else (3 if i==3 or i==4 else (4 if i<9 or i in range(16,22) else 0))
		var p := {"id":"district_%02d"%i,"name":str(row[0]),"style":style,"role":str(row[1]),"home":str(row[2]),"personality":str(row[3]),"reputation":int(row[4]),"strength":strength,"endurance":endurance,"growth":growth,"fatigue":Train.zero_six(),"recent":Train.zero_six(),"grip":78.0+bonus,"grip_endurance":32.0+bonus*0.7,"grip_fatigue":0.0,"power":32.0+bonus*0.8,"hair":i%10,"outfit":outfit,"faction":faction,"training":0.0,"cursor":0,"sets":0,"records":{}}
		civilian_profile(p)
		Train.migrate(p)
		result.append(p)
	return result

static func home(i: int, alternate: bool = false) -> Vector3:
	var p: Vector2 = ROSTER[i-5][7 if alternate else 6]
	return Vector3(p.x,0,p.y)
