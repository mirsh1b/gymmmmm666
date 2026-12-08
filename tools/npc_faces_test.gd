extends SceneTree
const Athlete=preload("res://athlete.gd")
const Faces=preload("res://npc_faces.gd")
const Crowd=preload("res://npc_crowd.gd")
const Bout=preload("res://arena_bout.gd")
var failures:int=0
func _initialize()->void:
	call_deferred("_run")
func check(ok:bool,message:String)->void:
	if not ok:
		failures+=1
		push_error(message)
func _run()->void:
	var athlete:=Athlete.new()
	root.add_child(athlete)
	var model=athlete.anatomical_model
	var growth:Array=[0.35,0.35,0.35,0.35,0.35,0.35]
	athlete.walk(0.0,0.0,growth)
	var reference:PackedVector3Array=model.body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var seen:Dictionary={}
	var beards:Dictionary={}
	var eye_colors:Dictionary={}
	var meshes:Array=[]
	for i in range(30):
		model.set_face_identity(i)
		athlete.walk(0.0,0.0,growth)
		var vertices:PackedVector3Array=model.body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var moved:int=0
		var signature:Array=[]
		for j in range(vertices.size()):
			var distance:float=vertices[j].distance_to(reference[j])
			if distance>0.00001:
				moved+=1
				signature.append(vertices[j])
				check(model.base_vertices[j].y>1.545 and model.base_vertices[j].y<1.715 and distance<0.03,"Sculpt escaped face region")
		check(moved>30,"NPC %d has real facial geometry"%i)
		seen[hash(signature)]=true
		var mat:ShaderMaterial=model.material_slots[0]
		var row:Array=Faces.profile(i)
		beards[int(mat.get_shader_parameter("beard_style"))]=true
		eye_colors[model.head_accessories.eye_material.get_shader_parameter("iris_color")]=true
		check(int(mat.get_shader_parameter("beard_style"))==int(row[7]),"Correct beard style")
		check(model.head_accessories.face_identity==i and model.head_accessories.brows.size()==2,"Attached individual brows")
		var mesh:Mesh=model.body.mesh
		model.set_face_identity(i)
		athlete.walk(0.0,0.0,growth)
		check(model.body.mesh==mesh,"Stable identity does not rebuild mesh")
		meshes.append(mesh)
		model.set_face_damage([0.5,0.2,0.0,0.1,0.0,0.0,0.0,0.0])
		athlete.pose(0,0.5,0.0,1.0,0.0,growth)
		check(model.body.mesh==mesh and int(mat.get_shader_parameter("beard_style"))==int(row[7]),"Pose and injury preserve face")
		await process_frame
	check(seen.size()==30 and beards.size()==8 and eye_colors.size()==4,"30 unique meshes, eight beard styles, four iris colors")
	model.set_face_identity(28)
	athlete.walk(0.0,0.0,growth)
	check(model.body.mesh==meshes[28],"Face identity included in bounded mesh cache")
	model.set_face_identity(-1)
	athlete.walk(0.0,0.0,growth)
	check(model.body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]==reference,"Original player geometry unchanged")
	check(int(model.material_slots[0].get_shader_parameter("beard_style"))==0,"Player stays clean shaven")
	var crowd:=Crowd.new()
	crowd.become_authority([])
	var saved:Array=JSON.parse_string(JSON.stringify(crowd.profiles))
	var bout:=Bout.new()
	bout.setup(root,0,[5,9],saved,42)
	check(bout.actors[0].anatomical_model.face_identity==5 and bout.actors[1].anatomical_model.face_identity==9,"Combat duplicate uses same identity")
	var frame:Array=bout.frame()
	check(int(frame[0][0])==5 and int(frame[1][0])==9,"Existing arena wire identifies faces")
	bout.dispose()
	crowd.free()
	athlete.queue_free()
	await process_frame
	print("NPC face regression: ",seen.size()," sculpts, ",beards.size()," beard styles, ",eye_colors.size()," iris colors; failures=",failures)
	quit(0 if failures==0 else 1)
