extends RefCounted
# Worker-only numeric data. Inputs are immutable for the duration of a
# group; each worker writes one preallocated result slot with private arrays.
const NpcFaces=preload("res://npc_faces.gd")
const Thorax=preload("res://athlete_modules/thoracic_envelope.gd")
var chest_mask:=PackedFloat32Array()
var chest_cage:=PackedVector3Array()
var chest_fan:=PackedVector3Array()
const Heavy=preload("res://heavy_body_shape.gd")
const BodySculpt=preload("res://body_surface_sculpt.gd")
const CHUNK=1024
var base_vertices: PackedVector3Array
var mid_vertices: PackedVector3Array
var full_vertices: PackedVector3Array
var masks: Array
var face_blends: PackedFloat64Array
var bone_weights: PackedFloat32Array
var bone_indices: PackedInt32Array
var tints: PackedColorArray
var rest_a: PackedVector3Array
var rest_b: PackedVector3Array
var face_profile: Array
var face_identity: int
var frame_breadth: float
var stature: float
var radius_density: float
var key: Array
# These coefficients are evaluated on the owning thread before dispatch;
# worker chunks never invoke the shared face/heavy-body script helpers.
var amounts := PackedFloat64Array()
var face_offsets := PackedVector3Array()
var heavy_offsets := PackedVector3Array()
var surface_sculpt_offsets := PackedVector3Array()
var region_offsets:=PackedVector3Array()
var leg_atlas:Array=[]
var relief:=PackedVector3Array()
var palm_detail:=PackedVector3Array()
var hand_pin:=PackedFloat32Array()
var hand_shifts:=PackedVector3Array()
var positions: PackedVector3Array
var normals: PackedVector3Array
var uv2: PackedVector2Array
var pairs: PackedInt32Array
var colors: PackedColorArray
var uv: PackedVector2Array
var n: int
var results: Array=[]
var result_lock := Mutex.new()
static func enabled() -> bool:
	return OS.get_cmdline_user_args().has("--experimental-workers") and not OS.has_feature("web") and OS.get_processor_count()>=4 and not OS.get_cmdline_user_args().has("--single-thread-geometry")

func dispatch(action: Callable,count: int,threaded: bool,description: String) -> void:
	var chunks: int=ceili(float(count)/float(CHUNK))
	results.resize(chunks)
	if chunks>1 and threaded:
		var task: int=WorkerThreadPool.add_group_task(action,chunks,-1,true,description)
		WorkerThreadPool.wait_for_group_task_completion(task)
	else:
		for i in range(chunks):
			action.call(i)

