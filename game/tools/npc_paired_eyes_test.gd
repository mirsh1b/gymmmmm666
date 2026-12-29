extends SceneTree
## Genuine production pair approach / reciprocal listening / handoff / release.
## Baseline and candidate use the same test. No production pose-control flags.
const Game=preload("res://game.gd")
const Slots=preload("res://save_slots.gd")
const Crowd=preload("res://npc_crowd.gd")
# Only the presentation time source is deterministic in a guest replay. All
# interpolation/extrapolation stays in the unchanged NetworkMotionBuffer.
class WireClock extends "res://network_motion_buffer.gd":
	var now_ms:int=0
	func push(value:Array,sample_ms:int,_arrival_ms:int,cadence:float)->void:
		super.push(value,sample_ms,now_ms,cadence)
	func sample_pose(dt:float,_now_ms:int)->Dictionary:
		return super.sample_pose(dt,now_ms)
var errors:=0
var checks:=0
var after:=false
var hz:=60
var reverse:=false
var guest:=false
var expect_focus:=false
var native_out:=""
var metrics:Dictionary={}
var states_hash:=HashingContext.new()
var crew_hash:=HashingContext.new()
var limb_hash:=HashingContext.new()
var obs:Dictionary={}
var guard_hold:Dictionary={}
var draw_eyes:Dictionary={}
var cache:Dictionary={}

func _initialize()->void:call_deferred("go")
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		errors+=1
		if errors<=14:printerr("FAIL ",label)
func digest(h:HashingContext,v:Variant)->void:h.update(var_to_bytes(v))
func isolated()->bool:
	var p:=ProjectSettings.globalize_path("user://").replace("\\","/").simplify_path()
	var data:=OS.get_environment("APPDATA" if OS.get_name()=="Windows" else "XDG_DATA_HOME").replace("\\","/").simplify_path().trim_suffix("/")
	var project:=ProjectSettings.globalize_path("res://").replace("\\","/").simplify_path().trim_suffix("/")
	if data.is_empty() or not data.is_absolute_path() or not p.begins_with(data+"/") or project==data:return false
	if data.get_file().begins_with("paired-eyes-data-"):return true
	var name:=OS.get_user_data_dir().replace("\\","/").simplify_path().trim_suffix("/").get_file()
	return (RegEx.create_from_string("^DvorAudit_[0-9a-f]{32}$").search(name)!=null and data.get_file()=="data"
		and data.get_base_dir().get_file().begins_with("dvor-audit-project-") and project==data.get_base_dir().path_join("project")
		and bool(ProjectSettings.get_setting("application/config/use_custom_user_dir",false))
		and String(ProjectSettings.get_setting("application/config/custom_user_dir_name",""))==name)
func frozen_node(r)->void:
	r.set_process(false);r.actor.set_process(false);r.actor.anatomical_model.finish_pose_frame();r.actor.anatomical_model.finish_tissue_frame()

# Independent witness: derive optical direction geometrically between the
# centers of two rings of the original UV-mapped pupil/iris, NOT the production
# per-vertex normals. Validate all influences and sample actual rendered Head.
func sensors(r)->Dictionary:
	var d7=r.actor.anatomical_model.cz_d7_visual
	var h:int=d7.source_id("Head")
	var stamp:int=d7.get_instance_id()
	if cache.has(stamp):return cache[stamp]
	var pupil:=Vector3.ZERO;var iris:=Vector3.ZERO;var parts:=0
	for eye:MeshInstance3D in d7.opaque_eyes:
		var ar:Array=eye.mesh.surface_get_arrays(0);var p:PackedVector3Array=ar[Mesh.ARRAY_VERTEX];var uv:PackedVector2Array=ar[Mesh.ARRAY_TEX_UV]
		var ids:PackedInt32Array=ar[Mesh.ARRAY_BONES];var w:PackedFloat32Array=ar[Mesh.ARRAY_WEIGHTS]
		var pc:=Vector3.ZERO;var ic:=Vector3.ZERO;var np:=0;var ni:=0
		for k in p.size():
			var radius:=uv[k].distance_to(Vector2(.5,.5))
			var is_p:=radius<.028;var is_i:=radius>.125 and radius<.175
			if not is_p and not is_i:continue
			var v:=Vector3.ZERO;var sum:=0.
			for n4 in 4:
				if w[k*4+n4]<=0.:continue
				var bind:=ids[k*4+n4];var bone:=eye.skin.get_bind_bone(bind)
				if bone<0:bone=d7.render_rig.find_bone(eye.skin.get_bind_name(bind))
				ck(bone==h,"original eye sensor is bound to displayed head")
				v+=eye.skin.get_bind_pose(bind)*p[k]*w[k*4+n4];sum+=w[k*4+n4]
			ck(absf(sum-1.)<.0001,"weights sum to one")
			if is_p:pc+=v;np+=1
			if is_i:ic+=v;ni+=1
		ck(np==34 and ni==16,"All 34 genuine inner vertices and 16 genuine iris ring vertices")
		if np<1 or ni<1:return {}
		pupil+=pc/np;iris+=ic/ni;parts+=1
	ck(parts==2,"two actual opaque eyes")
	if parts!=2:return {}
	var result:Dictionary={"pupil":pupil*.5,"axis":(iris-pupil).normalized(),"id":h}
	cache[stamp]=result;return result

