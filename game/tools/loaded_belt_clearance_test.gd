extends SceneTree
# Skin vertices, belt eyes, gravity and plate bore in one physical space.
# Signed cylinder distance is negative *inside* the disc. Measuring a
# capsule centre or the chain's old decorative rod cannot detect thigh clips.
const Athlete=preload("res://athlete.gd")
const Body=preload("res://anatomical_physique.gd")
var errors:=0
var min_gap:=INF
var min_wire:=INF
var negatives:=0
var samples:=0
var vertices_checked:=0
func _initialize()->void:call_deferred("_run")
func ck(ok:bool,msg:String)->void:
	if not ok:
		errors+=1
		if errors<=8:push_error(msg)
func _run()->void:
	var a:=Athlete.new();root.add_child(a)
	for body in [[167,0.,10.0],[178,.7,14.0],[193,1.6,24.]]:
		var g:Array=[];g.resize(6);g.fill(body[1])
		a.set_height_cm(body[0]);var m=a.anatomical_model;m.set_physique(Body.clean({"fat":body[2]},g),g);a.walk(0,0,g)
		var ars:Array=m.source_body_mesh.surface_get_arrays(0)
		var vs:PackedVector3Array=ars[Mesh.ARRAY_VERTEX];var vi:=PackedInt32Array()
		for i in vs.size():
			# Include the gluteal fold and hip crease as well as both legs.
			if vs[i].y>0.14 and vs[i].y<m.rest_a[0].y+0.024 and absf(vs[i].x)<0.39:vi.append(i)
		for ex in [0,5,29]:
			for mass:float in [2.5,25.0,80.0]:
				a.walk(0,0,g)
				for k in 85:
					var ph:=0.5-0.5*cos(TAU*maxf(0,float(k-12))/72.0)
					a.pose(ex,ph,0.07,0.97,mass,g,0,false,1,1.0/60,ex,1.35)
					if k<12 or (k-12)%9!=0:continue
					var belt:=a.dip_belt
					ck(a.hanging.visible and belt.visible and belt.links.multimesh.visible_instance_count>=10,"Belt is not populated")
					ck(belt.route[0].distance_to(belt.anchor(0))<0.00001 and belt.route[-1].distance_to(belt.anchor(1))<0.00001,"Loose belt eye")
					var xforms:Array[Transform3D]=[]
					for b in m.rig.get_bone_count():xforms.append(m.rig.get_bone_global_pose(b)*m.binds.get_bind_pose(b))
					var inv:=a.hanging.transform.affine_inverse()
					var extent:=0.0;var radius:=0.0
					for plate in a.hang_plates:
						if not plate.visible:continue
						radius=maxf(radius,plate.mesh.get_aabb().size.x*0.5)
						extent=maxf(extent,-plate.position.z+plate.mesh.get_aabb().size.y*0.5)
					ck(radius>0.07 and extent>0.01,"Loaded plates have no physical area")
					var bore:Vector3=a.hanging.transform*Vector3(0,0,a.chain.position.z)
					ck(bore.distance_to((belt.route[1]+belt.route[2])*0.5)<0.00001,"Chain did not pass through middle of bore")
					var worst:=INF
					var wire_gap:=INF
					# First 6 cm after either eye are intentional fastening/cloth
					# contact. The remaining hanging spans must clear the leg skin.
					var branches:=[[belt.route[0].move_toward(belt.route[1],0.06/a.stature_scale),belt.route[1]],[belt.route[-1].move_toward(belt.route[-2],0.06/a.stature_scale),belt.route[-2]]]

					for i:int in vi:
						var point:=Vector3.ZERO
						for j in 4:
							var w:float=m.bone_weights[4*i+j]
							if w>0:point+=(xforms[m.bone_indices[4*i+j]]*vs[i])*w
						for pair in branches:
							var direction:Vector3=pair[1]-pair[0]
							var dist:=point.distance_to(Vector3(pair[0])+direction*clampf((point-Vector3(pair[0])).dot(direction)/direction.length_squared(),0,1))*a.stature_scale-0.0105
							wire_gap=minf(wire_gap,dist)
						point=inv*point
						var d:=Vector2(Vector2(point.x,point.y).length()-radius,absf(point.z+extent*0.5)-extent*0.5)
						worst=minf(worst,minf(maxf(d.x,d.y),0.0)+d.max(Vector2.ZERO).length())
					ck(worst>=0.003,"Skin reaches disc at ex=%d height=%s mass=%s phase=%.2f clearance=%.3f"%[ex,body[0],mass,ph,worst])
					if wire_gap<0:negatives+=1
					ck(wire_gap>=0.001,"External chain intersects leg: %.4f metres"%wire_gap)
					min_wire=minf(min_wire,wire_gap)
					min_gap=minf(min_gap,worst);vertices_checked+=vi.size();samples+=1
	a.walk(1.0/60,0,[0,0,0,0,0,0])
	ck(not a.hanging.visible and not a.dip_belt.visible,"Belt visible after returning to walk")
	print("External chain minimum clearance m=",min_wire," contacts=",negatives)
	print("Physical belt: actual skinned vertices=",vertices_checked," poses=",samples," minimum disc-to-skin m=",min_gap," errors=",errors)
	a.free();quit(0 if errors==0 else 1)