func morph_chunk(chunk: int) -> void:
	var start: int=chunk*CHUNK
	var end: int=mini(start+CHUNK,base_vertices.size())
	var vertices:=PackedVector3Array()
	var detail_uv:=PackedVector2Array()
	vertices.resize(end-start)
	detail_uv.resize(end-start)
	for i in range(start,end):
		var dst: int=i-start
		var p: Vector3 = base_vertices[i]
		var amount: float=amounts[i]
		vertices[dst] = flesh_at(p,mid_vertices[i],full_vertices[i],amount)
		if amount>1.0:
			vertices[dst]+=heavy_offsets[i]
		vertices[dst]+=surface_sculpt_offsets[i]
		if not relief.is_empty():vertices[dst]+=relief[i]*(0.17+0.83*smoothstep(0.0,1.6,amount))
		if not region_offsets.is_empty():vertices[dst]+=region_offsets[i]
		if not chest_mask.is_empty() and chest_mask[i]>0.0:
			var local_amount:float=float(key[19]) if key.size()>=21 else amount
			var local_gain:=Thorax.gain(local_amount)
			var grow:=Thorax.gain(amount)
			var original:Vector3=vertices[dst]-p
			# Keep some rib-width/shoulder expansion but do not inherit the
			# deep local Z folds or vertical compression of the strength target.
			var shell:=p+Vector3(original.x*0.44,original.y*0.12,original.z*0.10)+chest_cage[i]*grow+chest_fan[i]*local_gain
			vertices[dst]=vertices[dst].lerp(shell,chest_mask[i]*smoothstep(0.0,0.38,maxf(amount,local_amount)))
		if key.size()>=23 and p.z<.010 and p.y>1.002 and p.y<1.29 and absf(p.x)<.16:
			vertices[dst]+=preload("res://athlete_modules/rectus_wall.gd").surface(p,float(key[21]),float(key[22]))
		if key.size()>=21 and p.z>-.054 and p.y>.999 and p.y<1.507 and absf(p.x)<.225:
			var trunk:=0.
			for j in 4:
				if bone_indices[i*4+j]==0:trunk+=bone_weights[i*4+j]
			vertices[dst]+=preload("res://athlete_modules/posterior_mantle.gd").surface(p,float(key[13]),trunk)
		vertices[dst]=preload("res://athlete_modules/axillary_skin_transfer.gd").bridge(p,vertices[dst],amount)
		# Keep facial proportions and scalp contact stable at all body weights.
		vertices[dst] = vertices[dst].lerp(p,face_blends[i])
		if absf(frame_breadth)>0.00001:
			var displacement:=Vector3.ZERO
			for j in range(4):
				var weight: float=bone_weights[i*4+j]
				if weight>0.0:
					displacement+=frame_offset(vertices[dst],bone_indices[i*4+j])*weight
			vertices[dst]+=displacement*(1.0-face_blends[i])
		if absf(stature-1.0)>0.00001:
			var radial:=Vector3.ZERO
			for j in range(4):
				var weight: float=bone_weights[i*4+j]
				if weight>0.0:
					radial+=flesh_radial(vertices[dst],bone_indices[i*4+j])*weight
			vertices[dst]+=radial*(1.0-face_blends[i])
		# Training may move the shoulder socket but must not scale or displace
		# the hand relative to its own wrist, even with uneven arm/back stats.
		if not hand_pin.is_empty() and not is_zero_approx(hand_pin[i]):
			var shift:=hand_shifts[0 if hand_pin[i]<0.0 else 1]
			vertices[dst]=vertices[dst].lerp(p+shift+palm_detail[i],absf(hand_pin[i]))
		if not face_offsets.is_empty():
			vertices[dst]+=face_offsets[i]
		detail_uv[dst] = Vector2(p.z,amount)
	# Serialize publication of the Variant arrays; all heavy numeric work
	# remains outside the lock and each chunk owns its buffers.
	result_lock.lock()
	results[chunk]=[vertices,detail_uv]
	result_lock.unlock()

func subdivision_chunk(chunk: int) -> void:
	var start: int=chunk*CHUNK
	var end: int=mini(start+CHUNK,pairs.size() >> 1)
	var out_vertices:=PackedVector3Array()
	var out_normals:=PackedVector3Array()
	var out_uv:=PackedVector2Array()
	out_vertices.resize(end-start)
	out_normals.resize(end-start)
	out_uv.resize(end-start)
	for index in range(start,end):
		var k: int=index*2
		var a:=pairs[k]
		var b:=pairs[k+1]
		var dst: int=index-start
		var pa:=positions[a]
		var pb:=positions[b]
		var p:=pa.lerp(pb,0.5)
		var na:=normals[a]
		var nb:=normals[b]
		var normal: Vector3=(na+nb).normalized()
		if normal.length_squared()<0.0001:
			normal=na
		# Tangent-plane midpoint projection rounds the silhouette without
		# moving original vertices or changing rig landmarks.
		var tangent_a:=p-na*(p-pa).dot(na)
		var tangent_b:=p-nb*(p-pb).dot(nb)
		var rounding:=((tangent_a+tangent_b)*0.5-p).limit_length(0.0025)
		var safe:=minf(colors[a].a,colors[b].a)
		if uv[n+index].y>1.52:
			safe*=0.25
		out_vertices[dst]=p+rounding*safe*0.65
		out_normals[dst]=normal
		out_uv[dst]=uv2[a].lerp(uv2[b],0.5)
	result_lock.lock()
	results[chunk]=[out_vertices,out_normals,out_uv]
	result_lock.unlock()

