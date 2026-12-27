extends Node3D
## Experimental player-only, render-only D7-derived adapter. Never changes the
## 44 gameplay joints, control targets, scores or saves. The explicit test flag
## is required; the ordinary game retains the verified legacy mesh.
const SOURCE_PATH="res://assets/cz_d7/CZ_D7_runtime_candidate.glb"
# Match the D7 source's approximately 47% hip level while retaining every
# actual gameplay foot endpoint, overall stature and upper limb contact.
const HIP_VISUAL_DROP_M:=.105
const GROUPS=["Chest","Back","Shoulders","Abdomen","Biceps","Triceps","Forearms","Legs"]
const Physique=preload("res://anatomical_physique.gd")
var driver
var imported:Node3D
var render_rig:Skeleton3D
var render_meshes:Array[MeshInstance3D]=[]
var shape_mesh:MeshInstance3D
var render_rest:Array[Transform3D]=[]
var targets:Array[Transform3D]=[]
var source_children:Array[PackedInt32Array]=[]
var mapping:Dictionary={}
var face_turn:=Transform3D(Basis(Vector3.UP,PI),Vector3.ZERO)
var last_shape:Array=[]
var valid:=false
var max_primary_origin_error:=0.
var max_target_basis_error:=0.
var max_visual_leg_origin_error:=0.
var max_leg_driver_offset:=0.
var max_leg_stretch:=0.
var visual_leg_points:Dictionary={}
var visual_hip_center:=Vector3.ZERO
var max_rest_origin_error:=0.
var max_rest_basis_error:=0.
var max_bind_frame_error:=0.
var max_relative_frame_error:=0.
var min_rest_determinant:=INF
var max_rest_determinant:=0.0
func basis_delta(a:Basis,b:Basis)->float:
	return maxf(maxf(a.x.distance_to(b.x),a.y.distance_to(b.y)),a.z.distance_to(b.z))
func transform_delta(a:Transform3D,b:Transform3D)->float:
	return maxf(a.origin.distance_to(b.origin),basis_delta(a.basis,b.basis))
func collect(n:Node)->void:
	if n is Skeleton3D:render_rig=n
	if n is MeshInstance3D:
		render_meshes.append(n)
		if n.name.begins_with("CZ • anatomical skin"):shape_mesh=n
	for c in n.get_children():collect(c)