func ray(r)->Dictionary:
	var d=r.actor.anatomical_model.cz_d7_visual;var sensor:=sensors(r)
	if sensor.is_empty():return {}
	# Render rig's actual global transform includes the D7 source's 180° yaw.
	var t:Transform3D=d.render_rig.global_transform*d.render_rig.get_bone_global_pose(sensor.id)
	return {"at":t*Vector3(sensor.pupil),"dir":(t.basis*Vector3(sensor.axis)).normalized()}

func sample_nondisplay(r)->void:
	var m=r.actor.anatomical_model;var d=m.cz_d7_visual;var joints:Array=[]
	for i in m.rig.get_bone_count():joints.append(m.rig.get_bone_global_pose(i))
	for i in d.render_rig.get_bone_count():
		var name:String=d.render_rig.get_bone_name(i)
		if name not in ["Head","Neck"]:joints.append(d.render_rig.get_bone_global_pose(i))
		elif name=="Neck":joints.append(d.render_rig.get_bone_global_pose(i).origin)
	for i in d.shoe_rig.get_bone_count():joints.append(d.shoe_rig.get_bone_global_pose(i))
	joints.append(r.actor.global_transform);joints.append(r.actor.last_pose)
	digest(limb_hash,joints)
	ck(d.consecutive_held==0,"no hidden D7 fallback during genuine route")

func sample_pair(c:Crowd,who:Array,frame:int,dt:float)->void:
	var e:Array=[]
	for id:int in who:
		var r=c.actors[id];var m=r.actor.anatomical_model
		m.finish_pose_frame();m.finish_tissue_frame();sample_nondisplay(r);e.append(ray(r))
	if e[0].is_empty() or e[1].is_empty():return
	for side in 2:
		var r=c.actors[who[side]];var state:Dictionary=r.social_state
		var forward:Vector3=e[side].dir
		var line:Vector3=(Vector3(e[1-side].at)-Vector3(e[side].at)).normalized()
		var angle:=rad_to_deg(forward.angle_to(line))
		var key:="quiet%d"%side
		var d=r.actor.anatomical_model.cz_d7_visual
		var keyvalid:bool=state.get("social_kind")=="chat" and state.get("phase")=="social" and float(state.get("speech_left",0.))<=0.
		var old:Dictionary=obs.get(who[side],{});var clock:float=float(old.get("quiet",0.))+dt if keyvalid else 0.
		var offset:=Vector2.ZERO
		if after and d.paired_eye_focus!=null:offset=d.paired_eye_focus.offset
		if clock>.9:
			if not metrics.has(key):metrics[key]=[]
			metrics[key].append(angle)
		if after:
			ck(offset.is_finite() and absf(offset.x)<=.45001 and absf(offset.y)<=.21001,"bounded head offset")
			if old.has("off"):ck(offset.distance_to(old.off)<=1.25*dt+.00005,"angular slew held at every transition/LOD")
		obs[who[side]]={"quiet":clock,"off":offset}
		draw_eyes[who[side]]={"at":e[side].at,"dir":forward,"peer":e[1-side].at,"yaw":r.actor.rotation.y,"phase":state.get("phase"),"kind":state.get("social_kind"),"angular_error":angle}

func percentile(a:Array,q:float)->float:
	var sort_a:=a.duplicate();sort_a.sort()
	return sort_a[roundi(clampf(q,0.,1.)*(sort_a.size()-1))] if not sort_a.is_empty() else INF

func delivered_checkpoint(c:Crowd)->Array:
	var rows:Variant=JSON.parse_string(JSON.stringify(c.checkpoint_data(),"",true,true))
	return rows if rows is Array else []

