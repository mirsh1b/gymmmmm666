extends SceneTree
# Original ink is checked against independent, freshly typeset canonical values;
# projection and visibility use the final physical glyphs, rails and castings.
const Main=preload("res://main.tscn")
const Slots=preload("res://save_slots.gd")
const Layout=preload("res://station_layout.gd")
const Iron=preload("res://free_weights.gd")
var g
var stock
var legend:Node3D
var ink:MeshInstance3D
var bad:=0;var checks:=0;var rays:=0
var min_digit:Dictionary={720:INF,1080:INF};var min_unit:Dictionary={720:INF,1080:INF}
var blockers:Array=[];var tokens:Dictionary={};var sampled:=0;var expected_corners:=0
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		bad+=1
		if bad<12:push_error(msg)
func _initialize()->void:call_deferred("run")
func tick(n:int)->void:
	for i in n:g._physics_process(1./60.);g._process(1./60.)
func tap()->void:
	for down in [true,false]:
		var e:=InputEventKey.new();e.keycode=KEY_E;e.physical_keycode=KEY_E;e.pressed=down
		Input.parse_input_event(e);Input.flush_buffered_events();tick(1)
	tick(47)
func independent_word(t:String)->TextMesh:
	var m:=TextMesh.new();m.text=t;m.depth=0.;m.pixel_size=.001;m.curve_step=2.;m.font_size=64;return m
func triangles(mesh:Mesh)->PackedVector3Array:
	var stream:=PackedVector3Array();var arr:=mesh.surface_get_arrays(0)
	var vs:PackedVector3Array=arr[Mesh.ARRAY_VERTEX];var ix:PackedInt32Array=arr[Mesh.ARRAY_INDEX]
	for i in ix:stream.append(vs[i])
	return stream
func points(m:MeshInstance3D)->PackedVector3Array:
	return m.global_transform*triangles(m.mesh)
func key(pt:Vector3)->Vector3i:return Vector3i(roundi(pt.x*10000),roundi(pt.y*10000),roundi(pt.z*10000))
# Adjacent spatial bins can contain the very same float32 outline vertex.
# A bin is only an index; use its actual metric distance, never a loose bin hit.
func actual_vertex(p:Vector3)->bool:
	var cell:=key(p)
	for actual:Vector3 in tokens.get(cell,[]):
		if actual.distance_to(p)<.00003:return true
	for dx in [-1,0,1]:
		for dy in [-1,0,1]:
			for dz in [-1,0,1]:
				var neighbor:=cell+Vector3i(dx,dy,dz)
				for actual:Vector3 in tokens.get(neighbor,[]):
					if actual.distance_to(p)<.00003:return true
	return false
func glyph(mesh:TextMesh,factor:float,face:Vector3,u:float,v:float)->AABB:
	var bbox:=AABB();var first:=true;var expected:=triangles(mesh);expected_corners+=expected.size()
	for native:Vector3 in expected:
		var off:Vector3=native-mesh.get_aabb().get_center()
		var p:=face+Vector3(-.00245-off.z,v+factor*off.y,u+factor*off.x)
		# Independent correspondence for every vertex, rather than a node label.
		ck(actual_vertex(p),"rendered outlines do not spell the expected bay weight")
		if first:bbox=AABB(p,Vector3.ZERO);first=false
		else:bbox=bbox.expand(p)
	return bbox
func collect_blockers(mid:Vector3)->void:
	var region:=AABB(mid+Vector3(-2.7,-.15,-1.7),Vector3(2.85,2.1,3.4))
	for node:MeshInstance3D in g.yard.find_children("*","MeshInstance3D",true,false):
		if not node.is_visible_in_tree() or not node.mesh or legend.is_ancestor_of(node):continue
		var b:=node.global_transform*node.get_aabb()
		if not b.grow(.003).intersects(region):continue
		blockers.append([b,node.global_transform*node.mesh.get_faces(),node.name])
func clear_ray(eye:Vector3,target:Vector3)->bool:
	rays+=1
	for rec in blockers:
		var b:AABB=rec[0]
		if b.grow(.0002).intersects_segment(eye,target)==null:continue
		var tri:PackedVector3Array=rec[1]
		for k in range(0,tri.size(),3):
			if Geometry3D.segment_intersects_triangle(eye,target,tri[k],tri[k+1],tri[k+2])!=null:return false
	return true
func projected(cam:Camera3D,b:AABB)->float:
	var low:=INF;var high:=-INF
	for i in 8:
		var p:Vector3=b.get_endpoint(i);var px:=cam.unproject_position(p)
		ck(not cam.is_position_behind(p) and cam.get_viewport().get_visible_rect().has_point(px),"glyph is actually inside the viewport")
		low=minf(low,px.y);high=maxf(high,px.y)
	return high-low
