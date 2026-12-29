extends RefCounted
## A visual head offset for an actual reciprocal conversation. No simulation input or writes.
const YAW_LIMIT:=.35
const PITCH_LIMIT:=.21
const RATE:=1.25
const ACTIVE_DUEL:=["npc","exit","ready","player"]
var calibrated:=false
var usable:=false
var pupil:=Vector3.ZERO # measured opaque pupil midpoint, in the bind frame of the real Head
var axis:=Vector3.ZERO
var uncorrected:=Transform3D.IDENTITY
var offset:=Vector2.ZERO

static func resident_id(v:Variant,n:int)->int:
	if not (v is int or v is float) or not is_finite(float(v)) or float(v)!=floorf(float(v)) or float(v)<0. or float(v)>=float(n):return -1
	return int(v)

static func snapshot_position(v:Variant)->Vector3:
	if not v is Array or v.size()!=19:return Vector3.INF
	for k:int in [0,1,2]:
		if not (v[k] is int or v[k] is float) or not is_finite(float(v[k])):return Vector3.INF
	if v[4]!=0 or v[11]!=0 or not (v[15] is int or v[15] is float) or not is_finite(float(v[15])) or float(v[15])>=0.:return Vector3.INF
	return Vector3(float(v[0]),float(v[1]),float(v[2]))

static func available(row:Dictionary)->bool:
	var fall:Variant=row.get("collision_fall",-1.)
	return row.get("away",false)==false and row.get("population_absent",false)==false and row.get("station",-1)==-1 and (fall is float or fall is int) and is_finite(float(fall)) and float(fall)<0. and str(row.get("talk_role","")).is_empty() and row.get("arena_ring",-1)==-1 and row.get("gang_fighting",false)==false

static func partner(rows:Array,states:Array,duel:Dictionary,i:int)->int:
	if rows.size()!=30 or states.size()!=30 or i<0 or i>=30 or not rows[i] is Dictionary:return -1
	var me:Dictionary=rows[i]
	if me.get("phase")!="social" or me.get("social_kind") not in ["chat","chat_wait"] or not available(me):return -1
	var j:=resident_id(me.get("social_target"),30)
	if j<0 or j==i or not rows[j] is Dictionary:return -1
	var them:Dictionary=rows[j]
	if resident_id(them.get("social_target"),30)!=i or not available(them):return -1
	if duel.get("phase") in ACTIVE_DUEL and resident_id(duel.get("id"),30) in [i,j]:return -1
	var waiting:bool=me.social_kind=="chat_wait"
	if them.get("social_kind")!="chat" or them.get("phase")!=("social_walk" if waiting else "social"):return -1
	var mine:=snapshot_position(states[i]);var theirs:=snapshot_position(states[j])
	if not mine.is_finite() or not theirs.is_finite():return -1
	var distance:=Vector2(mine.x-theirs.x,mine.z-theirs.z).length()
	if distance<.35 or distance>(6.5 if waiting else 2.6):return -1
	return j

# Cached once on first use, from original pupils, not a stature multiplier/label.
# Fail closed if a newer eye asset ceases to be rigidly bound to Head.
func calibrate(d7)->bool:
	if calibrated:return usable
	if not d7.valid or d7.opaque_eyes.size()!=2:return false
	calibrated=true
	var h:int=d7.source_id("Head")
	if h<0 or d7.targets.size()<=h:return false
	var center:=Vector3.ZERO;var normal:=Vector3.ZERO
	for eye:MeshInstance3D in d7.opaque_eyes:
		if eye.mesh==null or eye.skin==null or eye.mesh.get_surface_count()!=1:return false
		var arr:Array=eye.mesh.surface_get_arrays(0)
		var v:PackedVector3Array=arr[Mesh.ARRAY_VERTEX];var uv:PackedVector2Array=arr[Mesh.ARRAY_TEX_UV]
		var n:PackedVector3Array=arr[Mesh.ARRAY_NORMAL];var b:PackedInt32Array=arr[Mesh.ARRAY_BONES];var w:PackedFloat32Array=arr[Mesh.ARRAY_WEIGHTS]
		if uv.size()!=v.size() or n.size()!=v.size() or b.size()!=v.size()*4 or w.size()!=b.size():return false
		var min_r:=INF
		for point:Vector2 in uv:min_r=minf(min_r,point.distance_squared_to(Vector2(.5,.5)))
		if min_r>.0009:return false
		var pc:=Vector3.ZERO;var pn:=Vector3.ZERO;var count:=0
		for k in v.size():
			if uv[k].distance_squared_to(Vector2(.5,.5))>min_r+.000001:continue
			var sum_w:=0.
			for n4 in 4:
				var weight:float=w[k*4+n4]
				if weight<=0.:continue
				var bind:int=b[k*4+n4]
				if bind<0 or bind>=eye.skin.get_bind_count():return false
				var bone:=eye.skin.get_bind_bone(bind)
				if bone<0:bone=d7.render_rig.find_bone(eye.skin.get_bind_name(bind))
				if bone!=h:return false
				var inv:=eye.skin.get_bind_pose(bind)
				pc+=(inv*v[k])*weight;pn+=(inv.basis.inverse().transposed()*n[k]).normalized()*weight;sum_w+=weight
			if absf(sum_w-1.)>.0001:return false
			count+=1
		if count==0 or pn.length_squared()<.001:return false
		center+=pc/float(count);normal+=pn.normalized()
	if normal.length_squared()<1.:return false
	pupil=center*.5;axis=normal.normalized();uncorrected=d7.targets[h];usable=true
	return true

