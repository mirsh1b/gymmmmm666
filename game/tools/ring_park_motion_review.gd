extends SceneTree
# Real native yard, single actor, both limbs, held tools, ring hardware and
# original daylight. Controlled phase traversal, not a scored career/replay.
const Athlete=preload("res://athlete.gd")
const Yard=preload("res://yard.gd")
const C=preload("res://body_composition.gd")
const Layout=preload("res://station_layout.gd")
const Names:=["Подтягивания","Подтягивания +25 кг","Строгий выход","Выход с махом","Отжимания","Упор"]
var a;var yard;var camera:Camera3D;var label:Label
var at:=Layout.center(18);var dir:=OS.get_environment("RING_OUT");var mass:=OS.get_environment("RING_BODY").to_int()
var rows:Array=[];var n:=0;var g:Array=[];var failed:=false
func _initialize()->void:call_deferred("go")
func assert_ok(ok:bool,what:String)->void:
	if not ok:push_error(what);failed=true
func go()->void:
	if RenderingServer.get_rendering_device()==null or RenderingServer.get_current_rendering_method()!="forward_plus":push_error("Native Forward+ required");quit(2);return
	root.size=Vector2i(640,448);root.scaling_3d_scale=1.;root.msaa_3d=Viewport.MSAA_DISABLED
	DirAccess.make_dir_recursive_absolute(dir.path_join("frames"));DirAccess.make_dir_recursive_absolute(dir.path_join("stills"))
	yard=Yard.new();root.add_child(yard);yard.set_process(false);yard.set_process_unhandled_input(false);yard.update_free_weight_racks([18])
	a=Athlete.new();root.add_child(a);a.position=at;a.set_height_cm(178)
	var slot:int={50:0,100:6,130:8}.get(mass,-1);assert_ok(slot>=0,"Unknown target weight")
	var growth:float=C.preview_growth(slot);g=[growth,growth,growth,growth,growth,growth]
	a.anatomical_model.set_physique(C.preview_profile(slot,3,178),g);a.anatomical_model.apply_skin_quality(2,true);a.anatomical_model.set_geometry_level(0)
	assert_ok(is_equal_approx(C.Balance.body_mass(g),mass),"Mass mismatch")
	camera=Camera3D.new();root.add_child(camera);camera.fov=46.;camera.current=true
	var layer:=CanvasLayer.new();root.add_child(layer);var panel:=ColorRect.new();panel.color=Color(0,0,0,.69);panel.size=Vector2(640,28);layer.add_child(panel)
	label=Label.new();label.position=Vector2(9,1);label.add_theme_font_size_override("font_size",17);panel.add_child(label)
	for k in 6:await process_frame
	for ex in range(28,34):
		for strong:int in 2:
			a.walk(0.,0.,g);var ratio:=.92 if strong==0 else 1.85
			var rep:=2.0 if strong==0 else 1.50
			var form:=.80 if strong==0 else .97;var load:=25. if ex==29 else 0.
			var focus:=at+Vector3(0,1.90,0)
			camera.position=focus+(Vector3(.32,.68,3.83) if strong==0 else Vector3(2.40,.48,-2.86));camera.look_at(focus);camera.make_current()
			var ticks:=int(ceil((rep+.75)*12.))
			var start_n:=n
			for i in ticks+1:
				var p:=0.;var contact:=0.
				for sub in 5:
					var time:=clampf((i*5+sub)/60.,0.,rep+.75)
					var rp:=clampf((time-.375)/rep,0.,1.)
					contact=smoothstep(0.,.375,time)*(1.-smoothstep(rep+.375,rep+.75,time))
					p=.5-.5*cos(TAU*rp)
					if ex==33:p=rp
					var sway:=.15*sin(rp*TAU) if strong==0 else .036*sin(rp*TAU)
					a.pose(ex,p,sway,form,load,g,0,false,contact,1./60.,ex,ratio)
				label.text="%s  ·  %d кг  ·  %s"%[Names[ex-28],mass,"сзади / сила 0,92" if strong==0 else "¾ / сила 1,85"]
				await process_frame;await RenderingServer.frame_post_draw
				var img:Image=root.get_texture().get_image();assert_ok(img!=null and not img.is_empty(),"Missing actual native frame")
				if img==null:quit(3);return
				img.convert(Image.FORMAT_RGB8);assert_ok(img.save_jpg(dir.path_join("frames/%05d.jpg"%n),.90)==OK,"Native frame save")
				if i in [5,roundi(ticks*.34),roundi(ticks*.50)]:
					assert_ok(img.save_png(dir.path_join("stills/%02d_%d_%03d.png"%[ex,strong,i]))==OK,"Native PNG save")
				n+=1
			rows.append({"exercise":ex,"body_kg":mass,"actual_fat":a.anatomical_model.physique.fat,"load_kg":load,"ratio":ratio,"form":form,"first":start_n,"last":n-1,"view":"rear_high" if strong==0 else "front_35"})
		print("Recorded yard exercise ",ex,"; native frame count ",n)
	var report={"sha":OS.get_environment("RING_SHA"),"height_cm":178,"real_game_yard":true,"capture_fps":12,"sim_hz":60,"phases":"controlled entry, rep, return and exit; unscored","renderer":RenderingServer.get_current_rendering_method(),"driver":RenderingServer.get_current_rendering_driver_name(),"gpu":RenderingServer.get_video_adapter_name(),"steps":rows,"frames":n}
	var f:=FileAccess.open(dir.path_join("motion.json"),FileAccess.WRITE);f.store_string(JSON.stringify(report,"  "))
	print("RING FIELD DEVICE ",report.renderer,"/",report.driver,"/",report.gpu,"; ",n," native images")
	quit(1 if failed or rows.size()!=12 else 0)
