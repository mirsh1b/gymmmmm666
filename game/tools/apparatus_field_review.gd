extends "res://tools/physique_field_review.gd"
# Isolated rendering of the production fixture builders, not stand-in scenery.
# Each exercise runs continuously on the same actor from entry to exit. Three
# rendered moments per exercise accompany the separate all-station L/R tests.
const Layout=preload("res://station_layout.gd")
const Records=preload("res://record_book.gd")
const PANEL:=Vector2i(624,468)

class FixtureYard extends "res://yard.gd":
	func _ready()->void:
		set_process(false);set_process_unhandled_input(false)
		box_at(Vector3(0,-.062,0),Vector3(45,.12,45),Color("#313b3d"))
	func isolate(id:int)->void:
		if id<0:return
		var place:Vector3=Stations.center(id);var number:int=Stations.number(id)
		match Stations.station_type(id):
			0:build_bar(place,number)
			5:build_dips(place,number)
			6:build_bench(place,number-1)
			22:build_squat_rack(place,number)
			23,24,28:
				specialty.build(self,id,place,Stations.station_type(id));specialty.occupancy([id],[5.0,2.5])
		for bar_node in rack_bars:bar_node.hide()
		for bar_node in squat_bars:bar_node.hide()
		for label in equipment_labels:label.hide()

class FloorSlice extends "res://workout_park.gd":
	func _ready()->void:
		build_floor_mats()
		flush_batches()

func _report_summary()->void:
	print("Native apparatus review / three observed frames per exercise, failures=",failures)

func _new_sheet(columns:int)->Image:
	return Image.create(PANEL.x*columns,PANEL.y,false,Image.FORMAT_RGBA8)

func _place(sheet:Image,frame:Image,column:int)->void:
	if frame!=null:sheet.blit_rect(frame,Rect2i(Vector2i.ZERO,PANEL),Vector2i(column*PANEL.x,0))

func _render_weight_sheets()->void:
	root.size=PANEL
	(header_label.get_parent() as ColorRect).size=Vector2(PANEL.x,42)
	header_label.position.y=0.0;header_label.size=Vector2(PANEL.x-16,40)
	header_label.add_theme_font_size_override("font_size",19)
	await process_frame
	var stage:=actor.get_parent()
	var yard:FixtureYard
	var floor_slice:=FloorSlice.new();stage.add_child(floor_slice)
	
	var g:=_growth_level(0.65)
	actor.anatomical_model.set_physique({"fat":16.0,"tone":2,"groups":_scaled_groups(MAIN_PROFILE_GROUPS,0.65)},g)
	var bounds:=OS.get_environment("DVOR_EXERCISE_IDS")
	var ids:=PackedInt32Array()
	if bounds.is_empty():
		for i in Balance.EXERCISE_COUNT: ids.append(i)
	else:
		for id in bounds.split(","): ids.append(int(id))
	for ex in ids:
		_check(ex>=0 and ex<Balance.EXERCISE_COUNT,"invalid exercise")
		var station:=0
		if ex in [5,34,35,36]:station=1
		elif ex==6:station=2
		elif ex==22:station=9
		elif ex==23:station=16
		elif ex in [24,25,26,27]:station=17
		elif ex in [28,29,30,31,32,33]:station=18
		elif ex==1 or ex in Balance.FLOOR_STATICS:station=-1
		var place:Vector3=Layout.center(station) if station>=0 else Layout.FLOOR_POINTS[0]
		actor.position=place;actor.rotation.y=0.0;actor.walk(0.0,0.0,g)
		if is_instance_valid(yard):yard.free()
		yard=FixtureYard.new();stage.add_child(yard);yard.isolate(station)
		floor_slice.visible=station==-1
		var target:=place+Vector3(0,1.58,0)
		var offset:=Vector3(3.2,0.64,-4.4)
		camera.size=3.65
		if station==-1:
			target=place+Vector3(0,0.54,0.78) if ex!=16 else place+Vector3(0,0.95,0.12)
			offset=Vector3(4.0,1.4,-1.7);camera.size=2.30
		elif ex==6:
			target.y=place.y+0.76;target.z+=0.18;offset=Vector3(3.5,1.28,-2.0);camera.size=2.65
		elif ex==22:
			target.y=place.y+1.12;offset=Vector3(2.2,0.72,-6.0);camera.size=3.10
		elif ex==5:target.y=place.y+1.20;camera.size=3.05
		elif ex in [2,17,18,19]:
			# At lockout the entire trunk is above the 2.65 m rail; a
			# hang-height camera clips the head under its caption.
			target.y=place.y+2.42;camera.size=3.55
		elif ex==20:target+=Vector3(-1.22,0,0.52);camera.size=3.55
		if ex==23:target=place+Vector3(0,.97,0);offset=Vector3(3.2,1.05,-2.16);camera.size=2.15
		elif ex==24:target=place+Vector3(0,.80,.12);offset=Vector3(2.85,1.5,-1.7);camera.size=2.35
		elif ex in [25,26,27]:target=place+Vector3(1.25,1.05,0);offset=Vector3(3.16,1.12,-4.0);camera.size=2.55
		elif ex>=28:target=place+Vector3(0,1.92,0);offset=Vector3(3.40,.63,-5.45);camera.size=4.03
		camera.position=target+offset;camera.look_at(target)
		var mass:=60.0 if ex in [6,22] else (10.0 if ex in [0,5] else 0.0)
		if ex==23:actor.set_scott_stack([5.0,2.5]);mass=23.0
		elif ex in [24,25,26,27]:mass=14.0
		elif ex==29:mass=12.5
		var pe:=0 if ex in [7,8,9] else ex
		for i in range(25): actor.pose(pe,0.0,0.0,1.0,mass,g,0,false,1.0,1.0/60,ex,1.4)
		var sheet:=_new_sheet(3);var slot:=0
		for i in 61:
			var t:=float(i)/60.0
			var p:=0.5-0.5*cos(t*TAU) if ex not in Balance.STATICS else smoothstep(0.0,0.65,t)
			if ex in [7,8]:
				actor.position=place+Vector3(0,sin(t*PI)*0.46,sin(t*PI)*0.32)
				actor.rotation.y=smoothstep(0.0,1.0,t)*(TAU if ex==8 else PI)
				actor.airborne_pose(t,g,ex==8)
			else:
				actor.pose(pe,0.0 if ex==9 else p,0.06*sin(t*TAU),1.0,mass,g,0,false,1.0,1.0/60,ex,1.4)
			if i in [0,15,30]:
				_place(sheet,await _capture("%s · %02d/60"%[Records.EXERCISES[ex],i]),slot);slot+=1
		_dump(sheet,"field_ex_%02d.png"%ex)

func _render_profile_sheets()->void: pass
func _render_relief_comparison()->void: pass