func eye_world(d7)->Vector3:
	var h:int=d7.source_id("Head")
	if not usable or h<0 or d7.targets.size()<=h:return Vector3.INF
	return d7.to_global(d7.targets[h]*pupil)

static func bearing(v:Vector3)->Vector2:
	return Vector2(atan2(-v.x,-v.z),atan2(v.y,Vector2(v.x,v.z).length()))

func advance(d7,peer_eye:Vector3,dt:float)->void:
	var goal:=Vector2.ZERO
	if usable and peer_eye.is_finite() and uncorrected.is_finite():
		# Work entirely in this athlete's unscaled D7 frame. Recompute from
		# the *unmodified* pose each time: no accumulation/position feedback.
		var aim:Vector3=d7.to_local(peer_eye)-uncorrected*pupil
		var optical:Vector3=(uncorrected.basis.inverse().transposed()*axis).normalized()
		if aim.length_squared()>.04 and Vector2(aim.x,aim.z).length_squared()>.04:
			var a:=bearing(aim);var o:=bearing(optical)
			var yaw:=wrapf(a.x-o.x,-PI,PI)
			# Do not choose an arbitrary side at the rear ±PI seam. The body
			# already turns through the true, authoritative face_point path.
			var cone:=1.-smoothstep(deg_to_rad(76.),deg_to_rad(104.),absf(yaw))
			goal=Vector2(clampf(yaw,-YAW_LIMIT,YAW_LIMIT),clampf(a.y-o.y,-PITCH_LIMIT,PITCH_LIMIT))*cone
	var delta:=clampf(dt,0.,.10)
	if delta==0.:return
	offset=offset.move_toward(offset.lerp(goal,1.-exp(-delta*9.)),RATE*delta)
	if goal==Vector2.ZERO and offset.length()<=.00001:offset=Vector2.ZERO

func visual_frame(base:Transform3D)->Transform3D:
	uncorrected=base
	if not usable or offset==Vector2.ZERO:return base
	var y:=Basis(Vector3.UP,offset.x)
	var ray:=y*(base.basis.inverse().transposed()*axis).normalized()
	var right:=ray.cross(Vector3.UP)
	if right.length_squared()<.0001:return base
	return Transform3D(Basis(right.normalized(),offset.y)*y*base.basis,base.origin)

# D7 uses a flattened visual skeleton. Rotate the actual Neck→Head segment about
# its lower endpoint, then finish the turn at the upper cervical joint. A rigid
# head twist alone folds the carefully weighted throat underneath the chin.
# Neck length is invariant; neither shoulder, lower body nor 44 controls move.
func apply_chain(targets:Array[Transform3D],neck:int,head:int)->void:
	var h:Transform3D=targets[head]
	var adjusted:=visual_frame(h)
	if not usable or offset==Vector2.ZERO:return
	var n:Transform3D=targets[neck]
	# Side-to-side rotation is shared equally by the neck and head. A nod
	# starts lower in the neck. Use the same envelope for every resident/view.
	var ly:=Basis(Vector3.UP,offset.x*.50)
	var lr:Vector3=(ly*(h.basis.inverse().transposed()*axis).normalized()).cross(Vector3.UP)
	if lr.length_squared()<.0001:return
	var lower:=Basis(lr.normalized(),offset.y*.72)*ly
	adjusted.origin=n.origin+lower*(h.origin-n.origin)
	n.basis=lower*n.basis
	targets[neck]=n;targets[head]=adjusted