func setup(model)->bool:
	driver=model
	var packed:=load(SOURCE_PATH) as PackedScene
	if packed==null:return false
	imported=packed.instantiate() as Node3D
	if imported==null:return false
	add_child(imported);imported.transform=face_turn;collect(imported)
	if render_rig==null or shape_mesh==null or render_rig.get_bone_count()!=39 or shape_mesh.get_blend_shape_count()!=71 or driver.rig.get_bone_count()!=44:return false
	for i in render_rig.get_bone_count():
		render_rest.append(face_turn*render_rig.get_bone_global_rest(i));source_children.append(render_rig.get_bone_children(i))
	# The production 44-bone driver already uses an independently posed flat
	# bind skeleton. We need the same for the visual copy: hierarchy TRS under
	# a nonuniformly scaled parent cannot represent an arbitrary child rigid
	# frame (it introduces shear). Preserve all global rest frames and original
	# skin inverse binds; only flatten visual bone parenting.
	for i in render_rig.get_bone_count():render_rig.set_bone_parent(i,-1)
	for i in render_rig.get_bone_count():
		render_rig.set_bone_rest(i,face_turn.affine_inverse()*render_rest[i]);render_rig.reset_bone_pose(i)
	render_rig.force_update_all_bone_transforms()
	# Check the complete rest and inverse-bind invariants, not just joint origins.
	for i in render_rig.get_bone_count():
		var actual:Transform3D=face_turn*render_rig.get_bone_global_rest(i)
		max_rest_origin_error=maxf(max_rest_origin_error,actual.origin.distance_to(render_rest[i].origin))
		max_rest_basis_error=maxf(max_rest_basis_error,basis_delta(actual.basis,render_rest[i].basis))
		min_rest_determinant=minf(min_rest_determinant,actual.basis.determinant())
		max_rest_determinant=maxf(max_rest_determinant,actual.basis.determinant())
	max_relative_frame_error=transform_delta(global_transform.affine_inverse()*render_rig.global_transform,face_turn)
	for m in render_meshes:
		max_relative_frame_error=maxf(max_relative_frame_error,transform_delta(render_rig.global_transform.affine_inverse()*m.global_transform,Transform3D.IDENTITY))
		if m.skin==null:return false
		for j in m.skin.get_bind_count():
			var b:int=m.skin.get_bind_bone(j)
			if b<0:b=render_rig.find_bone(m.skin.get_bind_name(j))
			if b<0:return false
			max_bind_frame_error=maxf(max_bind_frame_error,transform_delta(render_rig.get_bone_global_rest(b)*m.skin.get_bind_pose(j),Transform3D.IDENTITY))
	print("CZ_D7_REST_GUARD origin=",max_rest_origin_error," basis=",max_rest_basis_error," det=",min_rest_determinant,"..",max_rest_determinant," bind=",max_bind_frame_error," relative=",max_relative_frame_error)
	if maxf(maxf(max_rest_origin_error,max_rest_basis_error),maxf(max_bind_frame_error,max_relative_frame_error))>.0005:return false
	targets.resize(render_rest.size())
	# Source faces +Z, game faces -Z. After the rigid yaw the source L is
	# negative X, so match by transformed side, never by label alone.
	for pair in [["L",2,5,14],["R",8,11,29]]:
		var side:String=pair[0];var arm:int=pair[1];var leg:int=pair[2];var finger:int=pair[3]
		for k in range(3):mapping[render_rig.find_bone(["UpperArm","Forearm","Hand"][k]+"."+side)]=arm+k
		for k in range(3):mapping[render_rig.find_bone(["Thigh","Shin","Foot"][k]+"."+side)]=leg+k
		for digit in range(5):
			for seg in range(2):mapping[render_rig.find_bone(["Thumb","Index","Middle","Ring","Little"][digit]+"_0"+str(seg+1)+"."+side)]=finger+digit*3+seg
	if mapping.has(-1) or mapping.size()!=32:return false
	for m in render_meshes:m.custom_aabb=AABB(Vector3(-2,-1,-2),Vector3(4,5,4))
	valid=true
	update_from_driver()
	if not valid:return false
	# Hide only the legacy body render surface. Driver skeleton and its
	# original gameplay tools, including footwear, stay alive.
	driver.body.layers=0
	if is_instance_valid(driver.head_accessories):driver.head_accessories.visible=false
	print("CZ_D7_ACTIVE render_bones=",render_rig.get_bone_count()," player_driver=",driver.rig.get_bone_count()," shapes=",shape_mesh.get_blend_shape_count()," meshes=",render_meshes.size())
	return true
func source_id(n:String)->int:return render_rig.find_bone(n)
func driver_basis(i:int,control:int)->Basis:
	var src:Basis=render_rest[i].basis.orthonormalized()
	var neutral:Basis=driver.rig.get_bone_rest(control).basis.orthonormalized()
	var current:Basis=driver.rig.get_bone_global_pose(control).basis.orthonormalized()
	# Preserve source roll relative to the legacy anatomical rest axes, but
	# force the rendered longitudinal axis to the live gameplay control.
	var aligned:=Basis(Quaternion(src.y.normalized(),neutral.y.normalized()))*src
	return (current*neutral.transposed()*aligned).orthonormalized()
