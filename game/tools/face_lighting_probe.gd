extends RefCounted
# Optional isolation on the same posed mesh and light. These images are never
# presented as a beauty comparison. Do not mount any diagnostics in gameplay.
func run(review, model, head)->void:
	var original:ShaderMaterial=model.material_slots[0]
	var src:String=original.shader.code
	var end:=src.rfind("}")
	var scatter:="SSS_STRENGTH=0.;SSS_TRANSMITTANCE_COLOR=vec4(ALBEDO,0.);SSS_TRANSMITTANCE_BOOST=0.;"
	var nodes:Dictionary={
		"no_scatter":scatter,
		"no_specular":"SPECULAR=0.;CLEARCOAT=0.;ROUGHNESS=1.;",
		"no_surface_normal":"NORMAL=n;",
		"albedo_unlit":"EMISSION=ALBEDO;ALBEDO=vec3(0.);SPECULAR=0.;CLEARCOAT=0.;"+scatter,
		"fixed_skin":"ALBEDO=vec3(.30,.155,.091);ROUGHNESS=.75;SPECULAR=.2;CLEARCOAT=0.;NORMAL=n;"+scatter,
		"normal":"EMISSION=n*.5+vec3(.5);ALBEDO=vec3(0.);SPECULAR=0.;CLEARCOAT=0.;"+scatter,
	}
	for tag:String in nodes:
		var s:=Shader.new();s.code=src.substr(0,end)+nodes[tag]+"\n}"
		var m:=ShaderMaterial.new();m.shader=s
		for u:Dictionary in original.shader.get_shader_uniform_list():
			var prop=original.get_shader_parameter(u.name)
			if prop!=null:m.set_shader_parameter(u.name,prop)
		model.body.set_surface_override_material(0,m)
		await review.shot(tag)
	model.body.set_surface_override_material(0,original)
	var old:bool=review.key.shadow_enabled;review.key.shadow_enabled=false
	await review.shot("no_directional_shadow");review.key.shadow_enabled=old
	head.hide();await review.shot("only_body");head.show()
	model.body.hide();await review.shot("only_accessories");model.body.show()
	var plain:=StandardMaterial3D.new();plain.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	plain.albedo_color=Color("#b28370");model.body.set_surface_override_material(0,plain)
	await review.shot("flat_body")
	model.body.set_surface_override_material(0,original)
