extends SceneTree
const Athlete=preload("res://athlete.gd")
const Remote=preload("res://remote_athlete.gd")
const Motion=preload("res://special_apparatus_motion.gd")
var failures:=0
var checks:=0
func _initialize()->void:call_deferred("run")
func ck(value:bool,n:String)->void:
	checks+=1
	if not value:
		failures+=1
		if failures<=14:push_error(n)
func run()->void:
	var loc:=Athlete.new();root.add_child(loc)
	var guest:=Remote.new();root.add_child(guest);guest.set_process(false)
	var now:=1
	var max_err:=0.0;var max_rig:=0.0;var samples:=0
	for body in [[167,0.0],[178,0.7],[190,1.6]]:
		var g:Array=[];g.resize(6);g.fill(body[1])
		loc.set_height_cm(body[0]);guest.set_motion({"height_cm":body[0]});loc.set_scott_stack([5.0,2.5]);guest.actor.set_scott_stack([5.0,2.5])
		for ex in range(23,34):
			var err:=0.0;var foot:=0.0;var max_rot:=0.0
			loc.walk(1.0/60,0,g)
			var m:float=23.0 if ex==23 else (14.0 if ex<=27 else (12.5 if ex==29 else 0.0))
			var prev:Array=[]
			var origin:=Vector3.ZERO
			for i in 121:
				var p:=0.5-0.5*cos(TAU*float(i)/120.0)
				loc.pose(ex,p,0.07*sin(PI*p),0.97,m,g,0,false,1,1.0/60,ex,1.40)
				var snap:Array=[origin.x,origin.y,origin.z,0,1,ex,p,0.07*sin(PI*p),0.97,m,0,0,1.0,g,2,-1.0,0.0,0,0.0]
				now+=17;guest.set_snapshot(snap,"guest",now,1,now);guest._process(1.0/60)
				var target:Dictionary=loc.last_pose
				var prop:=loc.hand_equipment;ck(prop!=null and prop.visible and prop.active_ex==ex,"real live prop")
				for side in 2:
					err=maxf(err,float(loc.anatomical_model.last_target_errors[side])*loc.stature_scale)
					var hit:=Vector3(target.hands[side])*loc.stature_scale
					ck(hit.distance_to(prop.contact_points[side])<0.00001,"visual hand anchor "+str(ex))
					if ex>=28:
						var r:=prop.ring[side];var s:=prop.straps[side];var tip:=s.position+s.basis.y*0.5
						var expected:=Vector3((-1 if side==0 else 1)*Motion.RING_TOP_X,Motion.RING_TOP_Y,0)
						ck(tip.distance_to(expected)<0.00001 and (r.position-Vector3.UP*Motion.RING_R).distance_to(hit)<0.00001,"moving ring to rail and palm")
					elif ex<=27:
						foot=maxf(foot,float(loc.anatomical_model.last_foot_errors[side])*loc.stature_scale)
				if ex==23:ck(prop.displayed==[5.0,2.5],"actual manually loaded plates preserved")
				if ex==27:ck(prop.db[0].visible and not prop.db[1].visible,"one shared triceps implement")
				if ex in [24,25,26]:ck(prop.db[0].visible and prop.db[1].visible,"pair of dumbbells")
				ck(loc.hanging.visible==(ex==29) and not loc.bar.visible and not loc.vest.visible,"no phantom weights")
				var curr:Array=[]
				for bone in [2,3,8,9,5,6,11,12]:
					var rotation:Quaternion=loc.anatomical_model.rig.get_bone_pose_rotation(bone);curr.append(rotation)
					ck(rotation.is_finite(),"finite rig")
				if i>3 and prev.size()==8:
					for j in 8:max_rot=maxf(max_rot,2.0*acos(clampf(absf(Quaternion(prev[j]).dot(curr[j])),0.0,1.0)))
				prev=curr
				if i>45:
					ck(guest.actor.hand_equipment!=null and guest.actor.hand_equipment.visible and guest.actor.hand_equipment.active_ex==ex,"actual guest prop")
				samples+=1
			print("height=",body[0]," ex=",ex," max palm=",snappedf(err,0.00001)," Foot IK=",snappedf(foot,0.001)," max local joint step=",snappedf(max_rot,0.001))
			ck(err<0.035,"native palm reach "+str(ex)+" height "+str(body[0])+" error "+str(err));ck(max_rot<0.70,"joint roll discontinuity on "+str(ex)+" height "+str(body[0])+" rad="+str(max_rot))
			max_err=maxf(max_err,err);max_rig=maxf(max_rig,max_rot);await process_frame
	loc.walk(1.0/60,0,[0,0,0,0,0,0]);ck(not loc.hand_equipment.visible,"released rig is empty handed")
	print("Special apparatus 11 real exercises, three heights, local and guest / samples=",samples," checks=",checks," max contact=",max_err," max joint step=",max_rig," failures=",failures)
	loc.queue_free();guest.queue_free();await process_frame;quit(0 if failures==0 else 1)
