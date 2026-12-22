extends SceneTree
# Contact/topology and landmark regression only. Art approval uses paired PNGs.
const Athlete=preload("res://athlete.gd")
const Profile=preload("res://anatomical_physique.gd")
var failures:=0
func ck(value:bool,label:String)->void:
	if not value:failures+=1;push_error(label)
func _initialize()->void:call_deferred("_run")
func section(m,verts:PackedVector3Array,y:float,ids:Array)->Vector2:
	var lo:=Vector2(INF,INF);var hi:=Vector2(-INF,-INF)
	for i in m.base_vertices.size():
		var p:Vector3=m.base_vertices[i]
		if p.x<0.015 or absf(p.y-y)>0.025:continue
		var owner:=0.0
		for j in 4:
			if m.bone_indices[4*i+j] in ids:owner+=m.bone_weights[4*i+j]
		if owner<0.65:continue
		var q:=Vector2(verts[i].x,verts[i].z);lo=lo.min(q);hi=hi.max(q)
	return hi-lo
func _run()->void:
	var a:=Athlete.new();root.add_child(a)
	var m=a.anatomical_model
	var original_count:int=m.rig.get_bone_count();var baseline:=Vector4.ZERO;var previous:=Vector4.ZERO
	for kg in [50,60,70,75,85,100,115,130]:
		var amount:float=(float(kg)-50.0)/50.0;var g:Array=[amount,amount,amount,amount,amount,amount]
		m.set_physique(Profile.clean({"fat":14.0,"tone":3},g),g);a.walk(0.0,0.0,g)
		var data:PackedVector3Array=m.body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var thigh:=section(m,data,0.737,[5,11]);var calf:=section(m,data,0.352,[6,12])
		var widths:=Vector4(thigh.x,thigh.y,calf.x,calf.y)
		ck(widths.is_finite() and m.rig.get_bone_count()==original_count and original_count==44,"Finite original rig")
		ck(m.body.mesh.get_surface_count()==3 and data.size()>=m.base_vertices.size(),"No body mesh or material surface lost")
		if kg==50:baseline=widths
		else:ck(widths.x>=previous.x-0.002 and widths.z>=previous.z-0.002,"Leg silhouette must not shrink as uniform development rises")
		print("kg=",kg," thigh x/depth=",thigh," calf x/depth=",calf)
		previous=widths
	ck(previous.x>baseline.x*1.30 and previous.z>baseline.z*1.19,"Heavy profile visibly widens actual thigh and calf")
	ck(previous.x>previous.z*1.15,"Broad trained thigh above a smaller calf")
	print("Torso/leg landmarks failures=",failures)
	a.queue_free();quit(0 if failures==0 else 1)
