extends RefCounted
# Stable IDs for players, remote occupancy and future NPCs.
const TYPES = [0,5,6,0,5,6,0,5,6,22,22,22]
const CENTERS = [Vector3(0,0,0), Vector3(2.75,0,0), Vector3(-3.7,0,0.6), Vector3(0,0,-8.5), Vector3(2.75,0,-8.5), Vector3(-3.7,0,-7.9), Vector3(0,0,-13), Vector3(2.75,0,-13), Vector3(-3.7,0,-12.4), Vector3(9.4,0,-7.5), Vector3(9.4,0,-11), Vector3(9.4,0,-14.5)]
const SECOND_ROW = Vector3(0,0,-8.5)
const THIRD_ROW = Vector3(0,0,-13)
const FLOOR_POINTS = [Vector3(-2,0,1.5), Vector3(1,0,1.5), Vector3(5,0,-10.5)]
# Floor pose origin is near the palms, not the middle of the body.
const FLOOR_MAT_OFFSET=Vector3(0,0,0.70)
const FLOOR_MAT_SIZE=Vector2(1.55,3.0)
const REACH = 1.65

static func station_type(id: int) -> int:
	return int(TYPES[id]) if id >= 0 and id < TYPES.size() else -1

static func center(id: int) -> Vector3:
	return CENTERS[id] if id >= 0 and id < CENTERS.size() else Vector3.ZERO

static func number(id: int) -> int:
	return id-8 if id>=9 else floori(float(id)/3.0)+1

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

static func remote_station(snapshot: Array) -> int:
	if snapshot.size() != 19 or int(snapshot[4]) != 1:
		return -1
	var ex := int(snapshot[5])
	var kind := 0 if ex in [0,2,3,4,7,8,9,10,11,12,13,17,18,19,20,21] else ex if ex in [5,6,22] else -1
	if kind < 0:
		return -1
	return nearest(Vector3(float(snapshot[0]),0,float(snapshot[2])),kind)

static func blocked(p: Vector3) -> bool:
	# Conservative broad phase: every existing post and bench rectangle is
	# strictly inside these bounds. Keep the original narrow phase unchanged.
	if p.x < -6.0 or p.x > 11.0 or p.z < -15.5 or p.z > 2.0:
		return false
	for id in range(CENTERS.size()):
		var local: Vector3=p-CENTERS[id]
		if absf(local.x)>1.5 or absf(local.z)>1.2:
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
			6:
				for x in [-0.76,0.76]:
					if Vector2(local.x-float(x),local.z+0.42).length()<0.25:
						return true
				if absf(local.x)<0.36 and absf(local.z-0.15)<0.90:
					return true
	return false