func negative(c:Crowd,who:Array)->void:
	if not after:return
	var logic=load("res://athlete_modules/paired_eye_focus.gd")
	var rows:=delivered_checkpoint(c);var states:=c.snapshots()
	var listener:int=who[1];var speaker:int=who[0]
	ck(logic.partner(rows,states,{},listener)==speaker,"genuine wait survives real 19-field wire + encoded checkpoints")
	for key in ["missing","self","far","broken","duel","away","mounted","fall","player","nan","wrong_kind","not_int","absent"]:
		var rr:=rows.duplicate(true);var ss:=states.duplicate(true);var duel:Dictionary={}
		match key:
			"missing":rr=[]
			"self":rr[listener].social_target=listener
			"far":ss[speaker][0]+=10.
			"broken":rr[speaker].social_target=-1
			"duel":duel={"id":speaker,"phase":"ready"}
			"away":rr[listener].away=true
			"mounted":ss[speaker][4]=1
			"fall":rr[speaker].collision_fall=.2
			"player":rr[speaker].talk_role="host"
			"nan":ss[listener][0]=NAN
			"wrong_kind":rr[speaker].social_kind="phone"
			"not_int":rr[listener].social_target=1.5
			"absent":rr[speaker].population_absent=true
		ck(logic.partner(rr,ss,duel,listener)==-1,"reject invalid "+key)
	ck(logic.partner(rows,states,{},speaker)==-1,"actual walking partner still uses ordinary gait")

# Detached direction/temporal negative controls, calibrated on actual resident.
# Never replace a live partner's state with these manufactured coordinates.
func angle_controls(r)->void:
	var logic=load("res://athlete_modules/paired_eye_focus.gd").new()
	var d=r.actor.anatomical_model.cz_d7_visual
	ck(logic.calibrate(d),"real imported pupil geometry calibrates")
	if not logic.usable:return
	var center:Vector3=logic.uncorrected*logic.pupil
	var optical:Vector3=(logic.uncorrected.basis.inverse().transposed()*Vector3(logic.axis)).normalized()
	for turn:float in [-179.9,179.9]:
		var rear:Vector3=d.to_global(center+optical.rotated(Vector3.UP,deg_to_rad(turn))*2.)
		for i in 12:logic.advance(d,rear,1./60.)
		ck(logic.offset==Vector2.ZERO,"no arbitrary left/right jump behind the body")
	for direction:float in [-1.,1.]:
		var lateral:Vector3=d.to_global(center+optical.rotated(Vector3.UP,.50*direction)*2.)
		logic.offset=Vector2.ZERO;logic.advance(d,lateral,0.)
		ck(logic.offset==Vector2.ZERO,"dt zero cannot invent a first-frame change")
		logic.advance(d,lateral,1./60.)
		ck(signf(logic.offset.x)==direction and logic.offset.length()<=1.25/60.+.000001,"shortest signed real-eye azimuth and onset bound")
		for i in 90:logic.advance(d,lateral,1./60.)
		var last:Vector2=logic.offset
		for i in 120:
			logic.advance(d,Vector3.INF,1./60.)
			ck(logic.offset.length()<=last.length()+.000001 and logic.offset.distance_to(last)<=1.25/60.+.000001,"monotone rate-limited loss of target")
			last=logic.offset
		ck(logic.offset==Vector2.ZERO,"fully released target without stale direction")

