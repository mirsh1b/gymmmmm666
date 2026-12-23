extends Node3D
## Fitted leather band, two metal eyes and a chain through the weight's bore.
## Only created for an actual loaded set; no per-frame mesh creation.
const N:=36
const MAX_LINKS:=116
var band:=MeshInstance3D.new()
var links:=MultiMeshInstance3D.new()
var eyes:Array[MeshInstance3D]=[]
var mounts:=PackedVector3Array([Vector3.ZERO,Vector3.ZERO])
var edges:=PackedVector3Array()
var root_frame:=Transform3D.IDENTITY
var last_mesh:Mesh
var last_fat:=0.0
var leg_rings:=PackedFloat32Array()
var waist_rest:=Vector3.ZERO
var route:=PackedVector3Array()
var used_links:=0
static var steel:StandardMaterial3D
static var leather:StandardMaterial3D
static var link_shape:TorusMesh

func _ready()->void:
	if steel==null:
		steel=StandardMaterial3D.new();steel.albedo_color=Color("#b2bac1");steel.metallic=0.82;steel.roughness=0.31
		leather=StandardMaterial3D.new();leather.albedo_color=Color("#41382e");leather.roughness=0.80
		leather.cull_mode=BaseMaterial3D.CULL_DISABLED
		link_shape=TorusMesh.new();link_shape.inner_radius=0.0065;link_shape.outer_radius=0.0105;link_shape.rings=14;link_shape.ring_segments=6
	band.name="FittedLeather";band.material_override=leather;add_child(band)
	for i in 2:
		var eye:=MeshInstance3D.new();eye.mesh=link_shape;eye.material_override=steel;add_child(eye);eyes.append(eye)
	var batch:=MultiMesh.new();batch.transform_format=MultiMesh.TRANSFORM_3D;batch.mesh=link_shape;batch.instance_count=MAX_LINKS
	batch.visible_instance_count=0;links.multimesh=batch;links.material_override=steel;add_child(links)

# Intersect the actual morph mesh with the waist plane. Arms and fingers
# lie outside the waist envelope. Radial rays preserve the abdominal shape
# instead of fitting every body into the same scaled sphere. Only on refit.
func fit(m)->void:
	var bodymesh:Mesh=m.body.mesh
	var fat:=float(m.physique.get("fat",14.0))
	if bodymesh==last_mesh and absf(fat-last_fat)<0.25:return
	last_mesh=bodymesh;last_fat=fat
	waist_rest=m.rest_a[0]+Vector3(0,0.068,-0.010)
	var segs:=PackedVector2Array()
	for surf in mini(2,bodymesh.get_surface_count()):
		var arrays:=bodymesh.surface_get_arrays(surf)
		var vertices:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX];var ix:PackedInt32Array=arrays[Mesh.ARRAY_INDEX]
		for k in range(0,ix.size(),3):
			var a:=vertices[ix[k]]-waist_rest;var b:=vertices[ix[k+1]]-waist_rest;var c:=vertices[ix[k+2]]-waist_rest
			if maxf(a.y,maxf(b.y,c.y))<0 or minf(a.y,minf(b.y,c.y))>=0:continue
			if absf(a.x)>0.34 or absf(b.x)>0.34 or absf(c.x)>0.34:continue
			for pair in [[a,b],[b,c],[c,a]]:
				var u:Vector3=pair[0];var v:Vector3=pair[1]
				if (u.y>=0)==(v.y>=0):continue
				var x:=u.lerp(v,u.y/(u.y-v.y));segs.append(Vector2(x.x,x.z))
	# Cache the actual four limb cross-sections as nine conservative spheres
	# each. Include the longitudinal half-bin width: a skinny avatar and an
	# elite athlete must not both use a guessed "average thigh" capsule.
	leg_rings.resize(36);leg_rings.fill(0.0)
	var source:PackedVector3Array=m.source_body_mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for i in mini(source.size(),m.base_vertices.size()):
		var p:=source[i]
		if p.y<0.08 or p.y>waist_rest.y-0.032:continue
		for influence in 4:
			var b:int=m.bone_indices[i*4+influence]
			if b not in [5,6,11,12] or m.bone_weights[i*4+influence]<0.23:continue
			var ab:Vector3=m.rest_b[b]-m.rest_a[b]
			var t:=clampf(ab.dot(p-m.rest_a[b])/ab.length_squared(),0,1)
			var j:=roundi(t*8);var k:=([5,6,11,12].find(b))*9+j
			var pt:Vector3=m.rest_a[b]+ab*(float(j)/8.0)
			leg_rings[k]=maxf(leg_rings[k],p.distance_to(pt))
	edges.resize(N)
	var pad:=0.005+clampf((fat-14)/14,0,1)*0.012
	for j in N:
		var angle:=j*TAU/N;var d:=Vector2(sin(angle),-cos(angle));var r:=0.0
		for k in range(0,segs.size()-1,2):
			var u:=segs[k];var v:=segs[k+1]-u;var det:=d.cross(v)
			if absf(det)<0.000001:continue
			var along:=u.cross(v)/det;var t:=u.cross(d)/det
			if t>=0 and t<=1:r=maxf(r,along)
		if r<0.035:r=1.0/Vector2(d.x/0.145,d.y/(0.12 if d.y<0 else 0.085)).length()
		edges[j]=Vector3(d.x,0,d.y)*(r+pad)
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in N:
		var next:=(j+1)%N
		var layers:=PackedVector3Array()
		for q in [j,next]:
			var e:=edges[q]
			# Padded back widens to support the low back; tapered front
			# leaves clearance below the ribs even at the bottom of a dip.
			var h:=lerpf(0.030,0.052,(1.0-cos(float(q)*TAU/N))*0.5)
			for section in [Vector2(0,-h),Vector2(.004,-h+.003),Vector2(.004,h-.003),Vector2(0,h),Vector2(-.003,h-.003),Vector2(-.003,-h+.003)]:
				layers.append(e+e.normalized()*section.x+Vector3.UP*section.y)
		for s in 6:
			var n:=(s+1)%6
			for idx in [s,n,6+n,s,6+n,6+s]:st.add_vertex(layers[idx])
	st.generate_normals();band.mesh=st.commit()
	for i in 2:
		var j:=3 if i==1 else N-3
		mounts[i]=edges[j]+edges[j].normalized()*0.008-Vector3.UP*0.026