# A worker previously produced a visibly different facial vertex from the
# serial path. Precompute nested Variant coefficients and calls into shared
# script helpers on the main thread. Both paths use identical packed inputs.
# The old six-stat mesh used core plus upper-body conditioning for all
# leg vertices. Only explicit profiles replace that contribution; the
# transition uses skin ownership and keeps the pelvis/feet continuous.
func independent_leg_amount(i: int,p: Vector3,legacy: float) -> float:
	if key.size()<13 or p.y>=1.04 or p.y<=0.055:
		return legacy
	var thigh: float=0.0
	var shin: float=0.0
	var pelvis: float=0.0
	for j in range(4):
		var bone: int=bone_indices[i*4+j]
		var weight: float=bone_weights[i*4+j]
		if bone==5 or bone==11:
			thigh+=weight
		elif bone==6 or bone==12:
			shin+=weight
		elif bone==0:
			pelvis+=weight
	var front: float=1.0-smoothstep(-0.055,0.035,p.z)
	var thigh_growth: float=lerpf(float(key[11]),float(key[10]),front)
	var glute_gate: float=smoothstep(0.82,0.95,p.y)*smoothstep(-0.005,0.065,p.z)
	thigh_growth=lerpf(thigh_growth,float(key[9]),glute_gate)
	var calf_growth: float=float(key[12])
	var fade: float=smoothstep(0.06,0.17,p.y)*(1.0-smoothstep(0.95,1.04,p.y))
	var glute_owner: float=pelvis*glute_gate*(1.0-smoothstep(0.96,1.04,p.y))
	var own: float=clampf(thigh+shin+glute_owner,0.0,1.0)
	if own<=0.00001:
		return legacy
	var amount: float=(thigh*thigh_growth+shin*calf_growth+glute_owner*float(key[9]))/maxf(thigh+shin+glute_owner,0.00001)
	return lerpf(legacy,amount,own*fade)

func prepare_morph_inputs() -> void:
	var count: int=base_vertices.size()
	amounts.resize(count)
	face_offsets.resize(count)
	heavy_offsets.resize(count)
	surface_sculpt_offsets.resize(count)
	for i in range(count):
		var mask: PackedFloat32Array=masks[i]
		var amount: float=0.0
		for k in range(6):
			amount+=mask[k]*float(key[k])
		var p: Vector3=base_vertices[i]
		amount=independent_leg_amount(i,p,amount)
		amounts[i]=amount
		if p.y>1.545 and p.y<1.715:
			face_offsets[i]=NpcFaces.facial_planes(p)
			if face_identity>=0: face_offsets[i]+=NpcFaces.sculpt(p,face_profile)-p
		# Subtle rest-space anatomy contour; skip cloth, face, hands and feet.
		var exposed: float=clampf(tints[i].a if i<tints.size() else 1.0,0.0,1.0)
		var sculpt:=Vector3.ZERO
		# Fully masked cloth vertices previously evaluated the entire
		# anatomy contour only to multiply it by zero.
		if exposed>0.0:
			var development:=clampf(amount/1.6,0.25,1.0)
			# Compute the shaped point only if an arm or calf needs it.
			var shaped:=Vector3.ZERO
			var shaped_ready:=false
			for j in range(4):
				var slot:=i*4+j
				var weight: float=bone_weights[slot]
				if weight>0.0:
					var bone: int=bone_indices[slot]
					sculpt+=BodySculpt.offset(p,bone,development)*weight
					if bone==0 and amount<0.45:
						sculpt+=BodySculpt.flank_taper(p,amount)*weight
					if (bone==0 and amount>0.50) or bone==2 or bone==8 or bone==3 or bone==9 or bone==6 or bone==12:
						if not shaped_ready and amount>0.0:
							shaped=flesh_at(p,mid_vertices[i],full_vertices[i],amount)
							shaped_ready=true
						sculpt+=BodySculpt.trim_bulge(p,shaped,bone,amount)*weight
		surface_sculpt_offsets[i]=sculpt*exposed
		if amount<0.45 and p.y>0.17 and p.y<0.852:
			surface_sculpt_offsets[i]+=BodySculpt.starter_leg(p,amount)
		if amount>1.0:
			var extra:=Vector3.ZERO
			for j in range(4):
				var weight: float=bone_weights[i*4+j]
				if weight>0.0:
					var bone: int=bone_indices[i*4+j]
					var layer: Vector3=Heavy.offset(p,mid_vertices[i],full_vertices[i],bone,amount)
					# Keep all regional growth, but blend the overlay into the
					# softened chest and arm section instead of inflating it twice.
					if bone==0:
						var transition:=smoothstep(1.095,1.275,p.y)*(1.0-smoothstep(1.39,1.51,p.y))
						layer*=1.0-0.44*transition
					elif bone in [2,8]:
						layer*=0.42
					elif bone in [3,9]:
						layer*=0.38
					elif bone in [6,12]:
						layer*=0.70
					extra+=layer*weight
			heavy_offsets[i]=extra

