extends RefCounted
## Opt-in Godot viewport occlusion, without enabling CPU occlusion on an
## open plaza blindly. Only complete real masonry slabs may obscure scenery.
## Glass panels, their sills, fences, door openings and tree crowns never do.
static func wall_transforms(geometry:Dictionary)->Array[Transform3D]:
	var walls:Array[Transform3D]=[]
	for pair in geometry.get("brick:0",[]):
		var t:Transform3D=pair[0]
		var size:=t.basis.get_scale().abs()
		if size.y<2.8 or maxf(size.x,size.z)<3.0 or minf(size.x,size.z)>0.65:
			continue
		# Each box is inset on every axis. Its silhouette always lies inside
		# the visible masonry even near a doorway/corner at oblique angles.
		var reduced:Vector3=size-Vector3(0.08,0.12,0.08)
		if minf(reduced.x,reduced.z)<=0.02:continue
		walls.append(Transform3D(t.basis.orthonormalized().scaled_local(reduced),t.origin))
	return walls

static func install(parent:Node3D,geometry:Dictionary)->int:
	var count:=0
	var cube:=BoxOccluder3D.new()
	cube.size=Vector3.ONE
	for transform in wall_transforms(geometry):
		var wall:=OccluderInstance3D.new()
		wall.name="SolidMasonry%d"%count
		wall.occluder=cube
		parent.add_child(wall)
		wall.transform=transform
		count+=1
	return count
