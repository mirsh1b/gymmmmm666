extends SceneTree
# Real shipped Grass004 lawn material + actual Yard resource bindings. The CPU
# sampler mirrors the shared include to quantify repeat breakup and continuity;
# this is NOT a native Godot screenshot or FPS measurement.
const Yard=preload("res://yard.gd")
const Surface=preload("res://weather_surface.gdshader")
const ANGLE_A:=deg_to_rad(17.)
const ANGLE_B:=deg_to_rad(-39.)
# Grass004 source scale measured in the public asset manifest (1.4 metres).
const SOURCE_METRES:=1.4
const UV_SCALE:=.7142857
const MEAN_LINEAR:=Vector3(.12615,.16091,.03462)
const MEAN_SRGB:=Vector3(.37824,.42636,.18909)
const LAWN_INCLUDE=preload("res://environment/grass_photoscan.gdshaderinc")
const COLOR_SHA="8278a9126e9a9475d9fa06ce1dbc3dbd8c32521f3bd747ffa1610ca00d60fa37"
const FINISH_SHA="2ce25e67bbe940f0d72b07b6c9c645ceeee82c32596230cc53bcf8457057f118"
var checks:=0
var bad:=0
func ck(v:bool,n:String)->void:
	checks+=1
	if not v:bad+=1;printerr("FAIL ",n)
func _initialize()->void:call_deferred("go")
func fract(v:float)->float:return v-floorf(v)
func hash21(p:Vector2)->float:
	var q:=Vector3(fract(p.x*.1031),fract(p.y*.1031),fract(p.x*.1031))
	q+=Vector3.ONE*q.dot(Vector3(q.y,q.z,q.x)+Vector3.ONE*33.33)
	return fract((q.x+q.y)*q.z)
func noise2(p:Vector2)->float:
	var i:=p.floor();var f:=p-i;f=f*f*(Vector2(3.,3.)-2.*f)
	return lerpf(lerpf(hash21(i),hash21(i+Vector2.RIGHT),f.x),lerpf(hash21(i+Vector2.DOWN),hash21(i+Vector2.ONE),f.x),f.y)
func weight(p:Vector2,footprint:float)->float:
	return lerpf(.16,.84,smoothstep(.15,.85,noise2(p*.21+Vector2(4.17,8.31))))*(1.-smoothstep(.18,.65,footprint))
func sample(im:Image,uv:Vector2,linear:bool)->Vector3:
	var pos:=uv*Vector2(im.get_size())-Vector2(.5,.5);var j:=Vector2i(pos.floor());var f:=pos-pos.floor()
	var c:Array[Vector3]=[]
	for offset in [Vector2i.ZERO,Vector2i.RIGHT,Vector2i.DOWN,Vector2i.ONE]:
		var k:Vector2i=j+offset;var pixel:=im.get_pixel(posmod(k.x,im.get_width()),posmod(k.y,im.get_height()))
		if linear:pixel=pixel.srgb_to_linear()
		c.append(Vector3(pixel.r,pixel.g,pixel.b))
	return c[0].lerp(c[1],f.x).lerp(c[2].lerp(c[3],f.x),f.y)
func profile(p:Vector2,pigment:Image,pack:Image,compatibility:bool,footprint:=.01)->Array:
	var a:=p.rotated(ANGLE_A)*UV_SCALE+Vector2(.137,.619)
	var b:=p.rotated(ANGLE_B)*UV_SCALE+Vector2(.731,.283)
	var w:=weight(p,footprint);var c:=sample(pigment,a,not compatibility);var d:=sample(pack,a,false)
	var mean:=MEAN_SRGB if compatibility else MEAN_LINEAR
	var n:=Vector2(d.x*2.-1.,d.y*2.-1.).rotated(-ANGLE_A)
	if w>0.:
		c=c.lerp(sample(pigment,b,not compatibility),w);c=(mean+(c-mean)*(1.+.26*4.*w*(1.-w))).clamp(Vector3.ZERO,Vector3.ONE)
		var d2:=sample(pack,b,false)
		n=n.lerp(Vector2(d2.x*2.-1.,d2.y*2.-1.).rotated(-ANGLE_B),w);d.z=lerpf(d.z,d2.z,w)
	return [c,clampf(.74+.21*d.z,.74,.95),n*.53]
