extends SceneTree
const Actor=preload("res://athlete.gd")
const C=preload("res://body_composition.gd")
func _initialize()->void:call_deferred("_probe")
func _probe()->void:
	var obj:=Actor.new();root.add_child(obj);obj.set_height_cm(178);var m=obj.anatomical_model
	var total:=0;var bad:=0;var worst:=0.;var summary:={}
	for ix in [0,6,8]:
		var val:=C.preview_growth(ix);var g:Array=[val,val,val,val,val,val]
		m.set_physique(C.preview_profile(ix,3,178),g);obj.walk(0.,0.,g)
		var data:Array=m.source_body_mesh.surface_get_arrays(0);var vs:PackedVector3Array=data[Mesh.ARRAY_VERTEX];var tris:PackedInt32Array=data[Mesh.ARRAY_INDEX]
		var selected:={};var es:={}
		for i in vs.size():
			var p:Vector3=m.base_vertices[i]
			if absf(p.x)<.09 or absf(p.x)>.27 or p.y<1.24 or p.y>1.47 or p.z>.022:continue
			selected[i]=true
		for k in range(0,tris.size(),3):
			for t in 3:
				var u:=tris[k+t];var v:=tris[k+((t+1)%3)]
				if selected.has(u) and selected.has(v) and vs[u].distance_to(vs[v])>.002:es[Vector2i(mini(u,v),maxi(u,v))]=vs[u].distance_to(vs[v])
		for ex in [0,5,6,26,28,32]:
			var strain:=PackedFloat32Array();var max_hand:=0.;obj.walk(0,0,g)
			for k in 62:
				var p:=.5-.5*cos(TAU*maxf(0,float(k-21))/40.);var mass:=40. if ex==6 else (6. if ex==26 else 0.)
				obj.pose(ex,p,0.,.99,mass,g,0,false,1.,1./60.,ex,1.35)
				if k<21 or (k-21)%5!=0:continue
				var transforms:Array[Transform3D]=[]
				for j in m.rig.get_bone_count():transforms.append(m.rig.get_bone_global_pose(j)*m.binds.get_bind_pose(j))
				var vv:={}
				for i:int in selected:
					var v:=Vector3.ZERO;var weight:=0.
					for j in 4:
						var w:float=m.bone_weights[4*i+j];weight+=w
						if w>0:v+=(transforms[m.bone_indices[4*i+j]]*vs[i])*w
					if not v.is_finite() or absf(weight-1.)>0.00001:bad+=1
					vv[i]=v
				for pair:Vector2i in es:
					var length:float=Vector3(vv[pair.x]).distance_to(vv[pair.y]);var stretch:float=length/es[pair]
					strain.append(stretch);total+=1;worst=maxf(worst,stretch)
				for hand in 2:max_hand=maxf(max_hand,float(m.last_target_errors[hand]))
			strain.sort();var n:=strain.size();summary["%d/%d"%[C.PREVIEW_KG[ix],ex]]=[strain[floori(n*.50)],strain[floori(n*.95)],strain[floori(n*.99)],strain[-1],max_hand]
	var path:=OS.get_environment("DVOR_RIG_EVIDENCE")
	if not path.is_empty():
		var f:=FileAccess.open(path,FileAccess.WRITE);f.store_string(JSON.stringify({"notes":"p50,p95,p99,max edge ratio and max palm IK error","total":total,"bad":bad,"max":worst,"cases":summary},"  "));f.close()
	# Reject a folded pocket at rest that pulls a short skin edge ten times
	# its original length under load. All registered hands remain on target.
	if worst>3.75 or total<280000:bad+=1
	for label:String in summary:
		if summary[label][2]>2.64 or summary[label][4]>.008:bad+=1
	print("Actual rest/posed axillary edges ",total," invalid=",bad," peak=",worst);obj.free();quit(1 if bad else 0)
