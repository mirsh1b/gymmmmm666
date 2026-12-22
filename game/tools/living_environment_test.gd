extends SceneTree
# Numerical/native resource tests. Do not equate headless with GPU/FPS review.
const Yard=preload("res://yard.gd")
const Flock=preload("res://environment/courtyard_wildlife.gd")
const Foley=preload("res://environment/district_foley.gd")
const District=preload("res://district_map.gd")
class SoundProbe extends "res://yard_audio.gd":
	var latest:Dictionary={}
	func _ready()->void:set_process(false)
	func play_at(kind:String,point:Vector3,volume:float=-12.0,pitch:float=1.0,resident:bool=false)->void:
		latest={"kind":kind,"point":point}
class ContactFixture extends Node3D:
	var contact_points:Array=[Vector3(-0.2,2,0),Vector3(0.2,2,0)]
class ActorFixture extends Node3D:
	var bar:=Node3D.new()
	var hand_equipment:=ContactFixture.new()
	func _ready()->void:
		add_child(bar);add_child(hand_equipment)

var failures:=0
func ck(value:bool,label:String)->void:
	if not value:
		failures+=1
		if failures<=15:push_error(label)

func _initialize()->void:
	call_deferred("_run")

func chevrons(hz:int)->int:
	var load:=Foley.new()
	var events:=0
	for i in 8*hz:
		var t:=float(i)/float(hz)
		if load.loaded(1.0/hz,0.33+0.38*(1-cos(t*PI/2))*0.5,true):events+=1
	return events

