extends "res://tools/apparatus_field_review.gd"
## Seven real Forward+ exposures, composited losslessly without interpolation. The main sets are driven
## by the production repetition controller; catalog sweeps are labeled as kinematic.
const Timeline=preload("res://tools/character_qa/control_timeline.gd")
const SIZE:=Vector2i(336,300)
var films:=0
var frame_count:=0
var output:=""
func _apply_sculpt_preview()->void:pass # Production muscle shading; no sculpt-preview multiplier.
func _renderer_supported(method:String)->bool:return method=="forward_plus" and DisplayServer.get_name()!="headless"
func _report_summary()->void:
	print("FORWARD_FILM films=",films," frames=",frame_count," render=",RenderingServer.get_current_rendering_method()," adapter=",RenderingServer.get_video_adapter_name()," failures=",failures)
func _render_weight_sheets()->void:
	output=OS.get_environment("DVOR_MODEL_CAPTURE_DIR");DirAccess.make_dir_recursive_absolute(output)
	var part:=OS.get_environment("DVOR_FILM_GROUP")
	root.size=SIZE
	(header_label.get_parent() as ColorRect).size=Vector2(SIZE.x,25)
	header_label.position.y=0.;header_label.size=Vector2(SIZE.x-12,24);header_label.add_theme_font_size_override("font_size",12)
	var dossier:Array=[]
	# slug, ID, variation, grip, kg, starting fatigue, camera. Inputs go through the real exercise solver.
	if part=="pull":
		dossier=[["pull",0,0,0,0.,0.,0],["pull-shoulder",0,0,0,0.,0.,1],["pull-wide",0,0,1,0.,0.,0],["pull-narrow",0,1,0,0.,0.,0],["pull-supinated",0,0,2,0.,0.,0],["pull-loaded",0,0,0,15.,0.,0],["pull-tired",0,0,0,15.,89.,0],["pull-incomplete",0,0,0,35.,99.,0],["hang",9,0,0,0.,0.,0],["muscle-up",2,0,0,0.,0.,0]]
	elif part=="push":
		dossier=[["push",1,0,0,0.,0.,0],["push-upper",1,0,0,0.,0.,1],["push-toes",1,0,0,0.,0.,2],["push-diamond",1,1,0,0.,0.,0],["push-wide",1,2,0,0.,0.,0],["push-clap",1,3,0,0.,0.,0],["push-clap-upper",1,3,0,0.,0.,1],["push-tired",1,0,0,0.,88.,0]]
	elif part=="dip":
		dossier=[["dip",5,0,0,0.,0.,0],["dip-upper",5,0,0,0.,0.,1],["dip-chest",5,1,0,0.,0.,0],["dip-triceps",5,2,0,0.,0.,0],["dip-loaded",5,0,0,15.,0.,0],["dip-Lsit",5,3,0,0.,0.,0],["dip-support",5,4,0,0.,0.,0],["front-lever",4,0,0,0.,0.,0],["back-lever",4,1,0,0.,0.,0]]
	else:
		var first:=0 if part=="skills-a" else 17
		for ex in range(first,first+17):dossier.append(["catalog-%02d"%ex,ex,0,0,60. if ex in [6,22] else (12. if ex in [23,24,25,26,27] else 0.),0.,0])
	var stage:=actor.get_parent()
	var mats:=FloorSlice.new();stage.add_child(mats);mats.add_to_group("dvor_walkable_surface")
	var manifest:Array=[]
	for row in dossier:
		var ex:int=row[1];var v:int=row[2];var grip:int=row[3];var kg:float=row[4];var fatigue:float=row[5]
		var station:=0
		if ex in [1,14,15,16]:station=-1
		elif ex==5:station=1
		elif ex==6:station=2
		elif ex==22:station=9
		elif ex==23:station=16
		elif ex in [24,25,26,27]:station=17
		elif ex>=28:station=18
		var place:Vector3=Layout.center(station) if station>=0 else Layout.FLOOR_POINTS[0]
		var fixture:=FixtureYard.new();stage.add_child(fixture);fixture.isolate(station);mats.visible=station==-1
		if station==-1:place.y=mats.footing.height_at(place)
		for large in [false,true]:
			var growth:=_growth_level(1.6 if large else .0)
			actor.set_height_cm(195 if large else 167);actor.training_variant=v;actor.position=place;actor.rotation=Vector3.ZERO
			actor.anatomical_model.set_physique({"groups":_scaled_groups(MAIN_PROFILE_GROUPS,1.6 if large else .0),"fat":14.0,"tone":2},growth)
			actor.set_muscle_power(85.);actor.walk(0.,0.,growth)
			var slug:String=str(row[0])+("-195" if large else "-167")
			var is_sweep:=part.begins_with("skills")
			var data:Dictionary={"frames":[],"top_tick":-1,"clap_tick":-1,"rep":0,"failed":false,"best":0.}
			if not is_sweep:data=Timeline.record(ex,v,grip,kg,growth,fatigue)
			else:
				for tick in range(100):
					var t:=float(tick)/99.;var p:=smoothstep(.0,.5,t) if ex in Balance.STATICS else .5-.5*cos(t*TAU)
					data.frames.append([p,0.,1.,1.4,0.,false,0,0,0.])
			var n:int=data.frames.size();var picks:Array=[]
			for f:float in [.0,.13,.30,.48,.64,.82,1.]:picks.append(roundi(f*float(n-1)))
			if int(data.clap_tick)>=0:
				var arm:int=data.clap_tick;picks=[0,maxi(0,arm-9),arm+2,arm+10,arm+16,mini(n-1,arm+24),n-1]
			var sheet:=Image.create(SIZE.x*7,SIZE.y,false,Image.FORMAT_RGBA8)
			var pick:=0;var metrics:Array=[]
			for tick in range(n):
				var s:Array=data.frames[tick];var t:=float(tick)/maxf(float(n-1),1.)
				actor.set_gait_fatigue(s[4])
				actor.exercise_motion.authority_phase=-1 if is_sweep else int(s[6])
				if ex in [7,8]:
					actor.position=place+Vector3(0,sin(t*PI)*.46,sin(t*PI)*.32);actor.rotation.y=smoothstep(0.,1.,t)*(TAU if ex==8 else PI);actor.airborne_pose(t,growth,ex==8)
				else:actor.pose(0 if ex==9 else ex,0. if ex==9 else float(s[0]),s[1],s[2],kg,growth,grip,bool(s[5]),1.,1./60.,ex,s[3])
				if pick>=7 or tick!=picks[pick]:continue
				var pose:Dictionary=actor.last_pose
				var center:=place+Vector3(0,1.45,0);var eye:=Vector3(2.7,.50,-3.6);camera.size=2.90
				if ex in [0,2,3,4,7,8,9,10,11,12,13,17,18,19,21] or ex>=28:center.y+=.63;camera.size=3.35
				if ex in [1,14,15,16]:center=place+Vector3(0,.61,.66);eye=Vector3(3.1,1.2,-1.7);camera.size=2.22
				if ex==16:center=place+Vector3(0,1.05,.08);eye=Vector3(3.2,.35,-2.05);camera.size=2.85
				if ex==22:center=place+Vector3(0,1.02,0);eye=Vector3(2.2,.72,-6.0);camera.size=3.05
				if ex in [2,17,18,19]:center.y+=.34;camera.size=3.65
				if ex==4 or ex in [10,11,12,13,21]:eye=Vector3(3.5,.4,-1.4)
				if ex==5:center=place+Vector3(0,1.26,-.12);eye=Vector3(2.85,.56,-2.62);camera.size=2.65
				if ex==6:center=place+Vector3(0,.77,.1);camera.size=2.55
				if ex==20:center+=Vector3(-1.22,0,.4)
				if ex==23:center=place+Vector3(0,.97,0);camera.size=2.15
				if ex==24:center=place+Vector3(0,.8,.12);camera.size=2.35
				if ex in [25,26,27]:center=place+Vector3(1.25,1.05,0);camera.size=2.55
				if ex>=28:center=place+Vector3(0,1.92,0);camera.size=4.03
				if int(row[6])==1:
					center=actor.to_global(Vector3(pose.shoulder)*actor.stature_scale).lerp(actor.to_global(Vector3(pose.hands[0])*actor.stature_scale),.34)
					camera.size=1.48;eye=Vector3(2.8,1.29,-3.7)
				if int(row[6])==2:
					center=place+Vector3(0,.27,1.30)*actor.stature_scale;eye=Vector3(2.4,.15,.45);camera.size=.94
				camera.position=center+eye;camera.look_at(center)
				var im:Image=await _capture("%s · %02d/%02d · %.2f s"%[slug,pick+1,7,float(tick)/60.])
				if im!=null:
					sheet.blit_rect(im,Rect2i(Vector2i.ZERO,SIZE),Vector2i(pick*SIZE.x,0));frame_count+=1
				metrics.append({"tick":tick,"height":s[0],"form":s[2],"fatigue":s[4],"strength_ratio":s[3],"rep":s[7]})
				pick+=1
			_check(pick==7,"Incomplete film "+slug)
			_dump(sheet,slug+".png");films+=1
			manifest.append({"slug":slug,"source":"pose sweep" if is_sweep else "authoritative input","rep":data.rep,"failed":data.failed,"timed_best":data.best,"frames":metrics})
			print("FILM: ",slug," seven observed frames")
		fixture.free()
	var file:=FileAccess.open(output.path_join("motion-"+part+".json"),FileAccess.WRITE)
	if file:file.store_string(JSON.stringify(manifest,"  "))
	mats.free()
