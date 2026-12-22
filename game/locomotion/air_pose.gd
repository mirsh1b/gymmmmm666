extends RefCounted
## Flight is not ground gait played above the floor: retain the push-off leg,
## gather the opposite knee, counter-swing the arms, then reach for landing.
## Root ballistics, inputs and remote snapshots remain the controller's job.
var active:=false
var lead:=0
var powered:=false

func reset()->void:
	active=false;powered=false

func apply(actor:Node3D,pose:Dictionary,flying:bool,gap:float,ascent:float,local:bool,landing:float)->void:
	var direction:=Vector3(actor.gait_direction.x,0,actor.gait_direction.y).normalized()
	if direction.length_squared()<.01:direction=Vector3.FORWARD
	if not flying:
		reset()
		if landing>.01:
			# Hips already flex on impact; sternum counters forward rather
			# than the entire rigid body dropping in a straight line.
			pose.shoulder+=direction*(.045*landing)
			pose.head+=direction*(.030*landing)
			for i in 2:pose.hands[i]+=direction*(.075*landing)
		return
	if not active:
		active=true
		powered=not local or ascent>0
		lead=0 if Vector3(pose.ankles[0]).dot(direction)>=Vector3(pose.ankles[1]).dot(direction) else 1
	var gather:=smoothstep(.012,.30,gap)*(.91 if powered else .49)
	if gather<.001:return
	var descend:=clampf(-ascent/3.1,0.,1.) if local else .35
	pose.shoulder+=direction*(.044*gather)
	pose.head+=direction*(.022*gather)
	for i in 2:
		var side:float=-1. if i==0 else 1.
		var front:=i==lead
		var goal:Vector3=pose.hip+Vector3.RIGHT*side*.125
		goal+=direction*(.21 if front else -.18)
		goal.y-= (.60 if front else .665)+.09*descend
		pose.ankles[i]=Vector3(pose.ankles[i]).lerp(goal,gather)
		pose.knees[i]+=direction*(gather*(.13 if front else .075))
		pose.pitch[i]=lerpf(float(pose.pitch[i]),-.08 if front else -.34,gather)
		var counter:=not front
		var hand:Vector3=pose.shoulder+Vector3.RIGHT*side*(.23+.065*descend)
		hand+=direction*(.25 if counter else .05)
		hand.y-= (.25 if counter else .34)+.10*descend
		pose.hands[i]=Vector3(pose.hands[i]).lerp(hand,gather)
		var axis:Vector3=pose.gait.hand_axes[i]
		pose.gait.hand_axes[i]=axis.lerp((direction*.56+Vector3.DOWN*.70+Vector3.RIGHT*side*.11).normalized(),gather*.55).normalized()
