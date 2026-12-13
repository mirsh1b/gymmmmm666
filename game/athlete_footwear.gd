extends RefCounted

# A pair of trainers fitted to the two invariant ankle binds. The body mesh,
# its subdivision cache and the poses remain untouched. Both shoes use one
# shared indexed surface; the outfit material belongs to the athlete.
static var _shared: ArrayMesh
# Cross sections in mm: ankle-relative z, half width, upper height above
# the planted sole, centre bias towards the outside of each foot.
const LAST = [
	Vector4(-195.59,  3, 32, -9), Vector4(-194.10, 15, 36, -8),
	Vector4(-189.83, 28, 42, -7),
	Vector4(-176.65, 44, 49, -4), Vector4(-153.00, 52, 55,  0),
	Vector4(-129.00, 54, 60,  3), Vector4(-102.04, 53, 69,  4),
	Vector4( -82.00, 50, 82,  5), Vector4( -62.00, 46, 97,  6),
	Vector4( -46.00, 44,105,  6), Vector4( -34.00, 43, 99,  6),
	Vector4( -18.00, 42, 91,  6), Vector4(   0.00, 43, 87,  5),
	Vector4(  17.00, 42, 92,  4), Vector4(  31.89, 36,100,  3),
	Vector4(  38.00, 30,103,  3), Vector4(  41.03, 23,104,  3),
	Vector4(  43.60, 14,104,  3), Vector4(  44.78,  3,103,  3)
]
# Same seven ground contacts as Athlete.SOLE_PROFILE. Keep the visual sole
# on that lower hull at every toe/heel roll, including the bevels.
const CONTACT = [
	Vector2(-195.59,-69.93),Vector2(-189.83,-71.52),Vector2(-176.65,-72.67),
	Vector2(-102.04,-73.65),Vector2(31.89,-72.11),Vector2(41.03,-69.72),
	Vector2(44.78,-68.55)
]
const CROWN_SEGMENTS = 16
const SOLE_RIM = [Vector2(0.87,0),Vector2(0.97,1.3),Vector2(1.0,4.0),
	Vector2(1.0,7.0),Vector2(0.99,17.0),Vector2(0.97,20.0),Vector2(0.95,21.0)]

static func _floor_mm(z: float) -> float:
	for i in range(1,CONTACT.size()):
		var first: Vector2=CONTACT[i-1]
		var last: Vector2=CONTACT[i]
		if z<=last.x:
			return lerpf(first.y,last.y,inverse_lerp(first.x,last.x,z))
	return CONTACT[-1].y

static func _ring(section: Vector4,side: float) -> PackedVector3Array:
	var ring:=PackedVector3Array()
	var centre:=side*section.w
	var floor_y:=_floor_mm(section.x)
	for edge in SOLE_RIM:
		ring.append(Vector3(centre+section.y*edge.x,floor_y+edge.y,section.x))
	for k in range(1,CROWN_SEGMENTS):
		var angle:=PI*k/CROWN_SEGMENTS
		var dome:=pow(sin(angle),0.72-0.18*smoothstep(-65.0,12.0,section.x))
		var y:=lerpf(floor_y+21.0,section.z-73.65,dome)
		# The toe and heel counters overhang only above the contact bevel.
		var heel:=smoothstep(-18.0,44.78,section.x)
		var toe:=1.0-smoothstep(-195.59,-154.0,section.x)
		var z:=section.x+(heel*19.0-toe*5.5)*smoothstep(13.0,73.0,y-floor_y)
		ring.append(Vector3(centre+section.y*0.95*cos(angle),y,z))
	for i in range(SOLE_RIM.size()-1,-1,-1):
		var edge: Vector2=SOLE_RIM[i]
		ring.append(Vector3(centre-section.y*edge.x,floor_y+edge.y,section.x))
	return ring

static func mesh(rest: PackedVector3Array) -> ArrayMesh:
	if is_instance_valid(_shared):
		return _shared
	var positions:=PackedVector3Array()
	var uv:=PackedVector2Array()
	var uv2:=PackedVector2Array()
	var indices:=PackedInt32Array()
	var bones:=PackedInt32Array()
	var weights:=PackedFloat32Array()
	for bone in [7,13]:
		var side:=signf(rest[bone].x)
		for j in range(LAST.size()):
			var section: Vector4=LAST[j]
			var ring:=_ring(section,side)
			var start:=positions.size()
			var count:=ring.size()
			for i in range(count):
				var p:=ring[i]
				positions.append(rest[bone]+p*0.001)
				uv.append(Vector2(p.x-section.w*side,p.y+73.65))
				# Negative UV2.y encodes the shoe height above its local
				# sole; the source skin uses non-negative growth instead.
				uv2.append(Vector2(p.z,-1.0-(p.y-_floor_mm(section.x))))
				bones.append_array(PackedInt32Array([bone,0,0,0]))
				weights.append_array(PackedFloat32Array([1,0,0,0]))
				if j>0:
					var a:=start+i
					var b:=start+(i+1)%count
					indices.append_array(PackedInt32Array([a-count,a,b-count,b-count,a,b]))
			if j==0 or j==LAST.size()-1:
				# Close each end across the shoe, not with a long fan cutting
				# through its curved heel counter.
				for k in range((count-1)>>1):
					var a:=start+k
					var b:=start+count-1-k
					var cap:=PackedInt32Array([a,a+1,b])
					if b-a>2:
						cap.append_array(PackedInt32Array([a+1,b-1,b]))
					if j>0:
						cap.reverse()
					indices.append_array(cap)
	var normals:=PackedVector3Array()
	normals.resize(positions.size())
	for i in range(0,indices.size(),3):
		var a:=indices[i]
		var b:=indices[i+1]
		var c:=indices[i+2]
		var n:=(positions[c]-positions[a]).cross(positions[b]-positions[a]).normalized()
		normals[a]+=n
		normals[b]+=n
		normals[c]+=n
	for i in range(normals.size()):
		normals[i]=normals[i].normalized()
	var arrays: Array=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=positions
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_TEX_UV]=uv
	arrays[Mesh.ARRAY_TEX_UV2]=uv2
	arrays[Mesh.ARRAY_BONES]=bones
	arrays[Mesh.ARRAY_WEIGHTS]=weights
	arrays[Mesh.ARRAY_INDEX]=indices
	_shared=ArrayMesh.new()
	_shared.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return _shared
