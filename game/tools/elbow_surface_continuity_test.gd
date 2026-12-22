extends SceneTree
## Evaluate posed linear-blend mesh, not just the IK target. The test samples
## real vertices when upper arm and forearm have comparable blend weights.
const Actor=preload("res://athlete.gd")
const Profile=preload("res://anatomical_physique.gd")
var failures:=0
func _initialize()->void:call_deferred("_run")

func elbow_radius(m,b:int)->Vector2:
	var upper:Transform3D=m.rig.get_bone_global_pose(b)*m.binds.get_bind_pose(b)
	var lower:Transform3D=m.rig.get_bone_global_pose(b+1)*m.binds.get_bind_pose(b+1)
	var pivot:Vector3=m.rig.get_bone_global_pose(b+1).origin
	var axis:Vector3=pivot.direction_to(m.rig.get_bone_global_pose(b+2).origin)
	var rest_dir:Vector3=m.rest_a[b].direction_to(m.rest_b[b])
	var spans:=Vector2.ZERO;var n:=0
	var vertices:PackedVector3Array=m.body.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for i in m.base_vertices.size():
		var w:=0.0;var v:=0.0
		for j in 4:
			var id:int=m.bone_indices[i*4+j]
			if id==b:w+=m.bone_weights[i*4+j]
			elif id==b+1:v+=m.bone_weights[i*4+j]
		if minf(w,v)<0.37 or w+v<0.999:continue
		var point:=upper*vertices[i]*w+lower*vertices[i]*v-pivot
		var rest:Vector3=vertices[i]-m.rest_a[b+1]
		spans+=Vector2(point.slide(axis).length(),rest.slide(rest_dir).length());n+=1
	if n<12:failures+=1;push_error("Insufficient mixed elbow topology")
	return spans/maxf(n,1)
func _run()->void:
	for cm:int in [167,195]:
		var a:=Actor.new();root.add_child(a)
		var m=a.anatomical_model
		var g:Array=[1.6,1.6,1.6,1.6,1.6,1.6]
		a.set_height_cm(cm);m.set_physique(Profile.clean({"fat":14.0,"tone":3},g),g);a.walk(0,0,g)
		for ph:float in [0.0,0.22,0.63,1.0,0.18,0.0]:
			for i in 12:a.pose(0,ph,0,1.0,15.0,g,0,false,1.0,1.0/60,0,1.08)
			for b:int in [2,8]:
				var ring:=elbow_radius(m,b)
				var limit:=0.64 if ph<=0.22 else 0.43
				if ring.x<limit*ring.y or not ring.is_finite():
					failures+=1;push_error("Elbow skin collapsed in pull: %s, %s, %s, %s"%[cm,ph,b,ring])
				print("height=",cm," phase=",ph," side=",b," radius posed/rest mm=",ring*1000)
		a.free()
	print("Elbow surface errors=",failures);quit(0 if failures==0 else 1)