func prepare_visual_legs(up:Vector3)->void:
	visual_leg_points.clear()
	max_leg_driver_offset=0.;max_leg_stretch=0.
	visual_hip_center=Vector3.ZERO
	for control in [5,11]:
		var side:String="L" if control==5 else "R"
		var h0:Vector3=driver.rig.get_bone_global_pose(control).origin
		var k0:Vector3=driver.rig.get_bone_global_pose(control+1).origin
		var ankle:Vector3=driver.rig.get_bone_global_pose(control+2).origin
		# Lower the visual hip with the anatomical torso, not the world, so
		# bench and floor positions retain the intended longitudinal motion.
		# Keep the real ankle/sole target and bend plane; solve a shorter
		# source-proportioned chain rather than scaling the rendered actor.
		var hip:Vector3=h0-up*HIP_VISUAL_DROP_M
		var delta:Vector3=ankle-hip
		var distance:float=maxf(delta.length(),.0001)
		var axis:Vector3=delta/distance
		var pole:Vector3=k0-hip-axis*(k0-hip).dot(axis)
		if pole.length_squared()<.000001:
			pole=driver.rig.get_bone_global_pose(control).basis.z
			pole-=axis*pole.dot(axis)
		if pole.length_squared()<.000001:
			pole=axis.cross(Vector3.RIGHT)
		pole=pole.normalized()
		var src_thigh:float=render_rest[source_id("Thigh."+side)].origin.distance_to(render_rest[source_id("Shin."+side)].origin)
		var src_shin:float=render_rest[source_id("Shin."+side)].origin.distance_to(render_rest[source_id("Foot."+side)].origin)
		var old_thigh:float=driver.rig.get_bone_rest(control).origin.distance_to(driver.rig.get_bone_rest(control+1).origin)
		var old_shin:float=driver.rig.get_bone_rest(control+1).origin.distance_to(driver.rig.get_bone_rest(control+2).origin)
		var total:float=maxf(old_thigh+old_shin-HIP_VISUAL_DROP_M,distance+.004)
		var thigh_length:float=total*src_thigh/(src_thigh+src_shin)
		var shin_length:float=total-thigh_length
		var along:float=(thigh_length*thigh_length-shin_length*shin_length+distance*distance)/(2.*distance)
		var bend:float=sqrt(maxf(0.,thigh_length*thigh_length-along*along))
		var knee:Vector3=hip+axis*along+pole*bend
		visual_leg_points[control]=hip;visual_leg_points[control+1]=knee;visual_leg_points[control+2]=ankle
		visual_hip_center+=hip*.5
		max_leg_driver_offset=maxf(max_leg_driver_offset,maxf(hip.distance_to(h0),knee.distance_to(k0)))
		max_leg_stretch=maxf(max_leg_stretch,maxf(hip.distance_to(knee)/src_thigh,knee.distance_to(ankle)/src_shin))
func primary(i:int,control:int)->Transform3D:
	var current:Transform3D=driver.rig.get_bone_global_pose(control)
	if control in [5,6,11,12]:
		var origin:Vector3=visual_leg_points[control]
		var delta:Vector3=visual_leg_points[control+1]-origin
		var frame:Basis=driver_basis(i,control)
		frame=Basis(Quaternion(frame.y.normalized(),delta.normalized()))*frame
		var child:int=source_children[i][0]
		var source_length:float=render_rest[child].origin.distance_to(render_rest[i].origin)
		frame.y*=clampf(delta.length()/source_length,.67,1.35)
		return Transform3D(frame,origin)
	# Only the two fitted feet: their rest mesh now lies in the same
	# neutral last as the legacy shoes, so use exactly the shoe's rigid
	# control rotation delta. No hidden geometry or independent foot roll.
	if control in [7,13]:
		var shoe_rest:Basis=driver.rig.get_bone_rest(control).basis.orthonormalized()
		var source_frame:Basis=render_rest[i].basis.orthonormalized()
		return Transform3D(current.basis.orthonormalized()*shoe_rest.transposed()*source_frame,current.origin)
	var frame:=driver_basis(i,control)
	var children:PackedInt32Array=source_children[i]
	if children.size()>0:
		var child:int=children[0]
		if mapping.has(child) and int(mapping[child])==control+1:
			var src_len:float=render_rest[child].origin.distance_to(render_rest[i].origin)
			var dst_len:float=driver.rig.get_bone_global_pose(control+1).origin.distance_to(current.origin)
			if src_len>.0001:frame.y*=clampf(dst_len/src_len,.67,1.35)
	return Transform3D(frame,current.origin)