func inspect(sid:int)->void:
	var mid:Vector3=Layout.center(sid)+Vector3(-1.35,0,0)
	collect_blockers(mid)
	var ink_faces:=points(ink)
	for i in range(0,ink_faces.size(),3):
		var a:=ink_faces[i];var b:=ink_faces[i+1];var c:=ink_faces[i+2]
		ck((b-a).cross(c-a).x>=-.00000001,"real ink triangles face the aisle, not the steel")
		for p in [a,b,c]:
			var k:=key(p)
			if not tokens.has(k):tokens[k]=[]
			if not tokens[k].has(p):tokens[k].append(p)
	var bmesh:MeshInstance3D=legend.get_node("Enamel");var backing:=points(bmesh)
	var front:MeshInstance3D=stock.rails[0];var face_x:float=front.global_position.x-front.mesh.size.x*.5
	var ca:Color=ink.material_override.albedo_color.srgb_to_linear();var cb:Color=bmesh.material_override.albedo_color.srgb_to_linear()
	ck((cb.get_luminance()+.05)/(ca.get_luminance()+.05)>7.,"ticket ink has high contrast beyond color coding")
	for p in backing:
		ck(Layout.blocked(p) and p.x>=face_x-.0021 and p.x<=face_x+.0001,"all ticket backing stays seated on real rail and in old rack footprint")
	var cams:Dictionary={}
	for h in [720,1080]:
		var vp:=SubViewport.new();vp.size=Vector2i(h*16/9,h);vp.render_target_update_mode=SubViewport.UPDATE_DISABLED;root.add_child(vp)
		var cam:=Camera3D.new();vp.add_child(cam);cam.fov=g.yard.camera.fov;cam.current=true;cams[h]=cam
	var views:Array[Transform3D]=[]
	for off in [-.42,0.,.42]:
		g.walk_pos=mid+Vector3(.61,0,off);g.athlete.position=g.walk_pos
		g.yard.camera_mode=1;g.yard.yaw=-PI*.5;g.yard.pitch=.22;g.yard.zoom=3.15
		tick(2);g.yard._update_camera(1.)
		ck(not Layout.blocked(g.walk_pos) and not Layout.blocked(g.yard.camera.global_position),"real open approach and free camera")
		views.append(g.yard.camera.global_transform)
	for kg:float in Iron.DB_LOADS:
		var a:Node3D=stock.pairs[kg][0];var b:Node3D=stock.pairs[kg][1]
		var center:Vector3=(a.global_position+b.global_position)*.5
		ck(a.get_child(1).get_meta("casting_kg")==kg and b.get_child(1).get_meta("casting_kg")==kg,"independent actual full-size castings")
		var here:MeshInstance3D
		for rail:MeshInstance3D in stock.rails:
			var bed:float=rail.global_position.y+.5*rail.mesh.size.y
			if rail.global_position.x<center.x and absf(center.y-bed-preload("res://stock_iron_mesh.gd").bell_radius(kg))<.0001:here=rail;break
		if not here:ck(false,"no physical contact rail for test");continue
		var face:=Vector3(face_x,here.global_position.y,center.z)
		for bell in [a,b]:
			for dx in [-.018,.018]:
				for dy in [-.003,.003]:
					ck(actual_vertex(Vector3(face.x-.00245,face.y+dy,bell.global_position.z+dx)),"two actual witness ticks center on these bells")
		var digit:=independent_word(str(int(kg)));var unit:=independent_word("кг")
		var d:=.050/digit.get_aabb().size.y;var u:=.028/unit.get_aabb().size.y
		var db:=glyph(digit,d,face,-(.014+unit.get_aabb().size.x*u)*.5,0.)
		var ub:=glyph(unit,u,face,(.014+digit.get_aabb().size.x*d)*.5,-.011)
		for j in 3:
			var eye:=views[j].origin
			ck(not Layout.blocked(eye),"reader position is in an existing open aisle")
			for h:int in cams:
				var cam:Camera3D=cams[h];cam.global_transform=views[j]
				min_digit[h]=minf(min_digit[h],projected(cam,db));min_unit[h]=minf(min_unit[h],projected(cam,ub))
			for box in [db,ub]:
				for pos in [box.get_center(),box.get_endpoint(0),box.get_endpoint(3),box.get_endpoint(5),box.get_endpoint(6)]:
					ck(clear_ray(eye,pos),"hardware hides the actual kg or digit in bay "+str(kg))
		sampled+=1
	ck(ink_faces.size()==expected_corners+18*12,"no extra or missing number, unit or witness triangles")
	for h:int in cams:cams[h].get_parent().queue_free()
	ck(sampled==18 and min_digit[720]>=10. and min_unit[720]>=5.5 and min_digit[1080]>=15. and min_unit[1080]>=8.25,"legibility at walkable aisle distance")
	var outer_bounds:=AABB(mid+Vector3(-.26,0,-.92),Vector3(.52,1.805,1.84))
	for n in [bmesh,ink]:
		for i in 8:ck(outer_bounds.grow(.0001).has_point((n.global_transform*n.get_aabb()).get_endpoint(i)),"existing physical rack full envelope unchanged")
