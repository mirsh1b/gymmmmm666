extends SceneTree
# Shelf presentation is not purchasable inventory. Verify the scene binding and
# world-space support separately from shop UI + existing navigation regressions.
const Yard=preload("res://yard.gd")
var total:=0;var bad:=0
func ck(result:bool,label:String)->void:
	total+=1
	if not result:bad+=1;printerr("FAIL "+label)
func _initialize()->void:call_deferred("go")
func go()->void:
	var y:=Yard.new();root.add_child(y)
	var p=y.park;var counts:={};var tris:=0;var boxes:Array[Transform3D]=[]
	for batch in p.render_batches:
		var id:=str(batch.name).trim_prefix("Park_").split("_0_")[0]
		if not id.begins_with("retail_"):continue
		var mm:MultiMesh=batch.multimesh
		counts[id]=int(counts.get(id,0))+mm.instance_count
		var arrays:=mm.mesh.surface_get_arrays(0);var idx=arrays[Mesh.ARRAY_INDEX]
		var count:int=idx.size() if idx!=null and idx.size()>0 else arrays[Mesh.ARRAY_VERTEX].size()
		tris+=count/3*mm.instance_count
		if id in ["retail_tub","retail_carton"]:
			# Test actual front-facing body triangles, not the AABB (the two caps
			# alone can make a broken, flattened package report a full-height box).
			var faces:=mm.mesh.get_faces()
			for level in [-.38,-.16,.0,.20]:
				for zz in [-.13,.13]:
					var hit_front:=false
					for j in range(0,faces.size(),3):
						var a:=faces[j];var b:=faces[j+1];var c:=faces[j+2]
						if (c-a).cross(b-a).normalized().dot(Vector3.LEFT)<.60:continue
						var hit=Geometry3D.ray_intersects_triangle(Vector3(-2,level,zz),Vector3.RIGHT,a,b,c)
						if hit!=null and hit.x<-.30:hit_front=true;break
					ck(hit_front,"Visible continuous FRONT surface at actual height "+str(level)+" / "+id)
			if id=="retail_tub":
				# Facing the aisle from -X, screen-right is +Z. The right
				# edge of the printed word must sample farther right in the PNG.
				var verts:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX];var uvs:PackedVector2Array=arrays[Mesh.ARRAY_TEX_UV]
				var left:=-2.;var right:=-2.
				for k in verts.size():
					var at:=verts[k]
					if at.x<-.435 and absf(at.y+.39)<.003:
						if at.z<-.10 and at.z>-.15:left=uvs[k].x
						if at.z>.10 and at.z<.15:right=uvs[k].x
				ck(left>.0 and right>left+.04 and right<1.,"Cylindrical ПРОТЕИН reads left-to-right from the aisle")
			ck(mm.mesh.material.get_shader_parameter("print_map").get_image().has_mipmaps(),"Vector-printed packs retain mip chains")
			if DisplayServer.get_name()!="headless":
				for i in mm.instance_count:boxes.append(mm.get_instance_transform(i))
		if id=="retail_oak":
			for channel in ["oak_grain","oak_surface"]:ck(mm.mesh.material.get_shader_parameter(channel).get_image().has_mipmaps(),"Photographic oak material")
	ck(counts.get("retail_tub")==42 and counts.get("retail_carton")==18,"60 physical units: two genuine categories")
	ck(counts.get("retail_oak")==4 and counts.get("retail_back")==1,"Three shelf decks, real counter and pegboard frame")
	# Dummy rendering backend discards per-instance transforms. In headless mode
	# exercise the exact real District assembly and inspect it BEFORE it flushes
	# those transforms to the renderer. Graphical runs use uploaded transforms.
	if DisplayServer.get_name()=="headless":
		var raw:=preload("res://workout_park.gd").new()
		p.District.shop(raw,1.0,"sports")
		for group in raw.batches:
			if str(group).begins_with("retail_tub:") or str(group).begins_with("retail_carton:"):
				for entry in raw.batches[group]:boxes.append(entry[0])
		raw.free()
	ck(boxes.size()==60,"Actual district assembly supplied all package transforms")
	for meas:Transform3D in boxes:
		var h:=meas.basis.get_scale().y;var bottom:=meas.origin.y-h*.5;var seated:=false
		for base in [.451,1.031,1.611]:
			if absf(bottom-base)<.002:seated=true
		for other:Transform3D in boxes:
			if absf(other.origin.y+other.basis.get_scale().y*.5-bottom)<.002 and Vector2(other.origin.x-meas.origin.x,other.origin.z-meas.origin.z).length()<.02:seated=true
		ck(seated,"Boxes sit on boards/other boxes, not floating")
		ck(meas.origin.x>14.83 and meas.origin.x<15.21 and absf(meas.origin.z-19.)<2.6,"Behind existing counter, inside display bay")
	ck(tris<30200,"Detail under 30,200 instanced pack/deck tris")
	ck(p.retail_spots.size()==2,"Exactly two visible localized sources")
	for level in [0,1,2,3]:
		p.set_visuals(level,0)
		for index in p.retail_spots.size():
			var light:SpotLight3D=p.retail_spots[index]
			ck(light.visible==(level>=2) and light.shadow_enabled==(level>=3 or (level==2 and index==0)),"Quality-specific light and shadow budget")
			ck(light.spot_range<3.5 and light.spot_angle<=40,"No broad omnidirectional fill")
	ck(p.obstacles.size()==117 and p.camera_solids.size()==30 and p.lamp_positions.size()==29,"Existing collision, camera and environment lamp registry stay exact")
	y.free();await process_frame
	print("SPORT_SHELF_ART checks=",total," errors=",bad," inventory=",counts," art_triangles=",tris);quit(1 if bad else 0)
