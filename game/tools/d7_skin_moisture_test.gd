extends SceneTree
## Verify the production D7 material, real licensed atlas and gameplay physiology.
## Headless binding/map witnesses are not native rendered pixels.
const Athlete=preload("res://athlete.gd")
const D7=preload("res://tools/d7_render_contract.gd")
const SkinShader=preload("res://assets/cz_d7/d7_skin.gdshader")
const Profiles=preload("res://anatomical_physique.gd")
const Mask=preload("res://assets/cz_d7/D7_venous_mask.png")
const Cosmetics=preload("res://cosmetic_catalog.gd")
var checks:=0
var failures:=0
func _initialize()->void:call_deferred("run")
func ck(ok:bool,why:String)->void:
	checks+=1
	if not ok:
		failures+=1
		if failures<20:push_error(why)
func near(a:float,b:float)->bool:return absf(a-b)<0.00001
func stage(model,material:ShaderMaterial,pump:Array,wet:float)->void:
	model.set_physiology(pump,wet)
	ck(near(float(material.get_shader_parameter("pump")),float(Profiles.clean_pump(pump).max())),"Canonical pump reaches actual D7 skin")
	ck(near(float(material.get_shader_parameter("sweat")),clampf(wet,0.,1.)),"Canonical sweat independently reaches actual D7 skin")
func at_uv(image:Image,uv:Vector2)->Color:
	return image.get_pixel(clampi(int(uv.x*image.get_width()),0,image.get_width()-1),clampi(int(uv.y*image.get_height()),0,image.get_height()-1))