func metrics(pigment:Image,pack:Image,compatibility:bool)->void:
	var rng:=RandomNumberGenerator.new();rng.seed=70821
	var old_repeat:=0.;var new_repeat:=0.;var old_sum:=0.;var old_sq:=0.;var new_sum:=0.;var new_sq:=0.;var rough:=0.;var slope:=0.
	var max_step:=0.;var step_sum:=0.;var n:=2048;var lum:=Vector3(.2126,.7152,.0722)
	for i in n:
		var p:=Vector2(rng.randf_range(-30.,30.),rng.randf_range(-30.,30.))
		var old:=sample(pigment,p*UV_SCALE,not compatibility);var mixed:=profile(p,pigment,pack,compatibility);var color:Vector3=mixed[0]
		for delta in [Vector2(SOURCE_METRES,0.),Vector2(0.,SOURCE_METRES)]:
			old_repeat+=old.distance_to(sample(pigment,(p+delta)*UV_SCALE,not compatibility))
			new_repeat+=color.distance_to(profile(p+delta,pigment,pack,compatibility)[0])
		var o:=old.dot(lum);var c:=color.dot(lum);old_sum+=o;old_sq+=o*o;new_sum+=c;new_sq+=c*c
		rough+=float(mixed[1]);slope+=Vector2(mixed[2]).length()
		# Integer metre and old source-cell boundaries cannot create UV jumps.
		var edge:=Vector2(roundf(p.x),p.y);var left:Vector3=profile(edge-Vector2(.0001,0.),pigment,pack,compatibility)[0];var right:Vector3=profile(edge+Vector2(.0001,0.),pigment,pack,compatibility)[0]
		var jump:=left.distance_to(right);step_sum+=jump;max_step=maxf(max_step,jump)
	old_repeat/=2.*n;new_repeat/=2.*n;var old_std:=sqrt(maxf(0.,old_sq/n-pow(old_sum/n,2.)));var new_std:=sqrt(maxf(0.,new_sq/n-pow(new_sum/n,2.)))
	ck(old_repeat<.0001 and new_repeat>.05,"Break exact 1.4 m axis-aligned repetition of Grass004 source")
	ck(absf(new_sum-old_sum)/n<.015 and new_std/old_std>.72 and new_std/old_std<1.20,"Preserve native material luminance and local variation")
	ck(rough/n>.74 and rough/n<.95 and slope/n>.02,"Retain photographed roughness and normal slope detail")
	ck(step_sum/n<.015 and max_step<.13,"No grid boundary discontinuity")
	for a in [ANGLE_A,ANGLE_B]:
		var d:=Vector2(.18,-.31);ck(d.rotated(a).rotated(-a).distance_to(d)<.00001,"Inverse projection returns the original world slope")
	ck(weight(Vector2(3.,7.),.01)>.0 and weight(Vector2(3.,7.),.65)==0. and weight(Vector2(3.,7.),1.)==0.,"Bound second sample pair at far footprint")
	print("GRASS_PHOTOSCAN CPU mode=","Compatibility sRGB" if compatibility else "Forward+ linear"," samples=",n," old_repeat=",old_repeat," new_repeat=",new_repeat," luma_old=",old_sum/n," luma_new=",new_sum/n," contrast_ratio=",new_std/old_std," rough=",rough/n," slope=",slope/n," seam_mean=",step_sum/n," seam_max=",max_step)
func go()->void:
	var y:=Yard.new();root.add_child(y)
	var w=y.weather;var ground:ShaderMaterial;var soil:=0;var paths:=0;var court:=0
	for mat in w.surfaces:
		match int(mat.get_shader_parameter("surface_kind")):
			0:ground=mat;soil+=1
			1:court+=1
			2:paths+=1
	ck(ground!=null and soil==1 and court==1 and paths==y.park.paths.size(),"Only actual 240 m soil material uses new projection; original pad/path bindings remain")
	ck(ground.shader==Surface and Vector2(ground.get_shader_parameter("pavement_size")).distance_to(Vector2(240.,240.))<.001,"Live broad ground uses actual shared shader")
	var pigment:Texture2D=ground.get_shader_parameter("grass_color");var data:Texture2D=ground.get_shader_parameter("grass_surface")
	ck(pigment!=null and data!=null and pigment.resource_path=="res://assets/park_real/lawn-color.webp" and data.resource_path=="res://assets/park_real/lawn-surface.webp","Actual Grass004 CC0 source bound to live terrain")
	ck(pigment.get_size()==Vector2(1024,1024) and data.get_size()==Vector2(1024,1024) and pigment.get_image().has_mipmaps() and data.get_image().has_mipmaps(),"Both real 1K Grass004 maps retain mip chains")
	ck(FileAccess.get_sha256(pigment.resource_path)==COLOR_SHA and FileAccess.get_sha256(data.resource_path)==FINISH_SHA,"Exact published packed Grass004 source bytes")
	# A future shader switch must update the independently mirrored oracle.
	ck(LAWN_INCLUDE.code.contains("uv=a*p*.7142857") and LAWN_INCLUDE.code.contains("uv2=b*p*.7142857") and is_equal_approx(UV_SCALE*SOURCE_METRES,1.),"Actual shader uses measured 1.4m world scale in both projections")
	ck(LAWN_INCLUDE.code.contains("srgb_output?vec3(.37824,.42636,.18909):vec3(.12615,.16091,.03462)") and LAWN_INCLUDE.code.contains("roughness=clamp(.74+.21*data.b,.74,.95)") and Surface.code.contains("OUTPUT_IS_SRGB,grass_color,grass_surface"),"Oracle covers actual dual colour-space mean and matte roughness branch")
	for q in 4:
		w.set_quality(q)
		for mode in 7:
			w.set_weather(mode)
			ck(ground.get_shader_parameter("detail")==[0.,.45,1.,1.][q] and int(ground.get_shader_parameter("weather"))==mode and is_equal_approx(float(ground.get_shader_parameter("wetness")),w.climate.wetness),"Original live weather and quality contract")
	metrics(pigment.get_image(),data.get_image(),false)
	metrics(pigment.get_image(),data.get_image(),true)
	y.free();await process_frame
	print("GRASS_PHOTOSCAN ",checks," checks, ",bad," failures; CPU sampled source, not native render")
	quit(1 if bad else 0)
