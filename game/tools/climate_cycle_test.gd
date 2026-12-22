extends SceneTree
const Climate=preload("res://weather/climate.gd")
const Yard=preload("res://yard.gd")
const Audio=preload("res://yard_audio.gd")
const Net=preload("res://online_client.gd")
const Roof=preload("res://weather/resident_response.gd")
const District=preload("res://district_map.gd")
var checks:=0
var failures:=0
func check(ok:bool,message:String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(message)
func _initialize() -> void: call_deferred("run")
func run() -> void:
	for choice in range(8):
		var small:=Climate.new()
		var bulk:=Climate.new()
		small.choose(choice,.17,0)
		bulk.choose(choice,.17,0)
		for _s in 1479: small.advance(1.)
		bulk.advance(1479.)
		check(absf(small.wetness-bulk.wetness)<.000001 and small.mode==bulk.mode,"same water/phase at different tick rates: "+str(choice))
		check(absf(bulk.wind_vector().length()-1.0)<.0001 and bulk.wind_strength()>0 and bulk.wind_strength()<=1,"unit wind input")
	var legacy:=Climate.new()
	legacy.choose(6,.77,61.)
	check(not legacy.restore({"selection":7,"wetness":"bad","age":0}) and legacy.mode==6 and legacy.wetness==.77,"malformed career weather leaves current preference intact")
	check(legacy.restore({"selection":7.,"wetness":.45,"age":220}) and legacy.mode==1 and legacy.wetness==.45,"career data restores in-progress rain")
	var y:=Yard.new()
	root.add_child(y)
	var w:=y.weather
	w.set_time_mode(4)
	w.set_weather(1)
	w.advance_time(32.)
	var rain:=w.climate.wetness
	check(absf(rain-(1.-exp(-1.0)))<.00001 and w.hour==23.,"rain accumulates even in frozen-time mode")
	check(absf(float(w.surfaces[1].get_shader_parameter("wetness"))-rain)<.0041,"actual court receives water")
	y._process(0.)
	var outdoor_metal:=false
	var covered_metal:=false
	for material:ShaderMaterial in y.metal_materials.values():
		var protected:bool=bool(material.get_shader_parameter("under_roof"))
		covered_metal=covered_metal or protected
		outdoor_metal=outdoor_metal or not protected
		check(absf(float(material.get_shader_parameter("wetness"))-rain)<.0041,"shared water reaches roof-aware PBR metal")
	check(covered_metal and outdoor_metal,"indoor/outdoor apparatus use separate roof flag")
	for material:ShaderMaterial in y.park.scenery_materials:
		check(absf(float(material.get_shader_parameter("wetness"))-rain)<.0041,"shared water reaches actual scenery/glass")
	w.follow(Vector3(0,0,-12))
	check(not w.rain.visible,"roof suppresses drops")
	w.follow(Vector3(0,0,9))
	check(w.rain.visible and not w.snow.visible,"only active precipitation returns outdoors")
	w.set_weather(6)
	check(w.climate.wetness==rain and not w.rain.emitting,"wind ends rain without clearing water")
	w.advance_time(20.)
	check(w.climate.wetness>0.3 and w.climate.wetness<rain,"pavement dries after rain")
	var sound:=Audio.new()
	root.add_child(sound)
	sound.set_environment(1.,6,Vector3.ZERO,"workout",w.climate.wetness,w.wind_strength())
	sound._process(3.)
	check(sound.footstep_kind("concrete")=="step_wet" and sound.footstep_kind("concrete",true)=="step_concrete" and sound.rain_bed.volume_db< -60.,"residual wet steps without phantom rain indoors or outdoors")
	sound.set_environment(1.,1,Vector3.ZERO,"workout",.8)
	sound._process(3.)
	var open_db:=sound.rain_bed.volume_db
	sound.set_environment(1.,1,Vector3(0,0,-12),"gym",.8)
	sound._process(3.)
	check(sound.rain_bed.volume_db<open_db-8.,"roof attenuates rain bed")
	w.set_time_mode(2)
	w.set_weather(3)
	var scattered:=float(w.sky_material.get_shader_parameter("cloud_cover"))
	w.set_weather(4)
	check(float(w.sky_material.get_shader_parameter("cloud_cover"))>scattered and not w.snow.emitting,"overcast distinct from scattered/snow")
	var dense:=w.environment.fog_density
	w.set_weather(5)
	check(w.environment.fog_density>dense,"mist reduces distance visibility without precipitation")
	w.set_weather(7)
	w.advance_time(232.)
	check(w.mode==1 and w.rain.emitting and w.climate.selection==7,"automatic cycle enters real rain")
	var file:="user://climate_test_%d.cfg"%OS.get_process_id()
	w.save_preferences(true,file)
	var before:=w.climate.wetness
	w.set_weather(0)
	w.advance_time(606.)
	w.load_preferences(file)
	check(w.mode==1 and w.climate.selection==7 and absf(w.climate.wetness-before)<.00001,"reloading local preferences restores auto front and water")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	var net:=Net.new()
	net.apply_weather_state({"mode":7,"revision":3,"time_mode":4,"hour":23,"sample":81.,"wetness":.2,"climate_age":200.},1.)
	check(net.weather_mode==7 and net.weather_climate_age==201 and net.weather_wetness>.2,"wire snapshot extrapolates rain through transit")
	net.apply_weather_state({"mode":7,"revision":3,"time_mode":4,"hour":23,"sample":80.,"wetness":0.,"climate_age":0.})
	net.apply_weather_state({"mode":6,"revision":4,"time_mode":4,"hour":23,"sample":82.,"wetness":1.5,"climate_age":0.})
	check(net.weather_mode==7 and net.weather_climate_age==201,"invalid or stale water snapshots cannot rewind synchronized front")
	for id in 30:
		var pos:=Vector3(-25 if id%2==0 else 25,0,22)
		var dest:Variant=Roof.shelter_point(pos,id,1,1)
		check((dest==null)==(posmod(id+1,3)==0) and (dest==null or District.sheltered_at(dest)),"rain sends a staggered subset to public shelter")
		check(Roof.shelter_point(pos,id,1,0)==null and Roof.shelter_point(Vector3(0,0,-12),id,1,1)==null,"no shelter trips on clear days or from under a roof")
	net.free()
	sound.free()
	y.free()
	print("CLIMATE CYCLE %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)