func update_from_driver()->void:
	if not valid:return
	driver.rig.force_update_all_bone_transforms()
	var torso:Transform3D=driver.rig.get_bone_global_pose(0)
	var head:Transform3D=driver.rig.get_bone_global_pose(1)
	var up:Vector3=torso.basis.y.normalized()
	prepare_visual_legs(up)
	var pelvis:=torso.origin-up*(.027+HIP_VISUAL_DROP_M)
	var source_pelvis:float=render_rest[source_id("Pelvis")].origin.y
	var source_neck:float=render_rest[source_id("Neck")].origin.y
	var span:float=source_neck-source_pelvis
	var torso_length:float=pelvis.distance_to(head.origin)
	max_primary_origin_error=0.;max_visual_leg_origin_error=0.
	for i in render_rest.size():
		var name:String=render_rig.get_bone_name(i)
		var t:Transform3D
		if mapping.has(i):
			var control:int=mapping[i];t=primary(i,control)
		elif name in ["Pelvis","Spine","Chest","Neck"]:
			var source_t:float=(render_rest[i].origin.y-source_pelvis)/maxf(span,.0001)
			var frame:=driver_basis(i,0);frame.y*=clampf(torso_length/span,.70,1.30)
			t=Transform3D(frame,pelvis.lerp(head.origin,source_t))
		elif name=="Head":
			var src_off:float=render_rest[i].origin.distance_to(render_rest[source_id("Neck")].origin)
			t=Transform3D(driver_basis(i,1),head.origin+head.basis.y.normalized()*src_off)
		elif name.begins_with("Clavicle"):
			var control:int=2 if name.ends_with(".L") else 8
			var dst:Vector3=driver.rig.get_bone_global_pose(control).origin
			var inner:Vector3=head.origin+(dst-head.origin)*.16
			var axis:Vector3=(dst-inner).normalized()
			var frame:=driver_basis(i,0)
			frame=Basis(Quaternion(frame.y.normalized(),axis))*frame
			t=Transform3D(frame,inner)
		else:
			valid=false;return
		if not t.is_finite():valid=false;return
		targets[i]=t
	# Set global bone poses in parent-before-child order, in the unturned
	# imported skeleton space. No inverse access to or writes on game rig.
	for i in targets.size():render_rig.set_bone_global_pose(i,face_turn.affine_inverse()*targets[i])
	render_rig.force_update_all_bone_transforms()
	max_target_basis_error=0.
	for i in targets.size():
		var actual_frame:Transform3D=face_turn*render_rig.get_bone_global_pose(i)
		max_target_basis_error=maxf(max_target_basis_error,basis_delta(actual_frame.basis,targets[i].basis))
	for i in mapping:
		var control:int=mapping[i]
		var actual:Vector3=(face_turn*render_rig.get_bone_global_pose(i)).origin
		if control in [5,6,11,12]:
			max_visual_leg_origin_error=maxf(max_visual_leg_origin_error,actual.distance_to(Vector3(visual_leg_points[control])))
		else:max_primary_origin_error=maxf(max_primary_origin_error,actual.distance_to(driver.rig.get_bone_global_pose(control).origin))
	if max_primary_origin_error>.004 or max_visual_leg_origin_error>.004 or max_target_basis_error>.001 or max_leg_stretch>1.35 or max_leg_driver_offset>.30:valid=false;return
	update_shape()
func write_shape(key:String,value:float)->void:
	for m in render_meshes:
		for i in m.get_blend_shape_count():
			if String(m.mesh.get_blend_shape_name(i))==key:
				m.set_blend_shape_value(i,value);break
func update_shape()->void:
	var profile:Dictionary=driver.physique
	var growth:Array=driver.physique_growth
	if growth.size()!=6 or profile.is_empty():return
	var groups:Array=Physique.region_values(profile)
	var shape:Array=groups.duplicate();shape.append(float(profile.fat));shape.append(Physique.Balance.body_mass(growth));shape.append(driver.stature)
	if shape==last_shape:return
	last_shape=shape
	for i in GROUPS.size():write_shape(GROUPS[i],clampf(float(groups[i])/1.6,0.,1.))
	# Additional height calibration is a separate lower-limb-only source
	# shape (including garment); original Legs still drives independently.
	var leg_development:float=clampf(float(groups[7])/1.6,0.,1.)
	write_shape("LegsStatureCalibrated",leg_development*(pow(clampf(driver.stature,.90,1.10),-1.5)-1.))
	var arm:float=(float(groups[4])+float(groups[5])+float(groups[6]))/4.8
	write_shape("ArmContinuity",clampf(arm,0.,1.))
	# Provisional geometry calibration for existing production range only.
	# No promise of signed 5–26%/160kg or D7 vein/pose-specific corrections.
	var fat:float=clampf(float(profile.fat),5.,26.)
	var kg:float=Physique.Balance.body_mass(growth)
	for f in range(5,27):write_shape("Low50_Fat%02d"%f,0.)
	if kg<=50.001:
		write_shape("Adipose",0.)
		var lo:int=floori(fat);var hi:int=ceili(fat)
		if lo!=12:write_shape("Low50_Fat%02d"%lo,1.-(fat-lo))
		if hi!=lo and hi!=12:write_shape("Low50_Fat%02d"%hi,fat-lo)
	else:write_shape("Adipose",(fat-12.)/14.)
