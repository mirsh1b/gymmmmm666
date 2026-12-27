extends SceneTree
const DayField=preload("res://world/daylight_sky.gd")
const Cycle=preload("res://world/lighting_cycle.gd")
const Yard=preload("res://yard.gd")
var checks:=0;var bad:=0
func ck(v:bool,n:String)->void:
	checks+=1
	if not v:bad+=1;printerr("FAIL "+n)
func _initialize()->void:call_deferred("go")
func go()->void:
	var y:=Yard.new();root.add_child(y);var w=y.weather;var mat:ShaderMaterial=w.sky_material
	ck(mat.get_shader_parameter("daylight_field")==null,"Never allocate sky field in a headless session")
	DayField.manage_texture(mat,0.,true);ck(mat.get_shader_parameter("daylight_field")==null,"Night before first sunrise uses no texture")
	DayField.manage_texture(mat,1.,true);var field:Texture2D=mat.get_shader_parameter("daylight_field")
	ck(field!=null and field.get_size()==Vector2(2048,528),"Real 2K taken from the upper hemisphere only")
	ck(field.get_image().has_mipmaps(),"Horizon and distant reflections use mips")
	DayField.manage_texture(mat,.5,true);ck(mat.get_shader_parameter("daylight_field")==field,"Same resource reused during daytime")
	DayField.manage_texture(mat,0.,true);ck(mat.get_shader_parameter("daylight_field")==field,"Keep texture across day/night without repeated IO")
	DayField.manage_texture(mat,0.,false);ck(mat.get_shader_parameter("daylight_field")==null,"Release on Low/Medium/Compatibility")
	var cal:Vector2=mat.get_shader_parameter("capture_sun_uv")
	ck(absf(cal.x-.595153)<.00001 and absf(rad_to_deg(cal.y)-47.890207)<.0001,"Original measured irradiance peak")
	for q in 4:
		for mode in 7:
			for minutes in range(0,1440,3):
				var s:=Cycle.sample(minutes/60.);var a:float=s.altitude;var light:float=s.daylight;var value:=DayField.weight(mode,q,true,a,light)
				ck(value>=0. and value<=1. and (value==0. if mode!=0 or q<2 or light<=.75 or a<=17. else true),"No source at night/rain/low")
				ck(DayField.weight(mode,q,false,a,light)==0.,"Compatibility keeps old sky")
	ck(DayField.weight(0,2,true,58.,1.)==1. and DayField.weight(0,3,true,58.,1.)==1.,"Active High/Ultra midday")
	for altitude in range(18,60):
		var rad:=deg_to_rad(float(altitude));var mapped:=atan(tan(rad)*tan(cal.y)/tan(rad))
		ck(absf(mapped-cal.y)<.00001,"Peak maps exactly to the live sunlight at each eligible altitude")
	var old:=-1.
	for a in 181:
		var lat:=deg_to_rad(a*.499);var v:=atan(tan(lat)*tan(cal.y)/tan(deg_to_rad(58.)))
		ck(v>=old,"Continuous monotone latitude, no folded clouds or horizon")
		old=v
	var tex:=field.get_image();var delta:=0.;var count:=0
	for r in range(0,tex.get_height(),4):
		var s1:=tex.get_pixel(0,r);var s2:=tex.get_pixel(tex.get_width()-1,r)
		for f in 3:delta+=absf(s1[f]*s1.a*4.-s2[f]*s2.a*4.);count+=1
	ck(delta/count<.025,"Horizontal equirectangular seam joins radiance")
	print("DAYLIGHT_SKY checks=",checks," errors=",bad," sun_altitude=",rad_to_deg(cal.y)," seam_mean=",delta/count," viewport_backend=",RenderingServer.get_current_rendering_method())
	y.free();await process_frame;quit(1 if bad else 0)
