extends SceneTree
# Skin cross-section ratios at elbow and wrist on a supported grip.
const Actor=preload("res://athlete.gd")
var failures:=0
func _initialize()->void:call_deferred("_run")
func _run()->void:
	var worst:=[INF,INF]
	for body in [[167,0.0],[178,0.7],[193,1.6]]:
		var a:=Actor.new();root.add_child(a)
		var g:Array=[];g.resize(6);g.fill(body[1]);a.set_height_cm(body[0]);a.walk(0,0,g)
		var m=a.anatomical_model
		var verts:PackedVector3Array=m.source_body_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var rings:={}
		for b:int in [2,3,8,9]:
			rings[b]=[]
			for i in m.base_vertices.size():
				var wa:=0.0;var wb:=0.0
				for j in 4:
					var bid:int=m.bone_indices[i*4+j];var w:float=m.bone_weights[i*4+j]
					if bid==b:wa+=w
					if bid==b+1:wb+=w
				if minf(wa,wb)<0.25 or wa+wb<0.92:continue
				rings[b].append([verts[i],wa,wb])
			if rings[b].size()<8:failures+=1;push_error("Too few anatomical samples "+str(b))
		for ex in [5,32,33]:
			a.walk(0,0,g)
			var ratio:=[INF,INF]
			for frame in 91:
				var p:=0.5-0.5*cos(TAU*maxf(0,float(frame-18))/72.0)
				a.pose(ex,p,0.02,0.98,25.0 if ex==5 else 0.0,g,0,false,1,1.0/60,ex,1.4)
				if frame<18:continue
				for b:int in [2,3,8,9]:
					var u:Transform3D=m.rig.get_bone_global_pose(b)*m.binds.get_bind_pose(b)
					var v:Transform3D=m.rig.get_bone_global_pose(b+1)*m.binds.get_bind_pose(b+1)
					# Compare the two rigidly transformed material offsets. A damaged
					# blend cancels them; joint translation cannot conceal this.
					var sum:=0.0;var num:=0
					for entry in rings[b]:
						var off:Vector3=entry[0]-m.rest_a[b+1]
						var axis:Vector3=m.rest_a[b].direction_to(m.rest_a[b+1]);off=off.slide(axis)
						if off.length()<0.003:continue
						var d:Vector3=((u.basis*off)*entry[1]+(v.basis*off)*entry[2])/(entry[1]+entry[2])
						sum+=d.length()/off.length();num+=1
					var joint:=0 if b in [2,8] else 1
					ratio[joint]=minf(ratio[joint],sum/maxi(1,num))
			for j in 2:worst[j]=minf(worst[j],ratio[j])
			print("Support skin height=",body[0]," ex=",ex," min elbow/wrist radii=",ratio)
		a.free()
	if worst[0]<0.70 or worst[1]<0.62:failures+=1;push_error("Support surface loses limb volume "+str(worst))
	print("Support skin errors=",failures);quit(0 if failures==0 else 1)
