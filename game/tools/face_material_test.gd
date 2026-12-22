extends SceneTree
# Acceptance here is for correct channel/region binding, not image quality.
# The separate native Forward+ review still compares actual game portraits.
const Model=preload("res://body_model.gd")
const Face=preload("res://head_accessories.gd")
var failures:=0
func check(ok:bool,reason:String)->void:
	if not ok:
		failures+=1
		push_error(reason)
func at(im:Image,x:float,y:float)->Color:
	return im.get_pixel(clampi(int((.5+x/.184)*im.get_width()),0,im.get_width()-1),clampi(int((1.768-y)/.23*im.get_height()),0,im.get_height()-1))
func average(im:Image,x:float,y:float)->Color:
	var sum:=Color(0,0,0,0)
	for i in range(-2,3):
		for j in range(-2,3):
			sum+=at(im,x+i*.00048,y+j*.00048)
	return sum/25.
func _initialize()->void:call_deferred("run")
func run()->void:
	var mat:=ShaderMaterial.new()
	mat.shader=preload("res://assets/body/athlete_skin.gdshader")
	Model.bind_skin_maps(mat)
	var maps: Array=[]
	for shader_name in ["face_pigment_ao","face_slope_rough"]:
		var tex:=mat.get_shader_parameter(shader_name) as Texture2D
		check(is_instance_valid(tex),"Portrait sampler "+shader_name+" missing")
		if not is_instance_valid(tex): quit(1);return
		var im:=tex.get_image()
		check(im.get_size()==Vector2i(448,560) and im.has_mipmaps(),"Real portrait data and mip chain required")
		if im.get_size()!=Vector2i(448,560):quit(1);return
		maps.append(im)
	var source_atlas:=mat.get_shader_parameter("face_source_pigment") as Texture2D
	check(is_instance_valid(source_atlas) and source_atlas.get_size()==Vector2(1152,560),"Source-UV head pigment reaches the actual shader, not a fallback")
	var pigment:Image=maps[0]
	var surface:Image=maps[1]
	var lip:=average(pigment,.008,1.596);var fore:=average(pigment,.020,1.717)
	check(lip.g/lip.r<fore.g/fore.r-.10,"Vermilion registered to actual lip, not a second universal skin tone")
	# Follow the curved contact line: its centre rises and the outer parts
	# fall. Never assume every lip column opens at precisely the same Y.
	for x in [.001,.010,.018]:
		var cavity:=1.
		for sample_y in [1.597,1.598,1.599,1.600,1.601]: cavity=minf(cavity,at(pigment,x,sample_y).a)
		check(cavity<fore.a-.20,"Oral contact cavity across the actual curved lip opening")
	check(average(surface,.007,1.644).b<average(surface,.057,1.644).b-.06,"Nasal and cheek roughness are independent")
	var dark:=0;var clear:=0;var slopes:=0
	for i in range(-70,71,2):
		for j in range(1550,1636,2):
			var px:=at(surface,i*.001,j*.001)
			if px.a>.35:dark+=1
			if px.a<.08:clear+=1
			if absf(px.r-.5)+absf(px.g-.5)>.033:slopes+=1
	check(dark>100 and clear>150,"Sparse follicles and inter-strand skin survive import")
	check(slopes>300,"Submillimetre slopes survive data import")
	var second:=ShaderMaterial.new();second.shader=mat.shader;Model.bind_skin_maps(second)
	check(second.get_shader_parameter("face_slope_rough")==mat.get_shader_parameter("face_slope_rough"),"All identities must share GPU atlas allocation")
	var low:=ShaderMaterial.new();low.shader=mat.shader;Model.bind_portrait_maps(low)
	check(low.get_shader_parameter("face_source_pigment")==source_atlas and low.get_shader_parameter("face_pigment_ao")==mat.get_shader_parameter("face_pigment_ao"),"Low still has real eye/lip/skin pigment, without body texture setup")
	var head:=Face.new();root.add_child(head)
	var interior:=head.get_node_or_null("FaceInteriors") as MeshInstance3D
	check(interior!=null and interior.mesh.get_surface_count()==1 and interior.mesh.get_aabb().size.y>.065,"All socket backings share a draw, rig and complexion")
	var optic:=head.eye_material.get_shader_parameter("eye_optics") as Texture2D
	check(optic!=null and optic.get_width()==320,"Original iris/sclera data bound to living eyes")
	var groom:=head.brow_material.get_shader_parameter("groom_field") as Texture2D
	check(groom!=null and groom.get_width()==384 and groom==head.hair_material.get_shader_parameter("groom_field"),"No painted fallback, both actual eyebrow masks and scalp share the groom")
	for style in range(11):
		head.set_hairstyle(style)
		check(head.hair.visible==(style!=0),"No geometry for bald identities")
		if style>0:check(head.hair.mesh!=null and head.hair.mesh.get_surface_count()==1,"Feathering preserves single draw per style")
	for id in 30:
		head.set_face_identity(id)
		for brow in head.brows:
			var a=brow.mesh.surface_get_arrays(0)
			check(a[Mesh.ARRAY_TEX_UV]!=null and a[Mesh.ARRAY_TEX_UV].size()==a[Mesh.ARRAY_VERTEX].size(),"Brow fibre UVs for both sides on every identity")
	head.performance.weights=Vector4(.8,.7,0.,0.);head.apply_performance()
	for i in head.brows.size():
		var fit:Vector3=head.brows[i].position-head.brow_centers[i]
		check(fit.z<-.002 and fit.z>-.0045,"Effort follows convex orbital depth without detaching")
	head.performance.weights=Vector4.ZERO;head.apply_performance()
	for i in head.brows.size():check(head.brows[i].position.is_equal_approx(head.brow_centers[i]),"Neutral resets exact fitted anchor")
	head.queue_free();await process_frame
	print("Portrait materials: native imported maps, registered regions, channels, shared sampling, 10 hair styles and 30 brow pairs. failures=",failures)
	quit(0 if failures==0 else 1)
