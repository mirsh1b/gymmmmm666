extends RefCounted
## Five fixed locker doors and their attached cabinet in the west hall. The
## indexed PBR mesh (including distance LODs) is baked offline: no surface
## construction, tangents, LOD generation, per-frame scripts, lights or solids.
const BANK=preload("res://assets/hall/locker_bank.res")
static func attach(park,front_x:float)->void:
	var n:=MeshInstance3D.new();n.name="WestHallLockerFronts";n.mesh=BANK
	n.position=Vector3(front_x,0,-15.9);park.add_child(n)
