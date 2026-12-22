extends RefCounted
## Actor pose is in rig coordinates. Use its transform including stature,
## animation and rotation, not a constant point above the station marker.
static func joint(actor,key:String,fallback:Vector3)->Vector3:
	var p:Variant=actor.last_pose.get(key)
	return actor.to_global(p if p is Vector3 and p.is_finite() else fallback)

static func pair(actor,key:String,fallback:Vector3)->Vector3:
	var pts:Variant=actor.last_pose.get(key)
	if pts is Array and pts.size()==2 and pts[0] is Vector3 and pts[1] is Vector3 and pts[0].is_finite() and pts[1].is_finite():
		return actor.to_global((pts[0]+pts[1])*0.5)
	return actor.to_global(fallback)

static func landing(actor,feet:bool)->Vector3:
	if feet:return pair(actor,"ankles",Vector3(0,0.07,0))
	var hip:=joint(actor,"hip",Vector3.UP)
	var shoulder:=joint(actor,"shoulder",Vector3.UP*1.40)
	return hip if hip.y<shoulder.y else shoulder
