extends SceneTree
const Yard=preload("res://yard.gd")
const Room=preload("res://world/lifting_room_art.gd")
const Stock=preload("res://world/stored_iron.gd")
const Plate=preload("res://plate_load.gd")
var total:=0;var bad:=0
func ck(result:bool,label:String)->void:
	total+=1
	if not result:bad+=1;printerr("FAIL "+label)
func _initialize()->void:call_deferred("go")
func go()->void:
	var y:=Yard.new();root.add_child(y)
	var nodes:=y.find_children("*","MeshInstance3D",true,false);var pad_count:=0;var panels:=0
	for n:MeshInstance3D in nodes:
		if n.has_meta("support_envelope_metres"):
			pad_count+=1
			var orig:Vector3=n.get_meta("support_envelope_metres");var a:=n.mesh.get_aabb()
			ck(a.size.is_equal_approx(orig) and a.get_center().length()<.0001,"Existing exact support envelope retained")
			ck(n.mesh.get_faces().size()>=1600 and n.material_override==Room.material(0),"Rounded real graphite upholstery")
		if n.material_override==Room.material(1):panels+=1
	ck(pad_count==6 and panels==2,"Six original upholstered pads and two original oak wall banks")
	var acoustic:Dictionary={}
	for batch in y.park.render_batches:
		var name:=String(batch.name)
		if name not in ["HallAcousticCassette","HallAcousticTimberSlats"]:continue
		ck(not acoustic.has(name) and batch.multimesh.instance_count==12,"Exactly twelve unique real acoustic cassettes/slat groups")
		var mesh:PrimitiveMesh=batch.multimesh.mesh;var sz:=mesh.get_aabb().size
		ck(sz.x<=2.23003 and sz.y<=.14003 and sz.z<=.42003,"Retained original overhead physical envelope")
		if name=="HallAcousticTimberSlats":
			ck(mesh.material==Room.material(4,Color("#d1b188")) and mesh.material.get_shader_parameter("surface_kind")==4,"Actual oak PBR acoustic slats")
		acoustic[name]=true
	ck(acoustic.size()==2,"Two exact suspended batches replace old flat acoustic panels")
	for m in [Room.material(0),Room.material(1)]:
		for key in ["pigment","surface_map"]:ck(m.get_shader_parameter(key).get_image().has_mipmaps(),"Physical source mip chain")
	var pegs:=0;var disks:=0;var lumps:=0;var stamps:=0
	for entry in Stock.layout():
		var kg:float=entry[0];var t:Transform3D=entry[1];var post:Vector3=entry[2];var squat:bool=entry[3]
		if kg==0.:pegs+=1;continue
		disks+=1
		var i:=Plate.VALUES.find(kg);var radius:float=Plate.RADII[i];var w:float=Plate.WIDTHS[i]
		var envelope:=.22 if squat else .25
		for j in 48:
			var angle:=j*TAU/48.;var loc:=Vector3(radius*cos(angle),w*.5,radius*sin(angle))
			for signum in [-1,1]:
				loc.y=w*.5*signum;var v:=t*loc
				ck(Vector2(v.x-post.x,v.z-post.z).length()<envelope and v.y>=.05,"Actual stored plate within already blocked post")
	for child in y.get_children():
		if str(child.name).begins_with("StoredIron_"):
			lumps+=1
			if str(child.name).contains("-"):stamps+=child.multimesh.instance_count
	ck(pegs==24 and disks==36 and lumps==9 and stamps==72,"36 physical castings, 72 face stamps, 24 pegs in nine batches")
	var mates:=y.find_children("RackMate*","Node3D",true,false);ck(mates.size()==18,"Eighteen matching stock pairs")
	for mate in mates:
		var upper=mate.get_parent().get_node("RackBell"+str(mate.name).trim_prefix("RackMate"))
		ck(is_equal_approx(upper.position.y,mate.position.y) and is_equal_approx(upper.position.x,mate.position.x) and is_equal_approx(mate.position.z-upper.position.z,.28) and upper.get_meta("dumbbell_kg")==mate.get_meta("dumbbell_kg"),"A matching pair has distinct places side by side on the same shelf")
	ck(y.park.obstacles.size()==117 and y.park.camera_solids.size()==30 and y.park.lamp_positions.size()==29,"Collision, camera and environment lamp registry stable")
	var p=y.park
	ck(p.clerestory_keys.size()==2,"Exactly two directional local window sources")
	for level in [0,1,2,3]:
		p.set_visuals(level,0);p.set_night(0.)
		for i in p.clerestory_keys.size():
			var light:SpotLight3D=p.clerestory_keys[i]
			ck(light.visible==(level>=2) and light.shadow_enabled==(level>=2 and (i==0 or level==3)),"Real preset and shadow budgets")
			var cx:float=-4.4 if i==0 else 9.6
			ck(light.position.is_equal_approx(Vector3(cx,3.72,-19.77)),"Light is placed INSIDE the real clerestory opening")
		for bank in p.hall_daylight_lamps:ck(is_equal_approx(bank.light_energy,1.75 if level>=2 else 4.15),"Reallocated unshadowed fill, no blanket energy gain")
		p.set_night(1.)
		for light in p.clerestory_keys:ck(not light.visible and not light.shadow_enabled and is_zero_approx(light.light_energy),"No simulated daylight at night")
		for bank in p.hall_daylight_lamps:ck(is_equal_approx(bank.light_energy,2.35),"Original artificial nighttime light")
	y.free();await process_frame
	print("LIFTING_ROOM_ART checks=",total," errors=",bad," stored_discs=",disks," stamps=",stamps," pegs=",pegs," batches=",lumps," pads=",pad_count," paired_dumbbells=",mates.size());quit(1 if bad else 0)