func _run()->void:
	var yard:=Yard.new();root.add_child(yard);yard.set_process(false)
	var wildlife:=yard.wildlife
	ck(wildlife!=null and wildlife.batches.size()==3,"Three independent cullable flocks in actual courtyard")
	ck(wildlife.near_wind_materials.size()>0,"Foliage uses shared wind in the live park")
	var resources=yard.park.resource_pool
	ck(resources.mesh_for("leaf",0)==resources.mesh_for("leaf",1),"Identical crown LOD stays shared within this park")
	ck(resources.mesh_for("leaf",0)!=resources.mesh_for("leaf",2) and resources.mesh_for("leaf",0).material==resources.mesh_for("leaf",2).material,"Far crown retains simple geometry without a duplicate shader")
	ck(resources.mesh_for("campus_glass",0).material!=resources.mesh_for("glass",0).material,"Special glazing never merges with generic glass")
	var old_batches:Dictionary={}
	for batch in yard.park.render_batches:
		var pieces:=str(batch.name).trim_prefix("Park_").split("_")
		if pieces.size()>1:old_batches[pieces[0]+":"+pieces[1]]=true
	var proxy_root:=Node3D.new()
	root.add_child(proxy_root)
	var panel:=Transform3D(Basis.from_scale(Vector3(0.3,5.4,15)),Vector3(-9,2.7,-12.5))
	var sill:=Transform3D(Basis.from_scale(Vector3(7,0.7,0.24)),Vector3(-5.3,0.35,-5))
	var pane:=Transform3D(Basis.from_scale(Vector3(7,4.0,0.03)),Vector3(-5.3,2.5,-5))
	var opaque:Dictionary={"brick:0":[[panel,Color.WHITE],[sill,Color.WHITE]],"campus_glass:0":[[pane,Color.WHITE]]}
	var count:=yard.park.SolidOccluders.install(proxy_root,opaque)
	ck(count==1,"Indoor occlusion excludes glass, low sills, and open doors")
	var occluder=proxy_root.get_child(0)
	ck(occluder.occluder is BoxOccluder3D and occluder.transform.basis.get_scale().x<0.30 and occluder.position==panel.origin,"Conservative masonry proxy is inside source bounds")
	proxy_root.queue_free()
	var home:Vector3=Flock.GROVES[0]
	wildlife.advance(0.5,home,3,1.0,0,yard.weather)
	ck(wildlife.live_count<=12 and wildlife.live_count>0,"Bounded citywide flock budget")
	var first=wildlife.batches[0].multimesh.mesh
	for batch in wildlife.batches:
		ck(batch.multimesh.mesh==first and batch.multimesh.mesh.surface_get_material(0)==first.surface_get_material(0),"One shared bird mesh/material")
		ck(batch.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"No tiny distant dynamic shadow casters")
	var previous:=wildlife.flight_transform(0,0).origin
	var max_speed:=0.0
	for tick in 240:
		wildlife.advance(1.0/60.0,home,3,1.0,0,yard.weather)
		var next:=wildlife.flight_transform(0,0)
		ck(next.origin.is_finite() and next.basis.is_conformal(),"Finite, rigid flight frame")
		max_speed=maxf(max_speed,previous.distance_to(next.origin)*60)
		previous=next.origin
		var point:=wildlife.call_origin(home,tick)
		ck(point.is_finite() and not District.sheltered_at(point) and point.y>4.5,"Bird calls originate at outdoor flying birds")
	ck(max_speed>1.0 and max_speed<6.0,"Continuous flight, no teleport")
	wildlife.advance(0.1,Vector3(300,0,300),3,1.0,0,yard.weather)
	ck(wildlife.live_count==0 and not wildlife.call_origin(Vector3(300,0,300),3).is_finite(),"Offscreen-distance updates culled; no phantom calls")
	wildlife.advance(12.0,home,3,0.0,1,yard.weather)
	ck(wildlife.roost>=0.997 and wildlife.live_count==0,"Birds roost at night/in poor conditions")
	wildlife.advance(12.0,home,3,1.0,2,yard.weather)
	ck(wildlife.live_count==0,"Snow daylight is not fair bird weather")
	wildlife.advance(12.0,home,0,1.0,0,yard.weather)
	ck(wildlife.live_count>0 and wildlife.live_count<=6,"Decorative LOD preserves nature even on low")
	ck(Foley.shelter_db(Vector3(4,1,-12))>Foley.shelter_db(Vector3(0,1,6)),"Real hall shell attenuates outdoor events")
	var city:=Foley.city_origin(Vector3(0,0,0),2)
	ck(city==Foley.city_origin(Vector3(0.5,0,0),2) and (city.x>District.MAX_X or city.z<District.MIN_Z),"City source stays on perimeter, never follows the listener")
	ck(Foley.step_mix("step_grass",1.4,false,0).x<Foley.step_mix("step_concrete",1.4,false,0).x,"Soft grass attenuates a real contact")
	ck(Foley.step_mix("step_rubber",3.5,false,0).y>Foley.step_mix("step_rubber",0.5,false,0).y,"Running and strolling do not have identical shoe colour")
	ck(Foley.equipment_kind(5,false,0.0)=="bar_creak" and Foley.equipment_kind(22,false,80.0)=="bar_creak","Dip frame and loaded squat no longer depend on grip-stat eligibility")
	ck(Foley.equipment_kind(28,true,15.0)=="cloth" and Foley.equipment_kind(23,true,20.0)=="" and Foley.equipment_kind(7,false,0.0)=="","Ring straps, loose dumbbells and airborne release are not a steel creak")
	var audio:=SoundProbe.new();root.add_child(audio)
	var actor:=ActorFixture.new();root.add_child(actor)
	actor.position=Vector3(-4,0,9);actor.bar.position=Vector3(0,0.87,0.07)
	audio.exercise_equipment(0.1,actor,6,75.0,0.7,true,false)
	ck(audio.latest.get("kind")=="bar_creak" and Vector3(audio.latest.point).is_equal_approx(actor.bar.global_position),"Loaded bench speaks from its moving world-space bar")
	audio.loaded_bar(3.0,Vector3.ZERO,0,false);audio.latest.clear()
	audio.exercise_equipment(0.1,actor,28,12.0,0.9,true,true)
	ck(audio.latest.get("kind")=="cloth" and Vector3(audio.latest.point).is_equal_approx(actor.to_global(Vector3(0,2,0))),"Ring foley uses the actual suspended hand-contact midpoint")
	audio.queue_free();actor.queue_free()
	var load:=Foley.new();var repeats:=0
	for i in 1200:
		if load.loaded(1.0/60,0.83,true):repeats+=1
	ck(repeats==1,"Constantly held equipment settles once, not every second")
	var taps:=chevrons(30)
	ck(taps>=4 and absi(chevrons(144)-taps)<=1,"Slow loading creaks across frame rates")
	ck(not load.loaded(0.1,0.0,false),"Release is silent and re-arms equipment")
	print("Living courtyard: draw groups=",wildlife.batches.size()," tiny mesh surfaces=",first.get_surface_count()," peak bird m/s=",max_speed," old shape/layer material slots=",old_batches.size()," actual shared park materials=",yard.park.scenery_materials.size()," primitive+material meshes=",resources.meshes.size()," slow-load events=",taps," errors=",failures)
	yard.queue_free()
	quit(0 if failures==0 else 1)
