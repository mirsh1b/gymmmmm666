extends SceneTree
# Diagnostic, real original mesh/rig/shoes on the visible floor plane, unrelated to gameplay collision.
const Athlete=preload("res://athlete.gd")
func _initialize()->void:call_deferred("run")
var faces:Array[AABB]=[]
func run()->void:
	var gym:=preload("res://workout_park.gd").new()
	# Headless MultiMesh may discard transforms after upload. Inspect the
	# actual production transforms emitted for the renderer before upload.
	gym.build_floor_mats()
	var layout=preload("res://station_layout.gd");var anchor:Vector3=layout.FLOOR_POINTS[0];var center:Vector3=anchor+layout.FLOOR_MAT_OFFSET
	var mesh:Mesh=gym.resource_pool.mesh_for("box",0)
	for row:Array in gym.batches["box:0"]:
		var t:Transform3D=row[0]
		if Vector2(t.origin.x-center.x,t.origin.z-center.z).length()<=1.55:faces.append(t*mesh.get_aabb())
	if faces.size()!=5:push_error("Expected actual mat and its four edge strips, got "+str(faces));quit(2);return
	print("RENDER_MAT ",faces)
	var a:=Athlete.new();root.add_child(a)
	a.position=anchor
	var body=a.anatomical_model;var data=body.shoes.mesh.surface_get_arrays(0)
	var pos:PackedVector3Array=data[Mesh.ARRAY_VERTEX];var bone:PackedInt32Array=data[Mesh.ARRAY_BONES]
	var verts:Dictionary={7:PackedVector3Array(),13:PackedVector3Array()}
	for i in pos.size():verts[bone[i*4]].append(pos[i])
	var bounds:Dictionary={}
	for b:int in [7,13]:
		var cuts:PackedVector3Array=verts[b];var bb:=AABB(cuts[0],Vector3.ZERO)
		for v:Vector3 in cuts:bb=bb.expand(v)
		bounds[b]=bb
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
							var box_world:AABB=tr*bounds[b]
							var simple:=faces[0].position.x<=box_world.position.x and faces[0].end.x>=box_world.end.x and faces[0].position.z<=box_world.position.z and faces[0].end.z>=box_world.end.z
							if simple:
								for j in range(1,faces.size()):
									var o:AABB=faces[j]
									if box_world.position.x<=o.end.x and box_world.end.x>=o.position.x and box_world.position.z<=o.end.z and box_world.end.z>=o.position.z:simple=false;break
							var current_origin:Vector3=body.rig.global_transform*body.rig.get_bone_global_pose(b).origin
							for vertex:Vector3 in verts[b]:
								var world:Vector3=tr*vertex;var yy:=world.y
								if simple:yy-=faces[0].end.y
								else:
									for box:AABB in faces:
										if world.x >= box.position.x and world.x <= box.end.x and world.z >= box.position.z and world.z <= box.end.z:yy=minf(yy,world.y-box.end.y)
								if yy<floor_y:
									floor_y=yy;witness_bone=b;foot_origin=current_origin
						if floor_y<min_height:min_height=floor_y;worst=[cm,hz,ph,k,witness_bone,foot_origin.y]
						if floor_y < -.009:contact_count+=1
						if k==n:end_range=[minf(end_range[0],floor_y),maxf(end_range[1],floor_y)]
						frames+=1
		actual[str(ex)]={"minimum_sole_y":min_height,"below_9mm":contact_count,"all_frames":frames,"worst":worst,"end_min_max":end_range}
		if contact_count and "--candidate-guards" in OS.get_cmdline_user_args():bad+=1
	print("MAT_WITNESS ",JSON.stringify(actual));a.free();gym.free();quit(int(bad>0))
