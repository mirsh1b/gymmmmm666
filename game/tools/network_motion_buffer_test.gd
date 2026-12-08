extends SceneTree
const Buffer=preload("res://network_motion_buffer.gd")
var failures:=0
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		push_error(msg)
func state(x: float,speed: float=2.0,mounted: int=0) -> Array:
	return [x,0.0,0.0,0.0,mounted,1,0.0,0.0,1.0,0.0,0,0,0.0,[0,0,0,0,0,0],0,-1.0,speed,0,0.0]
func _initialize() -> void:
	var buffer:=Buffer.new()
	buffer.push(state(0.0),1000,5000,0.085)
	var previous:=0.0
	var max_step:=0.0
	for frame in range(1,151):
		var now:=5000+frame*10
		# Burst delivery: two samples arrive simultaneously after a stall.
		if frame==9: buffer.push(state(0.17),1085,now,0.085)
		if frame==34:
			buffer.push(state(0.34),1170,now,0.085)
			buffer.push(state(0.51),1255,now,0.085)
			buffer.push(state(0.68),1340,now,0.085)
		if frame==43: buffer.push(state(0.85),1425,now,0.085)
		var pose: Dictionary=buffer.sample_pose(0.01,now)
		var x: float=Vector3(pose.p).x
		max_step=maxf(max_step,absf(x-previous))
		previous=x
	check(max_step<0.12,"Jitter buffer prevents burst teleport")
	check(previous<=0.85+4.5*0.18+0.001,"Extrapolation stays bounded during loss")
	check(float(buffer.sample_pose(0.01,6600).speed)<0.001,"Gait stops during prolonged loss")
	buffer.push(state(1.0,0.0,1),2500,6700,0.085)
	check(buffer.samples.size()==1,"Mount clears incompatible locomotion history")
	buffer.reset()
	buffer.push(state(3.0),100,7000,0.35)
	check(Vector3(buffer.sample_pose(0.01,7000).p).is_equal_approx(Vector3(3,0,0)),"New stream starts at authoritative position")
	print("Network motion buffer failures=",failures)
	quit(0 if failures==0 else 1)
