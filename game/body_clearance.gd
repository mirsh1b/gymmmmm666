extends RefCounted
# Measured rest-space torso cross-sections; shared by free gestures and gait.
const ARM_TORSO_SLIM = [Vector3(0.120,0.111,0.055),Vector3(0.149,0.106,0.055),Vector3(0.132,0.109,0.031),Vector3(0.133,0.140,0.046),Vector3(0.139,0.148,0.061),Vector3(0.149,0.146,0.070),Vector3(0.149,0.132,0.071)]
const ARM_TORSO_MID = [Vector3(0.152,0.129,0.085),Vector3(0.153,0.142,0.076),Vector3(0.143,0.144,0.055),Vector3(0.168,0.152,0.081),Vector3(0.201,0.171,0.097),Vector3(0.206,0.178,0.101),Vector3(0.177,0.176,0.102)]
const ARM_TORSO_FULL = [Vector3(0.152,0.136,0.094),Vector3(0.153,0.154,0.085),Vector3(0.148,0.159,0.067),Vector3(0.208,0.172,0.109),Vector3(0.254,0.200,0.126),Vector3(0.244,0.218,0.126),Vector3(0.205,0.218,0.127)]

static func lateral_push(point: Vector3, shoulder: Vector3, up: Vector3, right: Vector3, back: Vector3, side: float, growth: float, radius: float, breadth: float, density: float) -> float:
	var delta: Vector3=point-shoulder
	var height: float=delta.dot(up)+0.475
	if height<0.0 or height>0.46:
		return 0.0
	var h: float=clampf(height/0.075,0.0,6.0)
	var i: int=mini(int(h),5)
	var slim: Vector3=ARM_TORSO_SLIM[i].lerp(ARM_TORSO_SLIM[i+1],h-float(i))
	var mid: Vector3=ARM_TORSO_MID[i].lerp(ARM_TORSO_MID[i+1],h-float(i))
	var full: Vector3=ARM_TORSO_FULL[i].lerp(ARM_TORSO_FULL[i+1],h-float(i))
	var size: Vector3=slim.lerp(mid,growth*2.0) if growth<0.5 else mid.lerp(full,growth*2.0-1.0)
	size*=density
	var z: float=delta.dot(back)
	var depth: float=(size.y if z<0.0 else size.z)*(1.0+breadth*0.46)+radius
	var ratio: float=clampf(absf(z)/maxf(depth,0.001),0.0,1.0)
	var edge: float=(size.x*(1.0+breadth)+radius)*sqrt(maxf(0.0,1.0-ratio*ratio))
	return maxf(0.0,edge-delta.dot(right)*side) if ratio<1.0 else 0.0

# Soft squared penalty on the actual solved arm segments. The shoulder
# attachment itself is excluded because it belongs inside the deltoid.
static func arm_penalty(socket: Vector3, arm: PackedVector3Array, palm_axis: Vector3, palm_length: float, shoulder: Vector3, up: Vector3, right: Vector3, back: Vector3, side: float, shape: Dictionary) -> float:
	var sum: float=0.0
	var growth: float=float(shape.growth)
	var radius: float=float(shape.radius)
	var breadth: float=float(shape.breadth)
	var density: float=float(shape.density)
	for fraction in [0.55,0.75,1.0]:
		var d: float=lateral_push(socket.lerp(arm[0],float(fraction)),shoulder,up,right,back,side,growth,radius,breadth,density)
		sum+=d*d
	for fraction in [0.25,0.5,0.75,1.0]:
		var d: float=lateral_push(arm[0].lerp(arm[1],float(fraction)),shoulder,up,right,back,side,growth,radius,breadth,density)
		sum+=d*d
	var palm: Vector3=arm[1]+palm_axis*palm_length
	var d: float=lateral_push(palm,shoulder,up,right,back,side,growth,0.04,breadth,density)
	return sum+d*d
