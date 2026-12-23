extends SceneTree
# Skin vertices, not capsule approximations, against the physical ends of the bells.
# Do not test fingers or forearms here: contact between the hands and the implement is intentional.
const A=preload("res://athlete.gd")
const Morph=preload("res://anatomical_physique.gd")
var bad:=0
var samples:=0
var vertices:=0
func _initialize()->void:call_deferred("run")
func run()->void:
	var a:=A.new();root.add_child(a)
	for body in [[167,.1,9.],[178,.6,15.],[195,1.5,26.]]:
		var g:Array=[];g.resize(6);g.fill(body[1])
		a.set_height_cm(body[0]);var m=a.anatomical_model;m.set_physique(Morph.clean({"fat":body[2]},g),g);a.walk(0.,0.,g)
		var ars:Array=m.source_body_mesh.surface_get_arrays(0);var vs:PackedVector3Array=ars[Mesh.ARRAY_VERTEX]
		var vi:=PackedInt32Array()
		for i in vs.size():
			var best:=-1.;var dominant:=-1
			for b in 4:
				if float(m.bone_weights[4*i+b])>best:best=float(m.bone_weights[4*i+b]);dominant=m.bone_indices[4*i+b]
			if dominant in [0,1,5,6,7,11,12,13]:vi.append(i)
		for ex in [24,25,26,27]:
			var worst:=INF;var worst_phase:=0.;var worst_kg:=0.;var worst_vertex:=0
			for kg:float in [2.,50.,100.]:
				a.walk(.016,0.,g)
				for k in 25:a.pose(ex,0.,0.,1.,kg,g,0,false,1.,1./60,ex,1.4)
				for f in 11:
					var ph:=float(f)*.1
					a.pose(ex,ph,0.,1.,kg,g,0,false,1.,1./60,ex,1.4)
					var bones:Array[Transform3D]=[]
					for b in m.rig.get_bone_count():bones.append(m.rig.get_bone_global_pose(b)*m.binds.get_bind_pose(b))
					var data:Array=[]
					for i in (1 if ex==27 else 2):
						for j in 2:
							var head:MeshInstance3D=a.hand_equipment.db[i].get_node("BellHead%d"%j)
							var cm:=head.mesh as CylinderMesh
							data.append([head.global_transform.affine_inverse()*a.global_transform,cm.top_radius,cm.height*.5])
					for i:int in vi:
						var x:=Vector3.ZERO
						for j in 4:
							var w:float=m.bone_weights[4*i+j]
							if w>0.:x+=(bones[m.bone_indices[4*i+j]]*vs[i])*w
						for entry in data:
							var h:Vector3=entry[0]*x
							var d:=Vector2(Vector2(h.x,h.z).length()-float(entry[1]),absf(h.y)-float(entry[2]))
							var sd:=minf(maxf(d.x,d.y),0.)+d.max(Vector2.ZERO).length()
							if sd<worst:worst=sd;worst_phase=ph;worst_kg=kg;worst_vertex=i
					samples+=1;vertices+=vi.size()
			print("SKIN_BELL ",body[0]," ex=",ex," min=",worst," at kg=",worst_kg," phase=",worst_phase," rest vertex=",vs[worst_vertex])
			if worst<.002:bad+=1;push_error("Casting reached actual body surface")
	a.free();print("BELL_SKIN ",samples," poses, ",vertices," body vertices, ",bad," failures")
	quit(1 if bad else 0)