# Never create a shelf witness in a personal career. Accept dedicated CI
# roots or the actual generated private project_audit profile only.
func isolated_profile()->bool:
	var env_name:="APPDATA" if OS.get_name()=="Windows" else "XDG_DATA_HOME"
	var env_root:=OS.get_environment(env_name)
	if env_root.is_empty():return false
	var root_dir:=env_root.replace("\\","/").simplify_path().trim_suffix("/")
	var folder:=OS.get_user_data_dir().replace("\\","/").simplify_path().trim_suffix("/")
	if not root_dir.is_absolute_path() or not folder.begins_with(root_dir+"/"):return false
	for part in root_dir.split("/",false):
		if part=="dvor-ticket-qa" or part.begins_with("dvor-ticket-qa."):return true
	var audit_name:=folder.get_file()
	var audit_pattern:=RegEx.create_from_string("^DvorAudit_[0-9a-f]{32}$")
	var project_root:=ProjectSettings.globalize_path("res://").replace("\\","/").simplify_path().trim_suffix("/")
	return (audit_pattern.search(audit_name)!=null
		and root_dir.get_file()=="data"
		and root_dir.get_base_dir().get_file().begins_with("dvor-audit-project-")
		and project_root==root_dir.get_base_dir().path_join("project")
		and bool(ProjectSettings.get_setting("application/config/use_custom_user_dir",false))
		and String(ProjectSettings.get_setting("application/config/custom_user_dir_name",""))==audit_name)
func run()->void:
	if not isolated_profile():printerr("Dedicated dvor-ticket-qa or project_audit private profile required");quit(2);return
	var app=Main.instantiate();var prefix="user://tickets-%d"%Time.get_ticks_usec();app.store=Slots.new(prefix,prefix+"/legacy.json")
	ck(app.store.write_slot(0,{"nickname":"Шильды","version":11,"yard_population":1,"strength":[80.,80.,80.,80.,80.,80.],"endurance":[80.,80.,80.,80.,80.,80.]})==OK,"valid private fixture")
	root.add_child(app);await process_frame;await app.start_slot(0,"Шильды");g=app.game;g.set_process(false);g.set_physics_process(false)
	var sid:=Layout.TYPES.find(24);stock=g.yard.specialty.dumbbells;legend=g.yard.get_node("PairShelfTickets");ink=legend.get_node("Legends");var mesh:=ink.mesh
	ck(legend.get_child_count()==2 and not legend.is_processing() and not legend.is_physics_processing(),"two static meshes, no script ticks")
	for n:MeshInstance3D in legend.get_children():
		ck(n.mesh.get_surface_count()==1 and n.get_child_count()==0 and not n.is_processing() and not n.is_physics_processing(),"one static material draw; no colliders, E targets or billboards")
	inspect(sid);g.walk_pos=Layout.center(sid)+Vector3(0,0,1.05);g.athlete.position=g.walk_pos;g.refresh_hud();tap()
	ck(g.mounted and g.station_id==sid,"genuine E reaches this shelf")
	for i in 18:g.change_weight(1);tick(1)
	ck(stock.hidden_kg==40. and stock.hidden_count==2 and not stock.pairs[40.][0].is_visible_in_tree() and not stock.pairs[40.][1].is_visible_in_tree(),"actual empty 40kg bay")
	ck(ink.is_visible_in_tree() and ink.mesh==mesh,"same unmodified permanent ink with both bells absent")
	tap();ck(not g.mounted and stock.hidden_count==0 and stock.pairs[40.][0].is_visible_in_tree() and stock.pairs[40.][1].is_visible_in_tree() and ink.mesh==mesh,"return both castings to their permanently marked bay")
	print("SHELF_TICKETS bays=",sampled," sightlines=",rays," 720 digit/unit px=",min_digit[720],"/",min_unit[720]," 1080 digit/unit px=",min_digit[1080],"/",min_unit[1080]," checks=",checks," failures=",bad)
	app.queue_free();await process_frame;quit(1 if bad else 0)
