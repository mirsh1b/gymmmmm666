extends SceneTree
const Yard=preload("res://yard.gd")
const Raw=preload("res://workout_park.gd")
const Map=preload("res://district_map.gd")
const Dress=preload("res://campus_dressing.gd")
const Grocer=preload("res://world/grocer_display.gd")
var total:=0;var bad:=0
func ck(result:bool,label:String)->void:
	total+=1
	if not result:bad+=1;printerr("FAIL "+label)
func _initialize()->void:call_deferred("go")
func go()->void:
	var y:=Yard.new();root.add_child(y)
	var p:=Raw.new();Map.shop(p,-1.,"grocery");Dress.store(p,-1.)
	var counts:={};var goods:Array=[];var cold:=0
	for key in p.batches:
		var id:=str(key).split(":")[0]
		if not id.begins_with("grocer_"):continue
		id=id.trim_prefix("grocer_")
		if not id in Grocer.TYPES:continue
		for e in p.batches[key]:
			counts[id]=int(counts.get(id,0))+1;var t:Transform3D=e[0];var size:=t.basis.get_scale()
			ck(t.origin.x< -14.5 and absf(t.origin.z-19.)<3.7,"All products inside existing shop behind service counter")
			goods.append([id,t,size])
			if t.origin.z<17.0:
				cold+=1;ck(id=="water" and t.origin.z>=15.55 and t.origin.z<=16.65 and t.origin.x> -15.1 and t.origin.x< -14.38,"Chilled bottles sit within the actual protected cabinet cavity")
			else:ck(t.origin.z>17.15,"Shelf and refrigerator don't intersect")
	for g in goods:
		var t:Transform3D=g[1];var size:Vector3=g[2];var bottom:=t.origin.y-size.y*.5;var seated:=false
		for top in [.452,1.032,1.612,.248,.653,1.058,1.463]:
			if absf(bottom-top)<.002:seated=true
		for h in goods:
			var u:Transform3D=h[1];var size2:Vector3=h[2]
			if absf(u.origin.y+size2.y*.5-bottom)<.002 and Vector2(t.origin.x-u.origin.x,t.origin.z-u.origin.z).length()<.012:seated=true
		ck(seated,"A physical support for every chilled bottle or shelf pack")
	ck(cold==24 and goods.size()>=90 and counts.size()==4,"Only four existing catalogue lines; 24 chilled waters")
	var ticket_count:=0;var original_fruit:=0
	for child in p.get_children():
		if child is Label3D and str(child.name).begins_with("ShelfTicket"):ticket_count+=1
	for key in p.batches:
		if str(key)=="garden_ovoid:0":original_fruit+=p.batches[key].size()
	ck(ticket_count==4 and original_fruit==18,"Four native store tickets, original 18 outdoor fruit unchanged")
	# Verify actual SKU placement against the nearest physical price card, not the helper array.
	for g in goods:
		var t:Transform3D=g[1]
		if t.origin.z<17.:continue
		var nearest:Label3D;var distance:=INF
		for child in p.get_children():
			if child is Label3D and str(child.name).begins_with("ShelfTicket") and absf(child.position.z-t.origin.z)<distance:
				distance=absf(child.position.z-t.origin.z);nearest=child
		var tag:String=str(nearest.name).trim_prefix("ShelfTicket")
		ck(Grocer.TYPES[int(tag)]==g[0],"Correct shelf-edge SKU directly under each physical item")
	for id in Grocer.TYPES:
		var mesh:Mesh=y.park.resource_pool.mesh_for("grocer_"+id,0)
		ck(mesh.material.get_shader_parameter("printed").get_image().has_mipmaps(),"Actual mipmapped original label")
		var faces:=mesh.get_faces()
		for h in [-.3,0.,.20]:
			var hit_side:=false
			for i in range(0,faces.size(),3):
				var a:=faces[i];var b:=faces[i+1];var c:=faces[i+2]
				if (c-a).cross(b-a).normalized().dot(Vector3.RIGHT)<.60:continue
				var hit=Geometry3D.ray_intersects_triangle(Vector3(2,h,.082),Vector3.LEFT,a,b,c)
				if hit!=null and hit.x>.23:hit_side=true;break
			ck(hit_side,"Real aisle-facing side polygon, not detached lids")
	ck(y.park.obstacles.size()==117 and y.park.camera_solids.size()==30 and y.park.lamp_positions.size()==29,"Game physics/camera environment registry unchanged")
	print("LAVKA checks=",total," errors=",bad," SKUs=",counts," chilled=",cold," original_fruit=",original_fruit," native_tickets=",ticket_count)
	p.free();y.free();await process_frame;quit(1 if bad else 0)
