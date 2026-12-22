extends RefCounted
## Stable bus names for saved gains. Master remains the user's global level.
const BUSES={"mix_world":"World","mix_foley":"Equipment","mix_athlete":"Athlete","mix_crowd":"Crowd","mix_ui":"Interface"}
const LABELS={"mix_world":"Двор и погода","mix_foley":"Шаги и снаряды","mix_athlete":"Дыхание и усилие","mix_crowd":"Зрители","mix_ui":"Интерфейс и результаты"}

static func ensure()->void:
	for bus:String in BUSES.values():
		if AudioServer.get_bus_index(bus)>=0:continue
		AudioServer.add_bus()
		var i:=AudioServer.bus_count-1
		AudioServer.set_bus_name(i,bus);AudioServer.set_bus_send(i,&"Master")

static func set_mix(values:Dictionary)->void:
	ensure()
	for key in BUSES:
		var i:=AudioServer.get_bus_index(BUSES[key])
		var pct:=clampf(float(values.get(key,100)),0,100)
		AudioServer.set_bus_volume_db(i,linear_to_db(maxf(0.0001,pct/100.0)))
		AudioServer.set_bus_mute(i,pct==0)
	var master:=clampf(float(values.get("volume",100)),0,100)
	AudioServer.set_bus_volume_db(0,linear_to_db(maxf(0.0001,master/100.0)))
	AudioServer.set_bus_mute(0,master==0)

static func route(kind:String)->StringName:
	if kind in ["wind","rain_bed","city_bed","traffic","night_insects","bird"]:return &"World"
	if kind in ["breath","effort"]:return &"Athlete"
	if kind.begins_with("crowd_"):return &"Crowd"
	if kind in ["ui_tap","victory","record"]:return &"Interface"
	return &"Equipment"
