extends SceneTree
const Athlete=preload("res://athlete.gd")
const Remote=preload("res://remote_athlete.gd")
const Layout=preload("res://station_layout.gd")
const Balance=preload("res://training_balance.gd")
const Appearance=preload("res://anatomical_physique.gd")
var failures:=0
var checks:=0
func require(ok: bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		if failures<8: push_error(label)
func _initialize()->void: call_deferred("run")
func run()->void:
	var local:=Athlete.new();root.add_child(local)
	var remote:=Remote.new();root.add_child(remote);remote.set_process(false)
	var count:=0;var ids:={};var exercises:={};var sample_time:=int(Time.get_ticks_msec())
	for body in [[167,0.0],[190,1.6]]:
		var g:Array=[];g.resize(6);g.fill(body[1]);local.set_height_cm(body[0]);local.walk(0,0,g)
		var shape:=Appearance.clean({"fat":17.0,"tone":6},g)
		remote.set_motion({"height_cm":body[0],"physique":Appearance.packet(shape,Appearance.zero6(),0.0),"strength_ratio":1.30})
		for id in Layout.CENTERS.size()+Layout.FLOOR_POINTS.size():
			var floor_spot: bool=id>=Layout.CENTERS.size()
			var kind: int=-1 if floor_spot else Layout.station_type(id)
			var where: Vector3=Layout.FLOOR_POINTS[id-Layout.CENTERS.size()] if floor_spot else Layout.center(id)
			var routes: Array=[1,14,15,16] if floor_spot else ([0,2,3,4,7,8,9,10,11,12,13,17,18,19,20,21] if kind==0 else [kind])
			if kind==5:routes=[5,34,35,36]
			elif kind==24:routes=[24,25,26,27]
			elif kind==28:routes=[28,29,30,31,32,33]
			for ex:int in routes:
				exercises[ex]=true;ids[id]=true
				local.position=where
				# Start each independent station visit after a real unmounted frame.
				# During <0.32s role/grip transitions the stock renderer deliberately
				# leaves the bar on the rack before both hands actually reach it.
				local.walk(1.0/60,0.0,g)
				var pre:Array=[where.x,where.y,where.z,0,0,ex,0.0,0,1.0,0,0,0,0.0,g,2,-1.0,0.0,0,0.0]
				sample_time+=34;remote.set_snapshot(pre,"guest",sample_time,1,sample_time);remote._process(1.0/30)
				var warm:Array=pre.duplicate(true);warm[4]=1;warm[9]=60.0 if ex in [6,22] else (23.0 if ex==23 else (14.0 if ex in [24,25,26,27] else (12.5 if ex==29 else 0.0)));warm[12]=1.0
				sample_time+=34;remote.set_snapshot(warm,"guest",sample_time,1,sample_time)
				for step in 24:
					local.pose(0 if ex in [7,8,9] else ex,0,0,1.0,float(warm[9]),g,0,false,1,1.0/60,ex,1.3)
					remote._process(1.0/30)
				for phase:float in [0.0,0.5,1.0,0.5,0.0]:
					var amount:float=float(warm[9])
					var state:Array=[where.x,where.y,where.z,0,1,ex,phase,0.0,1.0,amount,0,0,1.0,g,2,-1.0,0.0,0,0.0]
					if not floor_spot:require(Layout.remote_station(state)==id,"real station and guest projection mismatch")
					var pe:=0 if ex in [7,8,9] else ex;var hp:=0.0 if ex==9 else phase
					if ex in [7,8]:
						state[15]=phase
						local.airborne_pose(phase,g,ex==8)
					else:
						local.pose(pe,hp,0,1.0,amount,g,0,false,1,1.0/60,ex,1.30)
					sample_time+=34;remote.set_snapshot(state,"guest",sample_time,1,sample_time);remote._process(1.0/30)
					if ex in [7,8]: require(remote.actor.motion_mode==7 and local.motion_mode==7,"two real airborne rigs")
					require(remote.visual_ex==ex,"remote is rendering the requested exercise")
					for a:Athlete in [local,remote.actor]:
						require(a.anatomical_model.loaded and Vector3(a.last_pose.hip).is_finite(),"invalid native loaded pose")
						for side in 2:require(Vector3(a.last_pose.hands[side]).is_finite() and Vector3(a.last_pose.ankles[side]).is_finite(),"invalid limb endpoints")
						if ex>=23:require(a.hand_equipment!=null and a.hand_equipment.visible and a.hand_equipment.active_ex==ex,"special prop missing on real campus at "+str(id))
						if ex in [6,22]:require(a.bar.visible and a.bar.position.distance_to((Vector3(a.last_pose.hands[0])+Vector3(a.last_pose.hands[1]))*0.5)<0.0001,"bar is detached; ex=%d height=%s actor=%s visible=%s"%[ex,body[0],("local" if a==local else "guest"),a.bar.visible])
					count+=1
				await process_frame
	require(exercises.size()==Balance.EXERCISE_COUNT and ids.size()==Layout.CENTERS.size()+Layout.FLOOR_POINTS.size(),"coverage")
	print("Station field: ",Layout.CENTERS.size()," real fixtures, ",Layout.FLOOR_POINTS.size()," floor mats, ",exercises.size()," exercise IDs; local and guest / 2 statures; ",count," paired phase samples, ",checks," checks, failures=",failures)
	local.queue_free();remote.queue_free();await process_frame;quit(0 if failures==0 else 1)