func run()->void:
	var a:=Athlete.new();var b:=Athlete.new();root.add_child(a);root.add_child(b)
	var g:Array=[.65,.65,.65,.65,.65,.65];a.walk(0.,0.,g);b.walk(0.,0.,g)
	var ma=a.anatomical_model;var mb=b.anatomical_model
	var shape:MeshInstance3D=D7.skin(ma);var peer_shape:MeshInstance3D=D7.skin(mb)
	var original:StandardMaterial3D=shape.mesh.surface_get_material(0)
	var actual:ShaderMaterial=shape.get_active_material(0);var other:ShaderMaterial=peer_shape.get_active_material(0)
	ck(actual!=null and other!=null and actual.shader==SkinShader and other.shader==SkinShader and actual!=other,"Independent actual shader instances on shared licensed D7 geometry")
	ck(shape.mesh==peer_shape.mesh and actual.get_shader_parameter("skin_albedo_map")==original.albedo_texture and actual.get_shader_parameter("skin_roughness_map")==original.roughness_texture and actual.get_shader_parameter("skin_normal_map")==original.normal_texture,"Actual source atlas bound without replacing licensed maps")
	ck(actual.get_shader_parameter("vein_mask")==Mask and int(actual.get_shader_parameter("roughness_channel"))==1 and near(float(actual.get_shader_parameter("roughness_factor")),1.),"Packed roughness is original green channel, factor one; existing UV mask retained")
	ck(near(float(actual.get_shader_parameter("normal_strength")),original.normal_scale),"Original normal strength retained")
	var arr:Array=shape.mesh.surface_get_arrays(0);var uv:PackedVector2Array=arr[Mesh.ARRAY_TEX_UV];var idx:PackedInt32Array=arr[Mesh.ARRAY_INDEX]
	var before:Array=[shape.mesh,shape.skin,hash(arr),hash(shape.mesh.surface_get_blend_shape_arrays(0)),ma.rig.get_bone_count(),shape.mesh.get_blend_shape_count()]
	var atlas:=original.roughness_texture.get_image();var mask_img:=Mask.get_image();var hashes:=[hash(atlas.get_data()),hash(mask_img.get_data())]
	ck(atlas.get_size()==Vector2i(1024,1024) and mask_img.get_size()==Vector2i(2048,2048),"Original source resolution and derived mask intact")
	# Numeric contract samples actual indexed source triangle UVs, not arbitrary atlas padding.
	# CPU sampling mirrors the new shader scalar only; the external EGL witness
	# executes the fragment source and compares rendered pixels independently.
	var moist:=0;var dry:=0;var garment:=0;var largest:=0.;var dry_sum:=0.;var wet_sum:=0.
	for i in range(0,idx.size(),3*5):
		var pos:Vector2=(uv[idx[i]]+uv[idx[i+1]]+uv[idx[i+2]])/3.
		var authored:=at_uv(atlas,pos).g;var mask:=at_uv(mask_img,pos)
		var dry_value:=clampf(authored,.18,1.)
		var wet_value:=clampf(authored-.09*mask.g,.18,1.)
		if mask.g>.20 and mask.b<.01:
			moist+=1;largest=maxf(largest,dry_value-wet_value);dry_sum+=dry_value;wet_sum+=wet_value
		if mask.g<.001:
			dry+=1;ck(near(dry_value,wet_value),"No mask response means no wet roughness change")
		if mask.b>.999:
			garment+=1;ck(near(lerpf(dry_value,.82,mask.b),lerpf(wet_value,.82,mask.b)) and near(lerpf(dry_value,.64,mask.b),lerpf(wet_value,.64,mask.b)),"Fully covered cloth roughness independent of skin physiology")
	ck(moist>500 and dry>100 and garment>100 and largest>.07 and largest<=.09001 and wet_sum<dry_sum,"Real atlas has dry, responsive, cloth and nontrivial bounded wet samples")
	# Catch accidental reconnection of blood flow to roughness in headless CI;
	# Godot's dummy renderer cannot test fragment output.
	var code:=SkinShader.code
	ck(code.contains("float moisture = clamp(sweat,0.0,1.0) * mask.g;") and code.contains("ROUGHNESS = clamp(rough_data*roughness_factor - moisture*.09, .18, 1.0);") and not code.contains("- flow*.04"),"Shader directly separates canonical surface moisture from subsurface pump")
	ck(code.contains("flow*.60") and code.contains("ROUGHNESS=mix(ROUGHNESS,pants_pattern==4?.64:.82,garment);") and code.contains("NORMAL_MAP_DEPTH = normal_strength"),"Existing complexion, cloth roughness and normal-map path retained")
	var none:=Profiles.zero6();var loaded:=[0.,0.,0.,.85,0.,0.]
	stage(ma,actual,none,0.);stage(ma,actual,loaded,0.);stage(ma,actual,loaded,.82);stage(ma,actual,none,.82);stage(ma,actual,none,.08);stage(ma,actual,none,0.)
	stage(ma,actual,loaded,1.4);stage(ma,actual,none,-.4)
	for bottom in Cosmetics.LONG_BOTTOMS:
		ma.set_outfit([bottom,0,0,0]);ck(bool(actual.get_shader_parameter("pants")) and int(actual.get_shader_parameter("pants_pattern"))==Cosmetics.BOTTOM_PATTERNS[bottom],"All existing long-bottom masks and patterns remain active")
		stage(ma,actual,loaded,.9)
	ma.set_outfit([0,0,0,0]);ck(not bool(actual.get_shader_parameter("pants")),"Shorts restore original bare skin branch")
	for level in [0,1,2,3]:
		ma.apply_skin_quality(level,true);ck(int(actual.get_shader_parameter("detail_level"))==level,"All detail levels retain D7 shader and canonical quality")
	ck(near(float(other.get_shader_parameter("sweat")),0.) and near(float(other.get_shader_parameter("pump")),0.),"Wet player never contaminates another actor's material")
	ck([shape.mesh,shape.skin,hash(shape.mesh.surface_get_arrays(0)),hash(shape.mesh.surface_get_blend_shape_arrays(0)),ma.rig.get_bone_count(),shape.mesh.get_blend_shape_count()]==before and [hash(atlas.get_data()),hash(mask_img.get_data())]==hashes,"Source topology, skeleton, shape channels and atlas bytes unchanged by material exercise")
	print("D7 moisture: ",checks," checks; failures=",failures,"; atlas UV samples responsive/dry/cloth=",moist,"/",dry,"/",garment,"; max bounded moisture reduction=",largest,"; mean responsive dry/wet=",dry_sum/maxi(1,moist),"/",wet_sum/maxi(1,moist))
	a.queue_free();b.queue_free();await process_frame;quit(1 if failures>0 else 0)
