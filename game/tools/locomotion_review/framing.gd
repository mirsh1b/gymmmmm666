extends RefCounted
## Choose one unobstructed lens direction for an entire take. The avatar, all
## 30 residents, scenery and shadows remain the actual production scene.
var solids: Array[AABB] = []

func survey(yard:Node3D,residents:Array)->void:
	for child in yard.find_children("*","MeshInstance3D",true,false):
		var node:=child as MeshInstance3D
		if node.mesh and node.is_visible_in_tree():consider(node.global_transform*node.get_aabb())
	for child in yard.find_children("*","MultiMeshInstance3D",true,false):
		var node:=child as MultiMeshInstance3D
		var m:=node.multimesh
		if not m or not m.mesh or not node.is_visible_in_tree():continue
		# A park batch AABB covers a city block; each shape is the real occluder.
		var bounds:=m.mesh.get_aabb()
		for n in m.instance_count:
			consider((node.global_transform*m.get_instance_transform(n))*bounds)
	for resident in residents:
		if is_instance_valid(resident) and resident.is_visible_in_tree():
			var p:Vector3=resident.global_position
			consider(AABB(p-Vector3(.32,0,.32),Vector3(.64,2.1,.64)))

func consider(box:AABB)->void:
	# Ground itself isn't scenery in front of the runner. Thin but high signs,
	# rails, foliage and the upper/lower body of a foreground NPC still count.
	if box.end.y>0.36 and box.position.y<4.2 and box.size.length_squared()>0.008:
		solids.append(box)

func probe_track(shot:String,p:Vector3)->Array[Vector3]:
	# Previsualized track bounds, not substitutions for the game's trajectory.
	var points:Array[Vector3]=[]
	match shot:
		"01_paces":
			for i in 23:points.append(p+Vector3(0,0,-0.46*i))
		"02_direction":
			for shift in [Vector3.ZERO,Vector3(.3,0,0),Vector3(1,0,0),Vector3(.95,0,.55),Vector3(.95,0,1.15),Vector3(.5,0,.35),Vector3(0,0,.85)]:points.append(p+shift)
		"03_steps_jump":
			for i in 16:points.append(p+Vector3(0,0,.42*i))
		"04_bar":
			for i in 7:points.append(p+Vector3(0,0,.15*i-.60))
		"05_ramp":
			for i in 13:points.append(p+Vector3(.34*i,0,0))
	return points

func choose(shot:String,p:Vector3,lens:Vector3,aim:float)->Vector3:
	var track:=probe_track(shot,p)
	var area:=AABB(track[0],Vector3.ZERO)
	for point in track:area=area.expand(point)
	area=area.grow(lens.length()+1.0)
	var near:Array[AABB]=[]
	for box in solids:
		if area.intersects(box):near.append(box.grow(.035))
	var best:=INF
	var result:=lens
	# Prefer the planned side, but a visible shoe/face trumps this preference.
	for deg in [0,-15,15,-30,30,-47,47,-65,65,-85,85,-110,110,-145,145,180]:
		var offset:=lens.rotated(Vector3.UP,deg_to_rad(float(deg)))
		var cost:=absf(float(deg))*.0001
		var right:=Vector3.UP.cross(offset).normalized()
		for point in track:
			var target_y:=aim if shot!="05_ramp" else aim+clampf((point.x-20.85)/2.5,0,1)*.33
			var camera:=Vector3(point.x,target_y,point.z)+offset
			for height in [0.14,.55,1.05,1.62,2.56 if shot=="04_bar" or shot=="03_steps_jump" else 1.80]:
				for side in [-.20,.20]:
					var anchor:=Vector3(point.x,float(height),point.z)+right*float(side)
					for box in near:
						if box.intersects_segment(camera,anchor) is Vector3:
							cost+=1.0;break
			if cost>=best:break
		if cost<best:best=cost;result=offset
		if best==0.0:break
	print("Lens ",shot,": occlusion probes=",floori(best)," offset=",result)
	return result
