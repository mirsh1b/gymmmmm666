extends SceneTree
# Structural/preset regressions for the eye-level set dressing (native captures inspect appearance).
const Yard=preload("res://yard.gd")
const District=preload("res://district_map.gd")
const Park=preload("res://workout_park.gd")
const Layout=preload("res://station_layout.gd")
const Facades=preload("res://world/residential_facade.gd")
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
	var housing:Array[MultiMesh]=[]
	for batch in p.render_batches:
		var name:=str(batch.name);var mm:MultiMesh=batch.multimesh
		if name.begins_with("Park_campus_glass"):
			translucent+=mm.instance_count
			insist(mm.mesh.material.shader==preload("res://campus_glazing.gdshader"),"Real storefront glass on independent material")
		elif name.begins_with("Park_apartment_core_2_"):
			# One core per actual bounded block, not all render strips or panes.
			housing.append(mm);landmarks+=mm.instance_count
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
	# Check the actual pre-batch core for each distinct city lot, including
	# width/depth, rotation, 42 cm masonry reveal and exact camera-solid AABB.
	# Headless RenderingServer does not retain per-instance MM transform reads.
	var probe:=Park.new()
	for block in Facades.CITY_BLOCKS:
		var at:=Vector3(block[0],0,block[1]);var r:=Basis(Vector3.UP,float(block[2]))
		var h:=float(block[3])*Facades.FLOOR;var w:float=block[4];var d:float=block[5]
		probe.building(at,block[2],block[3],w,d,true)
		var entries:Array=probe.batches.get("apartment_core:2",[])
		var expected:=Transform3D(r*Basis.from_scale(Vector3(w,h,d-Facades.REVEAL)),at+r*Vector3(0,h*.5,-Facades.REVEAL*.5))
		insist(not entries.is_empty() and entries.back()[0].is_equal_approx(expected),"Correct position and dimensions of recessed structural core at "+str(at))
		var envelope:AABB=Transform3D(r,at)*AABB(Vector3(-w*.5,0,-d*.5),Vector3(w,h,d))
		var matching:=0
		for box:AABB in p.camera_solids:
			if box.is_equal_approx(envelope):matching+=1
		insist(matching==1,"Exactly one original enclosing camera-solid of the right size at "+str(at))
	insist(probe.batches.get("apartment_core:2",[]).size()==9,"No extra or missing structural cores before spatial batching")
	probe.free()
	# Validate the actual six vertices at the full-radius plane of each
	# machined head; preserve all 40 original pullup centers/radii and prove
	# the additional 80 dip feet bolts, instead of expecting dummy cylinders.
	var nuts:=0;var dip_nuts:=0
	var groups:={}
	for node in y.find_children("*","MeshInstance3D",false,false):
		if not str(node.name).begins_with("OutdoorAnchorHex"):continue
		var m:Array=node.mesh.surface_get_arrays(0);var vs:PackedVector3Array=m[Mesh.ARRAY_VERTEX]
		var dips:bool=node.get_meta("facility_dip_mount")
		var at:=Layout.nearest(node.position,5 if dips else 0)
		insist(at>=0 and Layout.center(at).is_equal_approx(node.position) and not groups.has(at),"One physical fastener group on the authored station")
		groups[at]=true
		var offset:=.081 if dips else .105
		var radius:=.0125 if dips else .018
		var y_plane:=.078 if dips else .097
		for x:float in ([-.35,.35] if dips else [-1.22,1.22]):
			for z:float in ([-.8,.9] if dips else [0.]):
				for dx:float in [-offset,offset]:
					for dz:float in [-offset,offset]:
						var centers:=Vector3(x+dx,y_plane,z+dz)
						var hex_ok:=true
						for j in 6:
							var angle:=j*TAU/6.-(dx+dz)*3.1
							var target:=centers+Vector3(cos(angle)*radius,0,sin(angle)*radius)
							var exists:=false
							for v in vs:
								if v.distance_squared_to(target)<1e-10:exists=true;break
							hex_ok=hex_ok and exists
						insist(hex_ok,"Actual hex head at the designated post-foot center")
						if hex_ok:
							if dips:dip_nuts+=1
							else:nuts+=1
	insist(groups.size()==10 and nuts==40 and dip_nuts==80,"All 40 original pull-up bolts and 80 new dip bolts are physical and visible")
	for where in [District.EVENT_ENTRY,District.GATE]+District.EVENT_WAIT+District.SHOP_DOORS.values()+District.SHOP_POINTS.values():
		insist(not p.blocked(where) and not Layout.blocked(where),"Existing public point still clear")
	for i in Layout.CENTERS.size():insist(not p.blocked(Layout.center(i)+Vector3.BACK*1.25),"Equipment approach unchanged")
	for preset in [0,2,3,1]:
		p.set_visuals(preset,1)
		for mm:MultiMesh in housing:
			var mat:ShaderMaterial=mm.mesh.material
			insist(mm.mesh is BoxMesh and mm.mesh.get_aabb().is_equal_approx(AABB(-Vector3.ONE*.5,Vector3.ONE)),"Preset cannot rescale the instanced core unit mesh")
			var desired=preload("res://environment/mineral_residential.gdshader") if preset>=2 else preload("res://yard_scenery.gdshader")
			insist(mat.shader==desired and int(mat.get_shader_parameter("kind"))==(17 if preset>=2 else 3),"Real housing cores choose residential or legacy material on all four presets")
		for batch in p.render_batches:
			if str(batch.name).begins_with("Park_campus_glass"):
				insist(batch.visible and is_equal_approx(float(batch.multimesh.mesh.material.get_shader_parameter("weather")),1.),"Glass reacts to rain at every preset")
	print("CAMPUS_SCENERY failures=",failures," translucent=",translucent," housing=",landmarks," original_fasteners=",nuts," dip_fasteners=",dip_nuts)
	y.free();quit(0 if failures==0 else 1)