func replace_legacy_leg_shell()->void:
	if leg_atlas.size()!=7 or key.size()<13:return
	var ids:PackedInt32Array=leg_atlas[0];var neutral:PackedVector3Array=leg_atlas[1]
	var glutes:PackedVector3Array=leg_atlas[2];var quads:PackedVector3Array=leg_atlas[3]
	var hamstrings:PackedVector3Array=leg_atlas[4];var calves:PackedVector3Array=leg_atlas[5]
	var mixv:PackedFloat32Array=leg_atlas[6]
	# Each compartment uses its existing save channel. A calf raise cannot
	# inflate the quadriceps. Uniform development retains the reference shell.
	var gains:=PackedFloat32Array()
	for i in range(9,13):gains.append(pow(clampf(float(key[i])/1.6,0.0,1.0),0.90))
	for k in ids.size():
		var i:=ids[k];var p:=base_vertices[i];var old:=flesh_at(p,mid_vertices[i],full_vertices[i],amounts[i])-p+surface_sculpt_offsets[i]+heavy_offsets[i]
		var wanted:Vector3=neutral[k]+glutes[k]*gains[0]+quads[k]*gains[1]+hamstrings[k]*gains[2]+calves[k]*gains[3]
		# Resolve attachment cuffs with the same offsets on cloth and bare skin.
		# No vertex is deleted, split, or double-inflated by an old heavy morph.
		surface_sculpt_offsets[i]+=(wanted-old)*mixv[k]

func morph(threaded: bool) -> Array:
	prepare_morph_inputs()
	replace_legacy_leg_shell()
	dispatch(morph_chunk,base_vertices.size(),threaded,"Body vertex morph")
	var vertices:=PackedVector3Array()
	var detail_uv:=PackedVector2Array()
	for chunk in results:
		vertices.append_array(chunk[0])
		detail_uv.append_array(chunk[1])
	return [vertices,detail_uv]

func subdivide(threaded: bool) -> Array:
	dispatch(subdivision_chunk,pairs.size() >> 1,threaded,"Body subdivision")
	var out_vertices: PackedVector3Array=positions.duplicate()
	var out_normals: PackedVector3Array=normals.duplicate()
	var out_uv: PackedVector2Array=uv2.duplicate()
	for chunk in results:
		out_vertices.append_array(chunk[0])
		out_normals.append_array(chunk[1])
		out_uv.append_array(chunk[2])
	return [out_vertices,out_normals,out_uv]

func shape_at(a: Vector3,b: Vector3,c: Vector3,t: float) -> Vector3:
	t = clampf(t,0.0,1.0)
	return a.lerp(b,t*2.0) if t <= 0.5 else b.lerp(c,(t-0.5)*2.0)

func flesh_at(a: Vector3,b: Vector3,c: Vector3,t: float) -> Vector3:
	if t<=1.0:
		return shape_at(a,b,c,t)
	return c # The heavyweight sculpt is applied using the actual skin weights.

func flesh_radial(point: Vector3,bone: int) -> Vector3:
	if bone!=0 and bone!=2 and bone!=3 and bone!=5 and bone!=6 and bone!=8 and bone!=9 and bone!=11 and bone!=12:
		return Vector3.ZERO
	var a: Vector3=rest_a[bone]
	var axis: Vector3=rest_b[bone]-a
	var t:=clampf((point-a).dot(axis)/maxf(axis.length_squared(),0.000001),0.0,1.0)
	var gate:=smoothstep(0.01,0.18,t)*(1.0-smoothstep(0.80,0.99,t))
	if bone==0:
		gate=smoothstep(0.87,1.06,point.y)*(1.0-smoothstep(1.43,1.55,point.y))
	return (point-a-axis*t)*gate*(radius_density-1.0)

func frame_offset(point: Vector3,bone: int) -> Vector3:
	if bone==0:
		# Wider upper chest, tapered waist; fade out at neck and pelvis.
		var chest: float=smoothstep(0.94,1.30,point.y)*(1.0-smoothstep(1.43,1.56,point.y))
		var waist: float=0.25*smoothstep(0.84,1.03,point.y)*(1.0-smoothstep(1.13,1.30,point.y))
		var envelope: float=maxf(chest,waist)
		return Vector3(clampf(point.x,-0.24,0.24)*frame_breadth*envelope,0,point.z*frame_breadth*0.46*envelope)
	if (bone>=2 and bone<=4) or (bone>=14 and bone<29):
		return Vector3(-0.1916056*frame_breadth,0,0)
	if (bone>=8 and bone<=10) or bone>=29:
		return Vector3(0.1916056*frame_breadth,0,0)
	return Vector3.ZERO
