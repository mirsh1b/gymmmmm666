extends SceneTree
# Structural sightlines from the exact anchor used by courtyard_gate_review.
# Native captures still decide appearance and garment continuity.
const Front=preload("res://world/residential_facade.gd")
const Street=preload("res://world/street_court.gd")
class Probe extends RefCounted:
	var parts:Array=[]
	func shape(k:String,p:Vector3,s:Vector3,_t:Color,_a:float=0.,_l:int=0)->void:parts.append([k,p,s])
	func box(p:Vector3,s:Vector3,c:Color,a:float=0.,l:int=0)->void:shape("box",p,s,c,a,l)
	func column(p:Vector3,s:Vector3,c:Color,l:int=0)->void:shape("cylinder",p,s,c,0.,l)
	func shape_transform(_k:String,_t:Transform3D,_c:Color,_l:int=0)->void:pass
func _initialize()->void:
	var probe:=Probe.new();Street.build(probe)
	var ground:Array=[];var doors:=0;var trunks:=0;var front:=AABB()
	for part in probe.parts:
		var s:Vector3=part[2];var p:Vector3=part[1]
		if part[0] in ["ground","asphalt"]:ground.append(AABB(p-s*.5,s))
		if part[0]=="brick":front=AABB(p-s*.5,s)
		if part[0]=="doorsteel" and is_equal_approx(s.y,2.30):doors+=1
		if part[0]=="cylinder":trunks+=1
	var fails:=0
	var ok:bool=doors==12 and trunks==7 and front.position.z>50. and ground.size()==3
	if not ok:fails+=1
	# Both halves of every door are backed by a physical jamb, not painted onto the street.
	for dx in range(-4,5):
		var eye:=Vector3(1.48,1.7,29.)
		var target:=Vector3(-.2+float(dx)*1.,1.5,43.)
		if front.intersects_ray(eye,(target-eye).normalized())==null:fails+=1
	for lane_x:float in [0.,Front.DRIVE_X]:
		for z100 in range(4600,5540,5):
			var reaches:=false
			for surface in ground:
				if lane_x>=surface.position.x and lane_x<=surface.end.x and z100*.01>=surface.position.z and z100*.01<=surface.end.z:reaches=true
			if not reaches:fails+=1
	for i in 19:
		var old:=Vector3(-48.+i*5.2,0,44+sin(i*2.7)*1.5)
		var planted:=Front.south_planting(old)
		var radius:float=(6.5+fposmod(i*1.7,3.5))*.055*.5
		if absf(planted.x-Front.DRIVE_X)-radius<Front.DRIVE_HALF:fails+=1
	print("STREET_COURT doors=",doors/2," garden_trees=",trunks," rays=9 foot_and_drive_samples=376 trees_clear_of_vehicle_cut=19 failures=",fails)
	quit(1 if fails else 0)