func follow(m)->void:
	m.finish_pose_frame();fit(m)
	var deformation:Transform3D=m.rig.get_bone_global_pose(0)*m.binds.get_bind_pose(0)
	root_frame=Transform3D(deformation.basis,deformation*waist_rest)
	band.transform=root_frame
	for i in 2:
		var basis:=Basis(Vector3.RIGHT,PI/2).scaled_local(Vector3(1.25,1.20,1.65))
		eyes[i].transform=root_frame*Transform3D(basis,mounts[i])

func anchor(i:int)->Vector3:return root_frame*mounts[i]

func connect_load(disc:Transform3D,half_stack:float,radius:float)->void:
	# Two chain branches: one descends behind the disc, connects THROUGH the
	# bore, and comes back up its front face around its top edge. Distances
	# below are in actual metres; disc includes inverse stature scaling.
	var rear:=disc*Vector3(0,0,half_stack+0.006)
	var front:=disc*Vector3(0,0,-half_stack-0.006)
	route=PackedVector3Array([anchor(0),rear,front,disc*Vector3(0,radius+0.012,-half_stack-0.011),anchor(1)])
	used_links=0
	for k in route.size()-1:
		var a:=route[k];var b:=route[k+1];var v:=b-a;var length:=v.length()
		if length<0.001:continue
		var axis:=v/length;var x:=axis.cross(Vector3.BACK)
		if x.length_squared()<0.03:x=axis.cross(Vector3.RIGHT)
		x=x.normalized()
		var base:=Basis(x,axis.cross(x),axis)
		var pitch:=0.0185*disc.basis.get_scale().y
		var count:=maxi(1,roundi(length/pitch))
		for j in count:
			if used_links>=MAX_LINKS:break
			var rotate:=0.15 if used_links%2==0 else PI/2+0.15
			var frame:Basis=Basis(axis,rotate)*base
			frame=frame.scaled_local(Vector3(disc.basis.get_scale().y,disc.basis.get_scale().y,maxf(0.32,length/count/0.0132)))
			links.multimesh.set_instance_transform(used_links,Transform3D(frame,a.lerp(b,(float(j)+0.5)/count)));used_links+=1
	links.multimesh.visible_instance_count=used_links

func update_load(model,stature_scale:float,ex:int,dt:float,mass:float,motion,hanging:Node3D,hang_plates:Array[MeshInstance3D],stack_center_z:float)->void:
	follow(model)
	var origin:Vector3=(anchor(0)+anchor(1))*0.5
	var angle:float=motion.pendulum(origin,dt,mass)
	var half_stack:=maxf(0.0,-stack_center_z)
	var radius:=0.0
	for plate in hang_plates:
		if plate.visible:radius=maxf(radius,plate.mesh.get_aabb().size.x*0.5)
	if ex==2:angle=clampf(0.06+maxf(0.0,half_stack-0.025)*2.15+0.30*angle,-0.36,0.36)
	hanging.rotation=Vector3(angle,0,motion.lateral_weight_angle)
	var height:=maxf(radius+0.12,0.47 if ex==2 else 0.38)
	var center:Vector3=origin+hanging.quaternion*(Vector3.DOWN*height/stature_scale)
	# Keep the rear face in front of the thighs. Intersect the projected
	# disc with samples of the *posed* upper/lower legs, not static hips.
	var disc_r:=radius/stature_scale
	for side in 2:
		var bone:=5+side*6
		for k in 2:
			var start:Vector3=model.rig.get_bone_global_pose(bone+k).origin
			var end:Vector3=model.rig.get_bone_global_pose(bone+k+1).origin
			for j in 9:
				var t:=float(j)/8;var limb:Vector3=start.lerp(end,t)
				var tissue:=leg_rings[(side*2+k)*9+j]+0.011
				var border:=Vector2(limb.x-center.x,limb.y-center.y).length()-disc_r
				if border<tissue:
					var z_skin:=sqrt(maxf(0.0,tissue*tissue-pow(maxf(0.0,border),2)))
					center.z=minf(center.z,limb.z-z_skin-(half_stack+0.019+radius*absf(sin(angle)))/stature_scale)
	var bore_mid:=Vector3(0,0,stack_center_z)
	hanging.position=center-hanging.basis*bore_mid
	connect_load(Transform3D(hanging.basis,center),half_stack,radius)
