extends RefCounted
# Inertial root locomotion for autonomous matches. Only runtime positions
# and velocities; no new action, save field or online packet.
const F=preload("res://combat_fighter.gd")
const GAP: float=0.72

static func in_bounds(point: Vector3,center: Vector3,radius: float) -> Vector3:
	var flat:=point-center
	flat.y=0.0
	return center+flat.limit_length(radius)

static func next_velocity(current: Vector3,desired: Vector3,stagger: bool,dt: float) -> Vector3:
	current.y=0.0
	desired.y=0.0
	var acceleration: float=5.0 if stagger else (15.0 if desired.length_squared()>0.01 else 21.0)
	return current.move_toward(desired.limit_length(3.75),acceleration*maxf(0.0,dt)).limit_length(3.75)

static func add_recoil(actor: Node3D,direction: Vector3,amount: float,heavy: bool,blocked: bool,transfer: float=1.0) -> void:
	var flat:=Vector3(direction.x,0,direction.z)
	var velocity: Vector3=actor.get_meta("boxing_root_velocity",Vector3.ZERO)
	var kick: float=clampf(amount/22.0,0.3,1.8)*(0.85 if heavy else 0.38)*(0.30 if blocked else 1.0)
	actor.set_meta("boxing_root_velocity",(velocity+flat.limit_length(1.0)*kick*clampf(transfer,0.65,1.25)).limit_length(2.0))

# Resolve predicted roots together, not against already moved lower-index
# opponents. A fallen actor remains fixed; finish animation owns its root.
# Existing overlaps are released gradually and can always move apart.
static func project_positions(prior: Array,wanted: Array,movable: Array,collidable: Array,center: Vector3,radius: float,dt: float) -> Array:
	var result: Array=wanted.duplicate()
	for pass_index in range(10):
		var changed: bool=false
		var corrections: Array=[]
		for i in range(result.size()):
			corrections.append(Vector3.ZERO)
		for i in range(result.size()):
			if not collidable[i]:
				continue
			for j in range(i+1,result.size()):
				if not collidable[j] or (not movable[i] and not movable[j]):
					continue
				var previous: Vector3=Vector3(prior[i])-Vector3(prior[j])
				previous.y=0.0
				var delta: Vector3=Vector3(result[i])-Vector3(result[j])
				delta.y=0.0
				var distance: float=delta.length()
				var minimum: float=minf(GAP,previous.length()+maxf(0.0,dt)*2.5)
				var depth: float=minimum-distance
				if depth<=0.00001:
					continue
				changed=true
				var normal: Vector3=delta/distance if distance>0.00001 else previous.normalized()
				if normal.length_squared()<0.000001:
					normal=Vector3.RIGHT
				var wi: float=1.0 if movable[i] else 0.0
				var wj: float=1.0 if movable[j] else 0.0
				var correction: Vector3=normal*depth/(wi+wj)
				corrections[i]=Vector3(corrections[i])+correction*wi
				corrections[j]=Vector3(corrections[j])-correction*wj
		if not changed:
			break
		for i in range(result.size()):
			if movable[i]:
				result[i]=in_bounds(Vector3(result[i])+Vector3(corrections[i]).limit_length(maxf(0.04,dt*7.5)),center,radius)
	return result

# A positional correction is not an impulse. Remove only relative inward
# velocity at a body contact so overlap repair cannot launch a fighter.
static func project_velocities(positions: Array,velocities: Array,movable: Array,collidable: Array,center: Vector3,radius: float) -> Array:
	var result: Array=velocities.duplicate()
	for pass_index in range(3):
		for i in range(result.size()):
			if not collidable[i]:
				continue
			for j in range(i+1,result.size()):
				if not collidable[j] or (not movable[i] and not movable[j]):
					continue
				var delta: Vector3=Vector3(positions[i])-Vector3(positions[j])
				delta.y=0.0
				if delta.length_squared()<0.000001 or delta.length()>GAP+0.018:
					continue
				var normal: Vector3=delta.normalized()
				var relative: Vector3=Vector3(result[i])-Vector3(result[j])
				var inward: float=minf(0.0,relative.dot(normal))
				if inward>=0.0:
					continue
				var wi: float=1.0 if movable[i] else 0.0
				var wj: float=1.0 if movable[j] else 0.0
				var correction: Vector3=normal*(-inward)/(wi+wj)
				result[i]=Vector3(result[i])+correction*wi
				result[j]=Vector3(result[j])-correction*wj
		for i in range(result.size()):
			if not movable[i]:
				result[i]=Vector3.ZERO
				continue
			var radial: Vector3=Vector3(positions[i])-center
			radial.y=0.0
			var velocity: Vector3=result[i]
			if radial.length()>=radius-0.006 and radial.length_squared()>0.000001:
				var normal: Vector3=radial.normalized()
				velocity-=normal*maxf(0.0,velocity.dot(normal))
			result[i]=velocity.limit_length(3.75)
	return result

static func move_all(actors: Array,fighters: Array,desired: Array,center: Vector3,radius: float,dt: float,blocked: Callable=Callable()) -> Array:
	var prior: Array=[]
	var wanted: Array=[]
	var velocities: Array=[]
	var movable: Array=[]
	var collidable: Array=[]
	var speed: Array=[]
	for i in range(actors.size()):
		var actor: Node3D=actors[i]
		var state: int=fighters[i].state
		var can_move: bool=state not in [F.KO,F.DOWN,F.GETUP,F.FINISH]
		var old: Vector3=actor.position
		var velocity: Vector3=actor.get_meta("boxing_root_velocity",Vector3.ZERO)
		velocity=next_velocity(velocity,Vector3(desired[i]),state==F.STAGGER,dt) if can_move else Vector3.ZERO
		var next: Vector3=in_bounds(old+velocity*dt,center,radius) if can_move else old
		if can_move and blocked.is_valid() and bool(blocked.call(next)):
			next=old
			velocity=Vector3.ZERO
			can_move=false
		prior.append(old)
		velocities.append(velocity)
		wanted.append(next)
		movable.append(can_move)
		collidable.append(state not in [F.KO,F.FINISH])
	var corrected:=project_positions(prior,wanted,movable,collidable,center,radius,dt)
	# If projection would move a fighter through static geometry, freeze
	# that proposal and solve the remaining movable bodies against it.
	if blocked.is_valid():
		for pass_index in range(actors.size()):
			var retry: bool=false
			for i in range(actors.size()):
				if movable[i] and bool(blocked.call(corrected[i])):
					movable[i]=false
					wanted[i]=prior[i]
					velocities[i]=Vector3.ZERO
					retry=true
			if not retry:
				break
			corrected=project_positions(prior,wanted,movable,collidable,center,radius,dt)
	var resolved_velocity:=project_velocities(corrected,velocities,movable,collidable,center,radius)
	for i in range(actors.size()):
		var actor: Node3D=actors[i]
		actor.position=corrected[i]
		var actual: Vector3=(Vector3(corrected[i])-Vector3(prior[i]))/maxf(dt,0.0001)
		actor.set_meta("boxing_root_velocity",resolved_velocity[i])
		speed.append(minf(actual.length(),3.75))
	return speed
