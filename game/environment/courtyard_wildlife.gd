extends Node3D
## Deterministic outdoor bird routes, one opaque instanced draw per cullable
## grove. No AI, per-bird nodes, collisions, lights, shadows, or save fields.
const Swallow = preload("res://environment/swallow_mesh.gd")
# Actual published tree rows; flock and call positions stay outside buildings.
const GROVES := [Vector3(-20.8,6.65,16.0), Vector3(20.8,6.85,6.5), Vector3(-30.6,6.95,-18.0)]
const PER_GROVE := 4
var batches:Array[MultiMeshInstance3D]=[]
var feather:ShaderMaterial
var feather_gain:=-1.0
var elapsed:=0.0
var wind:=Vector2(0.22,0.14)
var roost:=0.0
var initialized:=false
var live_count:=0
var last_weather_update:=-10.0
var near_wind_materials:Array[ShaderMaterial]=[]

func _ready()->void:
	var mesh:=Swallow.build()
	feather=mesh.surface_get_material(0)
	for g in GROVES.size():
		var mm:=MultiMesh.new()
		mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_custom_data=true
		mm.mesh=mesh;mm.instance_count=PER_GROVE
		for i in PER_GROVE:
			mm.set_instance_custom_data(i,Color(fposmod(0.26*i+0.39*g,1.0),fposmod(0.47*i+0.13*g,1.0),0,1))
		mm.custom_aabb=AABB(Vector3(-7.3,-3.1,-5.7),Vector3(14.6,5.2,11.4))
		var group:=MultiMeshInstance3D.new();group.name="GroveFlock%d"%g
		group.multimesh=mm;group.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		group.visibility_range_end=65.0;group.visibility_range_end_margin=3.0
		add_child(group);group.position=GROVES[g]
		batches.append(group)
		group.hide()
		mm.visible_instance_count=0

func register_wind(material:ShaderMaterial)->void:
	if material!=null and not near_wind_materials.has(material):near_wind_materials.append(material)

func climate_wind(weather:Object)->Vector2:
	if weather.has_method("wind_vector") and weather.has_method("wind_strength"):
		var heading:Vector2=weather.call("wind_vector")
		var energy:float=weather.call("wind_strength")
		if heading.is_finite() and is_finite(energy):
			return heading.normalized()*clampf(energy,0,1)
	return Vector2(0.82,0.57).normalized()*(0.68 if int(weather.get("mode"))==1 else 0.26)

func advance(dt:float,focus:Vector3,quality:int,light:float,mode:int,weather:Object)->void:
	elapsed+=maxf(0.0,dt)
	# Foliage and grass share just their materials, not a per-instance update.
	# Phase follows GPU TIME continuously; climate uniforms are slow controls.
	if elapsed-last_weather_update>=0.18:
		last_weather_update=elapsed
		wind=climate_wind(weather)
		for mat in near_wind_materials:
			mat.set_shader_parameter("wind_heading",wind.normalized() if wind.length_squared()>0.00001 else Vector2.RIGHT)
			mat.set_shader_parameter("wind_energy",wind.length())
	var sheltered:=light<0.24 or mode in [1,2] or wind.length()>0.85
	var destination:=1.0 if sheltered else 0.0
	roost=move_toward(roost,destination,maxf(0.0,dt)*0.085) if initialized else destination
	initialized=true
	var gain:=1.0-roost*roost
	if absf(gain-feather_gain)>0.015 or (gain!=feather_gain and (gain==0.0 or gain==1.0)):
		feather_gain=gain
		feather.set_shader_parameter("flock_gain",gain)
	live_count=0
	for g in batches.size():
		var dist:=focus.distance_to(GROVES[g])
		var count:=count_for(quality,dist,roost)
		var group:=batches[g];var mm:=group.multimesh
		if group.visible!=(count>0):group.visible=count>0
		if mm.visible_instance_count!=count:mm.visible_instance_count=count
		live_count+=count
		for i in count:
			mm.set_instance_transform(i,flight_transform(g,i))

static func count_for(quality:int,distance:float,roost_level:float)->int:
	if distance>64.0 or roost_level>=0.997:return 0
	var count:=4 if quality>=2 else (3 if quality==1 else 2)
	if distance>40.0:count=mini(count,2)
	return count

func flight_transform(g:int,i:int)->Transform3D:
	# Two incommensurate passes keep small flocks together without identical
	# silhouettes. Wind offsets the loop; it cannot drift into the buildings.
	var pace:=0.51+0.012*i
	var t:=elapsed*pace+g*1.87+i*0.42
	var x:=4.0+0.30*i;var z:=2.8+0.19*i
	var fly:=Vector3(x*cos(t),sin(2.0*t+i*0.8)*0.46+0.20*i,z*sin(t))
	fly+=Vector3(wind.x,0,wind.y)*sin(t*0.72+g)*0.65
	var d:=Vector3(-x*sin(t),0.92*cos(2.0*t+i*0.8),z*cos(t))
	d+=Vector3(wind.x,0,wind.y)*cos(t*0.72+g)*0.468
	var bank:float=0.25+0.08*sin(t*1.4)
	var facing:=Basis.looking_at(d.normalized(),Vector3.UP).rotated(d.normalized(),bank)
	# In poor light or rough weather the flock withdraws into the wooded
	# edge before its draw is suspended; it does not vanish in mid-flight.
	var perch:=Vector3((i-1.5)*0.18,-2.62,0.3*sin(i*1.1))
	return Transform3D(facing,fly.lerp(perch,smoothstep(0.0,1.0,roost)))

func call_origin(listener:Vector3,seed_value:int)->Vector3:
	var choices:Array[Vector3]=[]
	for g in batches.size():
		var count:=batches[g].multimesh.visible_instance_count
		if count>0 and listener.distance_squared_to(GROVES[g])<55.0*55.0:
			choices.append(GROVES[g]+flight_transform(g,posmod(seed_value,count)).origin)
	if choices.is_empty():return Vector3.INF
	return choices[posmod(seed_value,choices.size())]
