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
		var faction := str(row[1]) if i in range(16,22) else ""
		var outfit := [i%4, floori(float(i)/2.0)%4, floori(float(i)/3.0)%4, floori(float(i)/5.0)%4]
		if faction=="Запад":
			outfit=[3,2,i%2,0]
		elif faction=="Восток":
			outfit=[2,1,i%2,0]
		var style := 2 if i<3 else (3 if i==3 or i==4 else (4 if i<9 or i in range(16,22) else 0))
		var p := {"id":"district_%02d"%i,"name":str(row[0]),"style":style,"role":str(row[1]),"home":str(row[2]),"personality":str(row[3]),"reputation":int(row[4]),"strength":strength,"endurance":endurance,"growth":growth,"fatigue":Train.zero_six(),"recent":Train.zero_six(),"grip":78.0+bonus,"grip_endurance":32.0+bonus*0.7,"grip_fatigue":0.0,"power":32.0+bonus*0.8,"hair":i%10,"outfit":outfit,"faction":faction,"training":0.0,"cursor":0,"sets":0,"records":{}}
		Train.migrate(p)
		result.append(p)
	return result

static func home(i: int, alternate: bool = false) -> Vector3:
	var p: Vector2 = ROSTER[i-5][7 if alternate else 6]
	return Vector3(p.x,0,p.y)
