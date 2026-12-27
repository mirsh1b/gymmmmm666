extends SceneTree
# Structural/preset regressions for the eye-level set dressing (native captures inspect appearance).
const Yard=preload("res://yard.gd")
const District=preload("res://district_map.gd")
const Park=preload("res://workout_park.gd")
const Layout=preload("res://station_layout.gd")
var failures:int=0
func _initialize()->void:call_deferred("run")
func insist(ok:bool,n:String)->void:
	if not ok:failures+=1;push_error(n)
func run()->void:
	var y:=Yard.new();root.add_child(y)
	var p=y.park
	var words:={}
	for sign in p.find_children("*","Label3D",false,false):words[sign.text]=true
	for label in ["ЛАВКА  •  ПРОДУКТЫ","АТЛЕТ  •  СПОРТТОВАРЫ","СИЛОВОЙ ЗАЛ","СТАРТОВАЯ ЗОНА"]:
		insist(words.has(label),"Distinctive eye-level signage "+label)
	var translucent:int=0;var landmarks:int=0;var crowns:int=0
	for batch in p.render_batches:
		var name:=str(batch.name);var mm:MultiMesh=batch.multimesh
		if name.begins_with("Park_campus_glass"):
			translucent+=mm.instance_count
			insist(mm.mesh.material.shader==preload("res://campus_glazing.gdshader"),"Real storefront glass on independent material")
		elif name.begins_with("Park_facade_2"):
			landmarks+=mm.instance_count
		elif name.begins_with("Park_evergreen"):crowns+=mm.instance_count
	# Separate pre-batch positions retain the original six facade panes even
	# under the headless driver, which does not preserve instance readback.
	var owners:=Park.new();District.hall(owners);District.shop(owners,-1,"grocery");District.shop(owners,1,"sports")
	var original_fronts:=0;var high_rear:=0
	for part in owners.batches.get("campus_glass:0",[]):
		var pos:Vector3=part[0].origin
		if pos.z<-19.9 and pos.y>3.:high_rear+=1
		elif is_equal_approx(pos.z,-5.) or (absf(pos.x)>8. and pos.z>15.):original_fronts+=1
	owners.free()
	insist(original_fronts==6 and high_rear==6 and translucent==original_fronts+high_rear,"Original six storefront/hall facade panes plus six real north clerestories")
	insist(landmarks==9 and crowns>0,"Nine non-playable near-city blocks and varied outer treeline")
	# Dedicated camera-solid boxes retain exact positions even on Godot's dummy
	# headless renderer (its MultiMesh instance transform getter discards data).
	var city_bounds:=0
	for bounds in p.camera_solids:
		if bounds.size.y<7.9 or minf(bounds.size.x,bounds.size.z)<8.0:continue
		city_bounds+=1
		insist(bounds.end.x<District.MIN_X or bounds.position.x>District.MAX_X or bounds.end.z<District.MIN_Z or bounds.position.z>District.MAX_Z,"Entire residential block is beyond the fence")
	insist(city_bounds==landmarks,"Each visible block corresponds to a real bounded exterior")
	var nuts:=0
	for group in y.find_children("*","MultiMeshInstance3D",false,false):
		var mm:MultiMesh=group.multimesh
		if mm.mesh is CylinderMesh and is_equal_approx(mm.mesh.height,.022):
			insist(mm.instance_count==8 and is_equal_approx(mm.mesh.top_radius,.018),"Eight original-sized anchor bolts per pullup")
			nuts+=mm.instance_count
	insist(nuts==40,"Every pull-up bolt retained")
	for where in [District.EVENT_ENTRY,District.GATE]+District.EVENT_WAIT+District.SHOP_DOORS.values()+District.SHOP_POINTS.values():
		insist(not p.blocked(where) and not Layout.blocked(where),"Existing public point still clear")
	for i in Layout.CENTERS.size():insist(not p.blocked(Layout.center(i)+Vector3.BACK*1.25),"Equipment approach unchanged")
	for preset in [0,2]:
		p.set_visuals(preset,1)
		for batch in p.render_batches:
			if str(batch.name).begins_with("Park_campus_glass"):
				insist(batch.visible and is_equal_approx(float(batch.multimesh.mesh.material.get_shader_parameter("weather")),1.),"Glass reacts to rain at every preset")
	print("CAMPUS_SCENERY failures=",failures," translucent=",translucent," housing=",landmarks," original_fasteners=",nuts)
	y.free();quit(0 if failures==0 else 1)
