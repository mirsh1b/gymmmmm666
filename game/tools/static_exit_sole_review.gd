extends SceneTree
# Diagnostic, real original mesh/rig/shoes on the visible floor plane, unrelated to gameplay collision.
const Athlete=preload("res://athlete.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
	var a:=Athlete.new();root.add_child(a)
	var body=a.anatomical_model;var data=body.shoes.mesh.surface_get_arrays(0)
	var pos:PackedVector3Array=data[Mesh.ARRAY_VERTEX];var bone:PackedInt32Array=data[Mesh.ARRAY_BONES]
	var verts:Dictionary={7:PackedVector3Array(),13:PackedVector3Array()}
	for i in pos.size():verts[bone[i*4]].append(pos[i])
	var full:bool="--full" in OS.get_cmdline_user_args()
	var bad:=0
	var actual:={};var muscle:Array=[.35,.35,.35,.35,.35,.35]
	for ex:int in [14,15,16]:
		var min_height:=INF;var contact_count:=0;var frames:=0;var worst:=[];var end_range:=[INF,-INF]
		for cm:int in (range(167,196) if full else [167,178,195]):
			a.set_height_cm(cm)
			for hz:float in ([30.,60.,120.] if full else [60.]):
				for ph:float in [.39,1.]:
					var n:=ceili(hz*.62)
					a.walk(0.,0.,muscle);a.pose(ex,ph,0.,1.,0.,muscle,0,false,1.,1./hz,ex)
					for k in range(n+1):
						if k>0:a.pose(ex,0.,0.,1.,0.,muscle,0,false,smoothstep(0.,1.,maxf(0.,1.-k/hz/.62)),1./hz,ex)
						var floor_y:=INF;var witness_bone:=0;var foot_origin:=Vector3.ZERO
						for b:int in [7,13]:
							var tr:Transform3D=body.rig.global_transform*body.rig.get_bone_global_pose(b)*body.binds.get_bind_pose(b)
							var current_origin:Vector3=body.rig.global_transform*body.rig.get_bone_global_pose(b).origin
							for vertex:Vector3 in verts[b]:
								var yy:float=(tr*vertex).y
								if yy<floor_y:
									floor_y=yy;witness_bone=b;foot_origin=current_origin
						if floor_y<min_height:min_height=floor_y;worst=[cm,hz,ph,k,witness_bone,foot_origin.y]
						if floor_y < -.009:contact_count+=1
						if k==n:end_range=[minf(end_range[0],floor_y),maxf(end_range[1],floor_y)]
						frames+=1
		actual[str(ex)]={"minimum_sole_y":min_height,"below_9mm":contact_count,"all_frames":frames,"worst":worst,"end_min_max":end_range}
		if contact_count and "--candidate-guards" in OS.get_cmdline_user_args():bad+=1
	print("SOLE_WITNESS ",JSON.stringify(actual));a.free();quit(int(bad>0))
