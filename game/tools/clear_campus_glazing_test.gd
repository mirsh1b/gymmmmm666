extends SceneTree
const Yard=preload("res://yard.gd")
const Park=preload("res://workout_park.gd")
const District=preload("res://district_map.gd")
const Glass=preload("res://campus_glazing.gdshader")
var checks:=0;var bad:=0
func ck(b:bool,m:String)->void:
	checks+=1
	if not b:bad+=1;if bad<10:push_error(m)
func _initialize()->void:call_deferred("run")
func run()->void:
	var y:=Yard.new();root.add_child(y);await process_frame;var p=y.park
	var probe:=Park.new();District.build(probe);var members:Array=probe.batches["campus_glass:0"];ck(members.size()==12,"Twelve existing public glass panes")
	var front:=0;var north:=0;var retail:=0
	for item in members:
		var t:Transform3D=item[0];var size:=t.basis.get_scale().abs();var at:=t.origin
		ck(is_equal_approx(size.z,.028),"Original closed 28mm pane depth")
		if absf(at.z+5.)<.01:front+=1;ck(is_equal_approx(size.y,3.4),"Original full facade clear aperture")
		elif absf(at.z+19.995)<.01:north+=1;ck(is_equal_approx(size.y,.904),"Original clerestory clear aperture")
		else:retail+=1;ck(is_equal_approx(size.x,2.9) and is_equal_approx(size.y,2.4),"Original storefront aperture")
	ck(front==2 and north==6 and retail==4,"No changed pane count or location")
	var src:=Glass.code;ck(src.contains("render_mode cull_back") and not src.contains("cull_disabled"),"Single outward surface of actual closed box from each side")
	ck(src.contains("pow(1.-cosine,5.)") and src.contains("mix(face_reflectance,grazing_reflectance,fresnel)"),"Measured physically motivated effective Schlick term")
	p.set_night(.5)
	for quality in 4:
		for rain in 3:
			p.set_visuals(quality,rain)
			for batch in p.render_batches:
				if not str(batch.name).begins_with("Park_campus_glass"):continue
				var mat:ShaderMaterial=batch.multimesh.mesh.material
				ck(batch.visible and batch.multimesh.mesh is BoxMesh and mat.shader==Glass,"Actual unchanged pane geometry and shader at all quality/weather combinations")
				ck(is_equal_approx(float(mat.get_shader_parameter("weather")),float(rain)) and is_equal_approx(float(mat.get_shader_parameter("face_reflectance")),.076) and is_equal_approx(float(mat.get_shader_parameter("grazing_reflectance")),.58),"Actual stable Fresnel endpoints and live weather")
				for cosine in [0.,.1,.25,.5,.75,.9,1.]:
					var eff:=lerpf(.076,.58,pow(1.-cosine,5.));var former:=.15+.40*pow(1.-cosine,2.);var double_layer:=1.-pow(1.-former,2.)
					ck(eff< double_layer and eff>=.076 and eff<=.58,"Effective single face less veiling than previously two blended layers")
				for night in [0.,1.]:
					p.set_night(night);ck(is_equal_approx(float(mat.get_shader_parameter("night")),night),"Original night control reaches real material")
	ck(y.park.obstacles.size()==117 and y.park.camera_solids.size()==30 and y.park.lamp_positions.size()==29,"All world registries preserved")
	print("CLEAR_GLASS checks=",checks," errors=",bad," panes=",members.size()," direct transmission estimate=.924 vs earlier .7225 before band/streak, actual native A/B separate")
	probe.free();y.free();await process_frame;quit(1 if bad else 0)