func go()->void:
	after=ResourceLoader.exists("res://athlete_modules/paired_eye_focus.gd")
	for a in OS.get_cmdline_user_args():
		if a=="--after":after=true
		if a=="--baseline":after=false
		if a=="--expect-focus":expect_focus=true
		if a=="--guest":guest=true
		if a=="--reverse":reverse=true
		if a.begins_with("--hz="):hz=int(a.trim_prefix("--hz="))
	if not isolated() or not hz in [30,60,120] or DisplayServer.get_name()!="headless":printerr("isolated headless profile and authorized cadence required");quit(2);return
	var dt:=1./float(hz)
	seed(627013)
	for h:HashingContext in [crew_hash,limb_hash,states_hash]:ck(h.start(HashingContext.HASH_SHA256)==OK,"begin deterministic digests")
	var g:=Game.new();g.process_mode=Node.PROCESS_MODE_DISABLED;g.save_store=Slots.new("user://paired-eyes-career","");g.slot_index=-1
	root.add_child(g)
	for n in 3:await process_frame
	var c:Crowd=g.npc_crowd;c.set_process(false);c.local_storage=false
	ck(c.authority and c.agents.size()==30 and c.profiles.size()==30 and c.navigation_ready,"real game canonical thirty resident navigation")
	if errors:quit(1);return
	var who:Array=[7,0] if reverse else [0,7];var a:Dictionary=c.agents[who[0]];var b:Dictionary=c.agents[who[1]]
	for n in 30:
		var resident:Dictionary=c.agents[n]
		resident.phase="rest";resident.timer=10000.;resident.station=-1;resident.social_kind="";resident.social_target=-1;resident.social_cooldown=0.;resident.speech="";resident.speech_left=0.;resident.life.look_left=0.;resident.collision_fall=-1.
		if n not in who:resident.pos=Vector3(32.+float(n%6)*.8,0.,34.+float(n/6)*.8)
	a.pos=Vector3(0,0,5.);a.yaw=-.65;b.pos=Vector3(0,0,7.2);b.yaw=1.03
	var view:=c
	if guest:
		view=Crowd.new();view.process_mode=Node.PROCESS_MODE_DISABLED;root.add_child(view)
		var prev:=delivered_checkpoint(c)
		view.render_roster(c.profiles,c.snapshots(),prev,true,0,11)
	else:c._render_local_roster(true)
	ck(is_instance_valid(view.actors[0]) and is_instance_valid(view.actors[7]),"both genuine game-rendered residents")
	for n:int in who:
		var r=view.actors[n];frozen_node(r)
		if guest:
			r.motion_buffer=WireClock.new();r.motion_buffer.push(r.snapshot,0,0,r.NPC_SAMPLE_INTERVAL)
		# Use closest distance's high-quality presentation cadence, not fabricated pose inputs.
		r.pose_interval=0.;r._process(dt);r.actor.anatomical_model.finish_pose_frame()
	ck(view.actors[0].actor.height_cm==167 and view.actors[7].actor.height_cm==195,"genuine fixed 167/195cm resident pair")
	ck(c.seek_chat(who[0]) and a.social_target==who[1] and b.social_kind=="chat_wait","production route reserves requested real reciprocal pair")
	if errors:quit(1);return
	negative(c,who)
	if after:angle_controls(view.actors[who[1]])
	var turn:=0;var speakers:Array=[];var endframe:=-1;var frames:=0
	var send_every:=maxi(1,roundi(.35*hz))
	for i in range(hz*45):
		var left:=dt
		while left>.000001:
			var step:=minf(left,Crowd.MAX_STEP);c.simulate(step,[]);left-=step
		var states:=c.snapshots()
		if not guest:c._render_local_roster(false)
		else:
			for n:int in who:view.actors[n].motion_buffer.now_ms=roundi(float(i)*1000./hz)
			if i%send_every==0:view.render_roster(c.profiles,states,delivered_checkpoint(c),false,roundi(float(i)*1000./hz),11)
		for n:int in who:
			var r=view.actors[n];r.pose_interval=0.;r._process(dt)
		sample_pair(view,who,i,dt)
		digest(states_hash,states)
		if int(a.life.chat_turn)>turn:
			turn=int(a.life.chat_turn);speakers.append(who[0] if turn%2==1 else who[1])
		if i%send_every==0:digest(crew_hash,[c.profiles,c.checkpoint_data(),g.economy.balance,turn])
		if turn==6 and a.social_target==-1 and b.social_target==-1 and endframe<0:
			endframe=i;a.timer=10000.;b.timer=10000.
		frames=i+1
		if endframe>=0 and i-endframe>=hz*2:break
	ck(endframe>=0 and speakers==[who[0],who[1],who[0],who[1],who[0],who[1]],"all six existing true turns and both reservations released")
	for n:int in who:
		var d=view.actors[n].actor.anatomical_model.cz_d7_visual
		if after:ck(d.paired_eye_focus!=null and d.paired_eye_focus.usable and d.paired_eye_focus.offset.length()<.0001,"real D7 pupil bind and relaxed release")
	for k in ["quiet0","quiet1"]:
		var v:Array=metrics.get(k,[])
		ck(v.size()>=hz*2,"enough settled quiet listening time "+k)
		if after or expect_focus:ck(percentile(v,.5)<6. and percentile(v,.9)<10.,"absolute visual ray tracks true participant without impossible lock")
		print("EYES_ANGLE ",k," n=",v.size()," p50=",percentile(v,.5)," p90=",percentile(v,.9))
	print("EYES_WITNESS ",["after" if after else "before",hz,who,"guest" if guest else "host",frames,speakers,endframe]," authority=",crew_hash.finish().hex_encode()," states=",states_hash.finish().hex_encode()," nonhead=",limb_hash.finish().hex_encode()," checks=",checks," errors=",errors)
	if guest:view.free()
	g.free()
	quit(1 if errors else 0)
