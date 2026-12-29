extends SceneTree
const Yard=preload("res://yard.gd")
const District=preload("res://district_map.gd")
var total:=0;var bad:=0
func ck(result:bool,label:String)->void:
	total+=1
	if not result:bad+=1;printerr("FAIL "+label)
func _initialize()->void:call_deferred("go")
func go()->void:
	var y:=Yard.new();root.add_child(y);var p=y.park;var w=y.weather;var deck:ShaderMaterial;var n:=0
	for mat in w.surfaces:
		if int(mat.get_shader_parameter("surface_kind"))==1:deck=mat;n+=1
		else:ck(mat.get_shader_parameter("track_pigment")==null and mat.get_shader_parameter("track_surface")==null,"Do not override other surface bindings")
	ck(n==1 and deck!=null,"One actual outdoor pad")
	var tex:Texture2D=deck.get_shader_parameter("track_pigment");var pack:Texture2D=deck.get_shader_parameter("track_surface")
	ck(tex!=null and pack!=null and tex.get_width()==1024 and pack.get_height()==1024,"Native texture sources at the published 0.75m repeat")
	var c:=tex.get_image();var d:=pack.get_image()
	ck(c.has_mipmaps() and d.has_mipmaps(),"Shimmer-safe pigment and normals/roughness")
	var pigment:=Vector3.ZERO;var rough:=0.;var slopes:=Vector2.ZERO;var samples:=0
	for i in range(13,1024,44):
		for j in range(7,1024,43):
			var color:=c.get_pixel(i,j);var packed:=d.get_pixel(i,j)
			pigment+=Vector3(color.r,color.g,color.b);slopes+=Vector2(absf(packed.r-.5),absf(packed.g-.5));rough+=packed.b;samples+=1
	pigment/=samples;slopes/=samples;rough/=samples
	ck(pigment.x>.13 and pigment.x<.20 and pigment.y>.13 and pigment.y<.21 and pigment.z>.15 and pigment.z<.24,"Original neutral charcoal crumb-rubber data (not artificially greyed red pigment)")
	ck(rough>.50 and rough<.69 and slopes.x>.036 and slopes.y>.036,"Rough outdoor granulate has directional relief in both axes")
	var size:Vector2=deck.get_shader_parameter("pavement_size")
	ck(size.distance_to(District.COURT.size)<.001 and absf(size.x*size.y-489.6)<.01,"Unchanged physical 32x15.3m pad")
	for yy in 15:
		for xx in 32:
			var v:=District.COURT.position+Vector2(xx+.5,yy+.5)
			ck(p.surface_at(Vector3(v.x,0,v.y))=="rubber","Original walking and sound classification for every full 1m tile")
	for q in 4:
		w.set_quality(q)
		for mode in 7:
			w.set_weather(mode)
			ck(deck.get_shader_parameter("detail")==[0.,.45,1.,1.][q],"Low/Medium fallback, original higher level settings")
			ck(int(deck.get_shader_parameter("weather"))==mode,"All seven preexisting weather modes reach the same mat")
			ck(is_equal_approx(float(deck.get_shader_parameter("wetness")),w.climate.wetness),"Retains gradual atmospheric wetness")
	ck(p.obstacles.size()==117 and p.camera_solids.size()==30 and p.lamp_positions.size()==29,"No geometry or navigation changes")
	print("COURT_EPDM checks=",total," errors=",bad," footprint_m=",size," binding_count=",n," samples=",samples," source_srgb_mean=",pigment," roughness_mean=",rough," normal_abs=",slopes)
	y.free();await process_frame;quit(1 if bad else 0)
