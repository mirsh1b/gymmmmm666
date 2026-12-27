extends SceneTree
# True geometric ray test on live authored render transforms; no image substitute.
const Park=preload("res://workout_park.gd")
const District=preload("res://district_map.gd")
const Dress=preload("res://campus_dressing.gd")
const Occlusion=preload("res://environment/solid_occluders.gd")
const UNIT=AABB(Vector3(-.5,-.5,-.5),Vector3.ONE)
const OPENINGS=[Vector2(-7.3,2.1),Vector2(-4.4,2.1),Vector2(3.8,2.1),Vector2(6.7,2.1),Vector2(9.6,2.1),Vector2(11.9,1.65)]
var checks:=0;var fails:=0
func ck(value:bool,msg:String)->void:
	checks+=1
	if not value:
		fails+=1
		if fails<12:push_error(msg)
func hit(t:Transform3D,a:Vector3,b:Vector3)->bool:
	var inv:=t.affine_inverse()
	return UNIT.intersects_segment(inv*a,inv*b)!=null
func blocked(geometry:Array[Transform3D],a:Vector3,b:Vector3)->bool:
	for t in geometry:
		if hit(t,a,b):return true
	return false
func _initialize()->void:call_deferred("run")
func run()->void:
	var p:=Park.new();p.rng.seed=192703;District.hall(p);Dress.hall(p)
	var opaque:Array[Transform3D]=[];var panes:Array[Transform3D]=[]
	var old:=0;var clear_area:=0.
	for key in p.batches:
		var k:=str(key).get_slice(":",0)
		for pair in p.batches[key]:
			var t:Transform3D=pair[0]
			if absf(t.origin.z+20.)>1.:continue
			if k=="campus_glass":
				panes.append(t);clear_area+=t.basis.get_scale().x*t.basis.get_scale().y
				ck(is_equal_approx(t.basis.get_scale().z,.028),"Actual 28 mm sheet")
			else:
				opaque.append(t)
				if k=="glass":old+=1
	var occ:=Occlusion.wall_transforms(p.batches)
	var passed:=0;var total:=0;var by_pane:=[]
	for spec:Vector2 in OPENINGS:
		var good:=0;var count:=0
		for ix in 11:
			for iy in 9:
				var x:=spec.x+((ix+.5)/11.-.5)*(spec.y-.09)
				var y:=3.143+(iy+.5)*.904/9.
				for yaw:float in [-.20,0.,.20]:
					var a:=Vector3(x+yaw*.65,y,-19.35);var b:=Vector3(x-yaw*.65,y,-20.65)
					var solid:=blocked(opaque,a,b)
					if not solid and blocked(panes,a,b):
						good+=1
						ck(not blocked(occ,a,b),"No invisible occluder across physical aperture")
					total+=1;count+=1
		passed+=good;by_pane.append([good,count])
		ck(good>count*.65,"Every one of six panes genuinely looks through the wall")
		ck(p.blocked(Vector3(spec.x,0,-20)),"Original movement boundary retained below window")
		for height:float in [1.50,2.75,4.50]:
			ck(blocked(opaque,Vector3(spec.x,height,-19.35),Vector3(spec.x,height,-20.65)),"Never punch an escape or hole in web/lintel")
	ck(old==0 and panes.size()==6,"Replace six opaque-painted placeholders with six real transparent sheets")
	ck(clear_area>10. and clear_area<11.,"Clear six-pane glass area (square metres)")
	ck(not p.blocked(Vector3(0,0,-20)),"Existing center exit remains open")
	var camera_ok:=0
	for bounds in p.camera_solids:
		if is_equal_approx(bounds.size.z,.34) and is_equal_approx(bounds.size.y,5.4) and is_equal_approx(bounds.get_center().z,-20.):camera_ok+=1
	ck(camera_ok==2,"Exactly two unchanged solid camera boundaries")
	var orig_lights:=0
	for n in p.get_children():
		if n is OmniLight3D:orig_lights+=1
	ck(orig_lights==2,"No extra hall light or shadow render")
	print("CLERESTORY panes=",panes.size()," legacy_opaque=",old," clear_area_m2=",clear_area," clear_probe_rays=",passed,"/",total," by_pane=",by_pane," camera_walls=",camera_ok," hall_room_lights=",orig_lights," total_checks=",checks," failures=",fails)
	p.free();quit(1 if fails else 0)
