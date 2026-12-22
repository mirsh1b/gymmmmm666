extends SceneTree
const Stations=preload("res://station_layout.gd")
var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func reference_blocked(p: Vector3) -> bool:
	for id in range(Stations.CENTERS.size()):
		var local:=p-Stations.center(id)
		match Stations.station_type(id):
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
				if Rect2(-0.48,-0.75,.96,1.57).has_point(Vector2(local.x,local.z)) and absf(local.x)<.48 and local.z>-.75: return true
			24:
				if absf(local.x)<.40 and absf(local.z-.15)<.90 or absf(local.x+1.35)<.35 and absf(local.z)<1.02: return true
			28:
				for x in [-1.65,1.65]:
					if absf(local.x-float(x))<.22 and absf(local.z)<.24: return true
			6:
				for x in [-0.76,0.76]:
					if Vector2(local.x-float(x),local.z+0.42).length()<0.25:
						return true
				if absf(local.x)<0.36 and absf(local.z-0.15)<0.90:
					return true
	return false
func _run() -> void:
	var points:=PackedVector3Array()
	var rng:=RandomNumberGenerator.new()
	rng.seed=472
	for i in range(10000):
		points.append(Vector3(rng.randf_range(-38,38),0,rng.randf_range(-36,55)))
	for center in Stations.CENTERS:
		for x in range(-32,33):
			for z in range(-26,27):
				points.append(center+Vector3(x*0.05,0,z*0.05))
	var expected:=PackedByteArray()
	var started:=Time.get_ticks_usec()
	for point in points:
		expected.append(int(reference_blocked(point)))
	var reference_usec:=Time.get_ticks_usec()-started
	started=Time.get_ticks_usec()
	for i in range(points.size()):
		if int(Stations.blocked(points[i]))!=expected[i]:
			failures+=1
			if failures==1:
				push_error("Collision changed at "+str(points[i]))
	var optimized_usec:=Time.get_ticks_usec()-started
	print("Station collision parity: ",points.size()," samples; reference usec=",reference_usec," optimized usec=",optimized_usec," failures=",failures)
	quit(0 if failures==0 else 1)
