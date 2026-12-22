extends SceneTree
# Measure articulated body transfer and opposite arm swing, not just finite IK.
const Athlete=preload("res://athlete.gd")
var failures:=0
func _initialize()->void:call_deferred("run")
func ck(value:bool,msg:String)->void:
	if not value:failures+=1;push_error(msg)
func run()->void:
	var a:=Athlete.new();root.add_child(a)
	for body in [[166,0.0,1.10],[178,0.6,1.65],[190,1.6,2.38]]:
		var g:Array=[];g.resize(6);g.fill(body[1])
		a.set_height_cm(body[0]);a.position=Vector3.ZERO;a.walk(0,0,g)
		var xx:=Vector2(INF,-INF);var roll:=xx;var hands:=xx;var foot_clear:=0.0;var foot_err:=0.0;var planar_slide:=0.0
		var prev_world:=[Vector3.ZERO,Vector3.ZERO];var was:=[false,false]
		var sum_xy:=0.0;var sum_xx:=0.0;var sum_yy:=0.0
		for i in 300:
			var dt:=1.0/60;var v:float=body[2]*smoothstep(0,.35,i*dt)*(1.0-smoothstep(4.0,4.35,i*dt))
			a.position+=Vector3.FORWARD*v*dt;a.walk(dt,v,g)
			if i<60 or i>220:continue
			var pose:Dictionary=a.last_pose;var hip:Vector3=pose.hip;var gait:Dictionary=pose.gait
			var arm:float=Vector3(pose.hands[0]).z-Vector3(pose.hands[1]).z
			var foot:float=Vector3(pose.ankles[0]).z-Vector3(pose.ankles[1]).z
			sum_xy+=arm*foot;sum_xx+=arm*arm;sum_yy+=foot*foot
			xx=Vector2(minf(xx.x,hip.x),maxf(xx.y,hip.x));roll=Vector2(minf(roll.x,gait.pelvis_roll),maxf(roll.y,gait.pelvis_roll));hands=Vector2(minf(hands.x,arm),maxf(hands.y,arm))
			for j in 2:
				var pos:Vector3=pose.ankles[j];foot_clear=maxf(foot_clear,pos.y)
				foot_err=maxf(foot_err,float(a.anatomical_model.last_foot_errors[j])*a.stature_scale)
				var h:float=(a.anatomical_model.rest_a[7].y+a.anatomical_model.rest_a[13].y)*.5
				var patch:Vector3=a.to_global(pos-a.shoe_roll_offset(float(pose.pitch[j]),float(gait.foot_yaws[j]),h))
				if was[j] and a.planted[j]:planar_slide=maxf(planar_slide,Vector2(patch.x-prev_world[j].x,patch.z-prev_world[j].z).length())
				was[j]=a.planted[j];prev_world[j]=patch
		var r:=sum_xy/sqrt(maxf(.000001,sum_xx*sum_yy))
		print("Walk: ",body," pelvis X=",xx.y-xx.x," roll=",roll.y-roll.x," hand path=",hands.y-hands.x," opposite arms/feet r=",r," max ankle=",foot_clear," planted slip=",planar_slide," foot IK=",foot_err)
		ck(xx.y-xx.x>0.040 and xx.y-xx.x<0.10,"support mass transfer");ck(roll.y-roll.x>0.078,"swing-side hip fall")
		ck(r< -0.55 and hands.y-hands.x>0.32,"opposite natural arm swing")
		ck(foot_clear>0.15 and foot_clear<0.35 and foot_err<0.012,"swing heel/foot reach")
		ck(planar_slide<0.008,"loaded contact does not skate")
	print("Anatomical walking checks; failures=",failures)
	a.queue_free();await process_frame;quit(0 if failures==0 else 1)
