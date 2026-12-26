extends RefCounted
# Stable IDs for players, remote occupancy and future NPCs.
const TYPES = [0,5,6,0,5,6,0,5,6,22,22,22,0,5,0,5,23,24,28]
const CENTERS = [Vector3(0,0,0), Vector3(2.75,0,0), Vector3(-3.7,0,-16.2), Vector3(-5.5,0,0), Vector3(-9.7,0,0), Vector3(-3.7,0,-7.9), Vector3(7.5,0,0), Vector3(11,0,0), Vector3(-3.7,0,-12.4), Vector3(9.4,0,-7.5), Vector3(9.4,0,-11), Vector3(9.4,0,-14.5), Vector3(-9,0,6.6), Vector3(-5,0,8), Vector3(7.6,0,6.6), Vector3(11,0,7.5), Vector3(2.9,0,-15), Vector3(2.9,0,-9.6), Vector3(-15.8,0,3.5)]
const NUMBERS = [1,1,1,2,2,2,3,3,3,1,2,3,4,4,5,5,1,1,1]
const FLOOR_POINTS = [Vector3(-2.7,0,5.2), Vector3(0,0,5.2), Vector3(2.7,0,5.2), Vector3(-2,0,9.2), Vector3(1.2,0,9.2)]
# Floor pose origin is near the palms, not the middle of the body.
const FLOOR_MAT_OFFSET=Vector3(0,0,0.70)
const FLOOR_MAT_SIZE=Vector2(1.55,3.0)
const REACH = 1.65

static func station_type(id: int) -> int:
	return int(TYPES[id]) if id >= 0 and id < TYPES.size() else -1

static func center(id: int) -> Vector3:
	return CENTERS[id] if id >= 0 and id < CENTERS.size() else Vector3.ZERO

static func number(id: int) -> int:
	return int(NUMBERS[id]) if id>=0 and id<NUMBERS.size() else 0

static func rack_index(id: int) -> int:
	return number(id)-1 if station_type(id)==6 else -1

static func nearest(p: Vector3, required_type: int = -1) -> int:
	var result := -1
	var closest := REACH
	for id in range(CENTERS.size()):
		if required_type >= 0 and station_type(id) != required_type:
			continue
		var point := center(id)
		var d := Vector2(p.x-point.x,p.z-point.z).length()
		if d < closest:
			result = id
			closest = d
	return result

static func family(ex:int) -> int:
	if ex in [0,2,3,4,7,8,9,10,11,12,13,17,18,19,20,21]: return 0
	if ex in [5,34,35,36]: return 5
	if ex in [6,22,23]: return ex
	if ex>=24 and ex<=27: return 24
	if ex>=28 and ex<=33: return 28
	return -1

static func remote_station(snapshot: Array) -> int:
	if snapshot.size() != 19 or int(snapshot[4]) != 1:
		return -1
	var ex := int(snapshot[5])
	var kind := family(ex)
	if kind < 0:
		return -1
	return nearest(Vector3(float(snapshot[0]),0,float(snapshot[2])),kind)

static func blocked(p: Vector3) -> bool:
	# Conservative broad phase: every existing post and bench rectangle is
	# strictly inside these bounds. Keep the original narrow phase unchanged.
	if p.x < -18.0 or p.x > 12.5 or p.z < -17.5 or p.z > 9.5:
		return false
	for id in range(CENTERS.size()):
		var local: Vector3=p-CENTERS[id]
		if absf(local.x)>2.0 or absf(local.z)>1.25:
			continue
		match TYPES[id]:
			0:
				for x in [-1.22,1.22]:
					if Vector2(local.x-float(x),local.z).length()<0.25:
						return true
			5:
				for x in [-0.35,0.35]:
					for z in [-0.8,0.9]:
						if Vector2(local.x-float(x),local.z-float(z)).length()<0.25:
							return true
			22:
				for x in [-0.86,0.86]:
					for z in [-0.54,0.82]:
						if Vector2(local.x-float(x),local.z-float(z)).length()<0.22:
							return true
			23:
				if absf(local.x)<0.48 and local.z> -0.75 and local.z<0.82:
					return true
			24:
				if absf(local.x)<0.40 and absf(local.z-0.15)<0.90:
					return true
				if absf(local.x+1.35)<0.35 and absf(local.z)<1.02:
					return true
			28:
				if absf(absf(local.x)-1.65)<0.22 and absf(local.z)<0.24:
					return true
			6:
				for x in [-0.76,0.76]:
					if Vector2(local.x-float(x),local.z+0.42).length()<0.25:
						return true
				if absf(local.x)<0.36 and absf(local.z-0.15)<0.90:
					return true
	return false
