extends RefCounted
# Shared ten-person combat field. Reuse the game's skinned fighters and contact solver.
const F=preload("res://combat_fighter.gd")
const AI=preload("res://combat_ai.gd")
const Pose=preload("res://combat_animation.gd")
const Athlete=preload("res://athlete.gd")
const Train=preload("res://npc_training.gd")
const Cosmetics=preload("res://cosmetic_catalog.gd")
const Wire=preload("res://arena_wire.gd")
const Contact=preload("res://combat_contact.gd")
const Damage=preload("res://face_damage.gd")
const RADIUS=4.5
const LIMIT=90.0
var ids:Array=[]
var team_split:int=5
var field_radius:float=RADIUS
var human_inputs:Dictionary={}
var human_roles:Dictionary={}
var human_marks:Dictionary={}
var human_attacks:Dictionary={}
var human_targets:Dictionary={}
# Manual target selection stays locked until that opponent is incapacitated.
var human_locked_targets:Dictionary={}
var practice:=false
var velocities:Array[Vector3]=[]
var dodge_directions:Dictionary={}
var flank_side:Dictionary={}
var hit_targets:Dictionary={}
func team_of(i:int)->int:
	return 0 if i<team_split else 1
var profiles:Array=[]
var actors:Array=[]
var fighters:Array=[]
var brains:Array=[]
var targets:Array=[]
var center:=Vector3.ZERO
var clock:=0.0
var winner:int=-2
var finished:=false
var result_time:=0.0
var hits:=0
static func start_point(c:Vector3,i:int)->Vector3:
	return c+Vector3(-2.2 if i<5 else 2.2,0,float(i%5-2)*1.5)
func setup(parent:Node,roster:Array,selected:Array,c:Vector3,seed_value:int,west_size:int=5,players:Dictionary={},radius:float=RADIUS)->void:
	assert(west_size>0 and west_size<selected.size() and west_size<=5 and selected.size()-west_size<=5)
	team_split=west_size
	field_radius=radius
	practice=not players.is_empty()
	ids=selected.duplicate()
	center=c
	for i in range(ids.size()):
		var id:int=ids[i]
		var p:Dictionary=players[id].duplicate(true) if players.has(id) else roster[id].duplicate(true)
		p.mass=Train.mass(p)
		if players.has(id):
			human_roles[i]=str(p.get("role","local"))
		else:
			p.outfit=Cosmetics.npc_outfit(p)
		profiles.append(p)
		var f:=F.new()
		f.configure(p)
		fighters.append(f)
		var brain:=AI.new()
		if not players.has(id):
			brain.configure(p,seed_value+i*913,id)
		brains.append(brain)
		var actor:=Athlete.new()
		parent.add_child(actor)
		actor.set_height_cm(p.get("height_cm",178))
		var side_index:int=i if i<team_split else i-team_split
		var side_size:int=team_split if i<team_split else ids.size()-team_split
		var spacing:float=0.88 if practice else 1.5
		var flank:float=1.15 if practice else 2.2
		if practice:
			actor.set_meta("boxing_arena_center",center)
		actor.position=center+Vector3(-flank if i<team_split else flank,0,(float(side_index)-float(side_size-1)*0.5)*spacing)
		actor.rotation.y=-PI*0.5 if i<team_split else PI*0.5
		actor.anatomical_model.set_hairstyle(int(p.hair))
		actor.anatomical_model.set_outfit(p.outfit)
		actor.anatomical_model.set_physique(p.get("physique",{}),p.growth,id)
		if p.get("physique_packet",[]) is Array and not p.get("physique_packet",[]).is_empty():
			actor.anatomical_model.set_physique_packet(p.physique_packet,p.growth)
		actor.anatomical_model.set_face_damage(p.get("face_damage",[]))
		actor.walk(0.0,0.0,p.growth)
		actors.append(actor)
		velocities.append(Vector3.ZERO)
		targets.append(team_split+(i%(ids.size()-team_split)) if i<team_split else (i-team_split)%team_split)
		Pose.pose(actor,f,p.growth,0.0,0.0,1.0/60.0,1.0,0.0)
func alive(t:int)->int:
	var count:=0
	for i in range(0 if t==0 else team_split,team_split if t==0 else ids.size()):
		if fighters[i].state!=F.KO: count+=1
	return count
# Retain a viable opponent between actions. Prefer an unoccupied rival
# when a previous matchup ends, rather than stacking the entire team on one.
func accept_input(role:String,data:Dictionary)->void:
	var i:int=-1
	for key in human_roles:
		if human_roles[key]==role:
			i=int(key)
			break
	if i<0 or winner!=-2 or int(data.get("seq",-1))<=int(human_marks.get(i,-1)):
		return
	human_marks[i]=int(data.seq)
	var move:Array=data.get("move",[0,0])
	if move.size()!=2:
		return
	human_inputs[i]={"move":Vector2(float(move[0]),float(move[1])).limit_length(1.0),"guard":bool(data.get("guard",false)),"seen":clock}
	var attack:int=int(data.get("attack",0))
	if attack in [F.QUICK,F.HEAVY,F.DODGE]:
		human_attacks[i]=attack
	var target_steps:int=clampi(int(data.get("target",0)),0,5)
	if target_steps>0:
		human_targets[i]=mini(5,int(human_targets.get(i,0))+target_steps)

func human_move(i:int,j:int)->Vector3:
	var f:F=fighters[i]
	var input:Dictionary=human_inputs.get(i,{})
	if input.is_empty() or clock-float(input.get("seen",-10.0))>0.40:
		f.set_guard(false)
		human_attacks.erase(i)
		return Vector3.ZERO
	var move:Vector2=input.move
	f.set_guard(bool(input.guard))
	var attack:int=int(human_attacks.get(i,0))
	human_attacks.erase(i)
	if j<0 or f.state in [F.DOWN,F.KO,F.GETUP]:
		return Vector3.ZERO
	var forward:Vector3=(actors[j].position-actors[i].position).normalized()
	var lateral:Vector3=forward.cross(Vector3.UP).normalized()
	var direction:Vector3=(lateral*move.x+forward*move.y).limit_length(1.0)
	if attack>0 and f.begin(attack) and attack==F.DODGE:
		dodge_directions[i]=direction.normalized() if direction.length_squared()>0.01 else -forward
	if f.state==F.DODGE:
		direction=Vector3(dodge_directions.get(i,-forward))
	else:
		dodge_directions.erase(i)
	return direction*2.30*f.movement_factor()

func next_enemy(i:int,previous:int)->int:
	var first:int=team_split if i<team_split else 0
	var last:int=ids.size() if i<team_split else team_split
	var count:int=last-first
	if count<=0:
		return -1
	for k in range(count):
		var candidate:int=first+posmod(previous-first+1+k,count)
		if fighters[candidate].state not in [F.KO,F.DOWN,F.GETUP]:
			return candidate
	return -1

# One AI teammate peels off to protect a badly hurt or grounded ally.
# It chooses the nearest active threat, while the closest available AI helper
# takes the assignment. Human-controlled fighters always keep player control.
func support_target_for(i:int)->int:
	if not practice or human_roles.has(i):
		return -1
	var ally_first:int=0 if i>=team_split else team_split
	var ally_last:int=team_split if i>=team_split else ids.size()
	var enemy_first:int=team_split if i<team_split else 0
	var enemy_last:int=ids.size() if i<team_split else team_split
	var best_target:int=-1
	var best_priority:float=INF
	for ally in range(ally_first,ally_last):
		if ally==i or fighters[ally].state==F.KO:
			continue
		var ally_state:int=fighters[ally].state
		var health_ratio:float=fighters[ally].health/maxf(1.0,fighters[ally].max_health)
		var grounded:bool=ally_state in [F.DOWN,F.GETUP]
		if not grounded and health_ratio>0.38:
			continue
		var helper:int=-1
		var helper_distance:float=INF
		for candidate in range(ally_first,ally_last):
			if candidate==ally or human_roles.has(candidate) or fighters[candidate].state in [F.KO,F.DOWN,F.GETUP]:
				continue
			var distance:float=actors[candidate].position.distance_to(actors[ally].position)
			if distance<helper_distance:
				helper_distance=distance
				helper=candidate
		if helper!=i:
			continue
		var threat:int=-1
		var threat_distance:float=INF
		for enemy in range(enemy_first,enemy_last):
			if fighters[enemy].state in [F.KO,F.DOWN,F.GETUP]:
				continue
			var distance:float=actors[enemy].position.distance_to(actors[ally].position)
			if distance<3.25 and distance<threat_distance:
				threat_distance=distance
				threat=enemy
		if threat<0:
			continue
		var priority:float=threat_distance+health_ratio*1.6+(0.0 if grounded else 0.35)
		if priority<best_priority:
			best_priority=priority
			best_target=threat
	return best_target

func target_for(i:int)->int:
	var f:F=fighters[i]
	if f.state in [F.KO,F.DOWN,F.GETUP]:
		return -1
	var previous:int=targets[i]
	# Player target selection is authoritative until the selected opponent
	# goes down. Distance-based auto-targeting must not override a deliberate Tab.
	if human_roles.has(i):
		if human_targets.has(i) and f.state==F.IDLE:
			var steps:int=clampi(int(human_targets[i]),1,5)
			human_targets.erase(i)
			var cursor:int=int(human_locked_targets.get(i,previous))
			for _step in range(steps):
				var candidate:=next_enemy(i,cursor)
				if candidate<0:
					break
				cursor=candidate
			if cursor>=0 and cursor!=previous:
				human_locked_targets[i]=cursor
				return cursor
		if human_locked_targets.has(i):
			var locked:int=int(human_locked_targets[i])
			if locked>=0 and locked<ids.size() and team_of(i)!=team_of(locked) and fighters[locked].state not in [F.KO,F.DOWN,F.GETUP]:
				return locked
			human_locked_targets.erase(i)
	else:
		var support_target:int=support_target_for(i)
		if support_target>=0:
			return support_target
	if previous>=0 and previous<ids.size() and team_of(i)!=team_of(previous) and fighters[previous].state not in [F.KO,F.DOWN,F.GETUP]:
		if f.state in [F.QUICK,F.HEAVY,F.DODGE] or actors[i].position.distance_to(actors[previous].position)<5.5:
			return previous
	var best:=-1
	var score:=INF
	var first:int=team_split if i<team_split else 0
	var last:int=ids.size() if i<team_split else team_split
	var team_size:int=team_split if i<team_split else ids.size()-team_split
	var focus_pressure:float=2.25+float(team_size)*0.35
	for j in range(first,last):
		if fighters[j].state in [F.KO,F.DOWN,F.GETUP]:
			continue
		var assigned:=0
		for k in range(0 if i<team_split else team_split,team_split if i<team_split else ids.size()):
			if k!=i and fighters[k].state not in [F.KO,F.DOWN,F.GETUP] and int(targets[k])==j:
				assigned+=1
		var cost:float=actors[i].position.distance_to(actors[j].position)+float(assigned)*focus_pressure
		if cost<score:
			score=cost
			best=j
	return best
func frame()->Array:
	var result:Array=[]
	for i in range(ids.size()):
		result.append(Wire.pack(actors[i],int(ids[i]),fighters[i],profiles[i]))
	return result
func status_frame()->Array:
	var result:Array=[]
	for i in range(fighters.size()):
		var f:F=fighters[i]
		result.append([clampf(f.stamina/maxf(1.0,f.max_stamina),0.0,1.0),int(targets[i]),f.state])
	return result

func dispose()->void:
	for a in actors:
		if is_instance_valid(a):
			a.hide()
			a.queue_free()
	actors.clear()
func aim(i:int,j:int)->Vector3:
	if j<0: return Vector3(0,1.45,-1)
	var b:Node3D=actors[j]
	return actors[i].to_local(b.to_global(Vector3(b.last_pose.shoulder).lerp(Vector3(b.last_pose.head),0.50)+Vector3(0,0,-0.10)))
func resolve(i:int,j:int,info:Dictionary,contacts:Array,dt:float)->void:
	if info.is_empty() or j<0 or team_of(i)==team_of(j): return
	var f:F=fighters[i]
	var other:F=fighters[j]
	var action:int=info.action
	if action not in [F.QUICK,F.HEAVY] or f.physical_resolved: return
	for collision in contacts:
		f.physical_resolved=true
		var amount:=f.attack_damage(action)
		var out:=other.receive(amount,action==F.HEAVY,bool(collision.guard),true)
		if out in ["hit","down","ko","block"]:
			hits+=1
			if out!="block":
				f.hits+=1
				f.clean_hits+=1
			var target:Node3D=actors[j]
			Damage.apply_contact(target,collision,amount,out)
			var rig=target.get_meta("combat_ragdoll",null)
			if rig!=null:
				var direction:Vector3=Vector3(collision.direction).rotated(Vector3.UP,-target.global_rotation.y)
				rig.rebase(target)
				if out in ["down","ko"]:
					other.ko_source=target.last_pose.duplicate(true)
					other.ko_side=float(f.side)
					rig.release(direction,action==F.HEAVY)
				else:
					rig.impact(direction,amount,action==F.HEAVY,out=="block",target.to_local(Vector3(collision.point)))
			if out in ["hit","block"]: Pose.react(target,float(f.side),action==F.HEAVY,out=="block")
		break
	if float(info.age)+dt>=Contact.active_window(action,float(info.contact),float(info.duration)).y: f.physical_resolved=true
# Group engagements need lateral space. A second attacker circles to the
# opposite side instead of chasing the exact same point as their teammate.
func coordinated_move(i:int,j:int,m:Vector3)->Vector3:
	if not practice or fighters[i].state!=F.IDLE or fighters[i].guarding:
		return m
	var primary:int=-1
	var closest:float=INF
	for k in range(ids.size()):
		if team_of(k)!=team_of(i) or int(targets[k])!=j or fighters[k].state in [F.KO,F.DOWN,F.GETUP]:
			continue
		var distance:float=actors[k].position.distance_to(actors[j].position)
		if distance<closest:
			closest=distance
			primary=k
	if primary<0 or primary==i:
		return m
	var radial:Vector3=actors[i].position-actors[j].position
	var other:Vector3=actors[primary].position-actors[j].position
	if radial.length()<0.01 or other.length()<0.01:
		return m
	if radial.normalized().dot(other.normalized())<0.25 or radial.length()>2.2:
		return m
	var side:float=float(flank_side.get(i,1.0 if i%2==0 else -1.0))
	flank_side[i]=side
	var orbit:Vector3=Vector3.UP.cross(radial.normalized())*side
	return (m*0.52+orbit*1.12).limit_length(2.05)

func separate_group(dt:float)->void:
	# Symmetric Jacobi correction removes update-order bias and allows
	# backing away even when surrounded. Never push a downed body upright.
	for iteration in range(4):
		var corrections:Array[Vector3]=[]
		corrections.resize(ids.size())
		corrections.fill(Vector3.ZERO)
		for i in range(ids.size()):
			if fighters[i].state in [F.KO,F.DOWN,F.GETUP]:
				continue
			for j in range(i+1,ids.size()):
				if fighters[j].state in [F.KO,F.DOWN,F.GETUP]:
					continue
				var delta:Vector3=actors[i].position-actors[j].position
				delta.y=0.0
				var length:float=delta.length()
				if length>=0.78:
					continue
				var normal:Vector3=delta/length if length>0.0001 else Vector3.RIGHT.rotated(Vector3.UP,float(i+j))
				var correction:Vector3=normal*minf(0.78-length,0.36)*0.5
				corrections[i]+=correction
				corrections[j]-=correction
		for i in range(ids.size()):
			actors[i].position=center+(actors[i].position+corrections[i]-center).limit_length(field_radius)

func step(dt:float)->void:
	if finished: return
	clock+=dt
	if winner!=-2:
		result_time+=dt
		for i in range(ids.size()):
			var f:F=fighters[i]
			if f.state in [F.DOWN,F.GETUP]: f.tick(dt)
			Pose.pose(actors[i],f,profiles[i].growth,clock,0.0,dt,1.0,result_time)
		finished=result_time>=2.2
		return
	var before:Array=[]
	var info:Array=[]
	var speed:Array=[]
	var moves:Array=[]
	for i in range(ids.size()):
		var a:Node3D=actors[i]
		var f:F=fighters[i]
		var j:=target_for(i)
		targets[i]=j
		var m:=Vector3.ZERO
		if human_roles.has(i):
			m=human_move(i,j)
		elif j>=0 and f.state!=F.KO:
			var b:Node3D=actors[j]
			m=brains[i].step(dt,f,fighters[j],a.position,b.position,center,field_radius,a.position.distance_to(b.position))*2.05*f.movement_factor()
			m=coordinated_move(i,j,m)
		moves.append(m)
		before.append(Contact.snapshot(a,f.guarding))
		info.append(Contact.action_info(f))
	for i in range(ids.size()):
		var a:Node3D=actors[i]
		var f:F=fighters[i]
		var j:int=targets[i]
		var old:Vector3=a.position
		if j>=0 and f.state not in [F.DOWN,F.KO,F.GETUP]:
			var direction:Vector3=actors[j].position-old
			a.rotation.y=rotate_toward(a.rotation.y,atan2(-direction.x,-direction.z),dt*10.0)
			var movement:Vector3=moves[i]
			if practice:
				velocities[i]=velocities[i].move_toward(movement,dt*(12.0 if f.state==F.DODGE else 8.5))
				movement=velocities[i]
			var next:Vector3=center+(old+movement*dt-center).limit_length(field_radius)
			for k in range(ids.size()):
				if practice or k==i or fighters[k].state==F.KO: continue
				var gap:Vector3=next-actors[k].position
				if gap.length()<0.73:
					var away:=gap.normalized() if gap.length_squared()>0.0001 else Vector3(1 if i%2==0 else -1,0,0)
					next+=away*minf(0.73-gap.length(),dt*2.5)
			a.position=center+(next-center).limit_length(field_radius)
		if practice and f.state in [F.KO,F.DOWN,F.GETUP]:
			velocities[i]=Vector3.ZERO
		speed.append(old.distance_to(a.position)/maxf(dt,0.0001))
		if f.state==F.DOWN and f.age>=0.76:
			var rag=a.get_meta("combat_ragdoll",null)
			f.ko_landed=rag!=null and rag.landed
		f.tick(dt)
	if practice:
		separate_group(dt)
	for i in range(ids.size()):
		Pose.pose(actors[i],fighters[i],profiles[i].growth,clock,float(speed[i]),dt,1.0,0.0,aim(i,int(targets[i])))
	var after:Array=[]
	for i in range(ids.size()): after.append(Contact.snapshot(actors[i],fighters[i].guarding))
	for i in range(ids.size()):
		var j:int=targets[i]
		if j>=0 and not info[i].is_empty() and fighters[i].state!=F.KO:
			if not practice:
				resolve(i,j,info[i],Contact.contacts(info[i],before[i],after[i],before[j],after[j],dt),dt)
				continue
			# One physical strike can connect with the first enemy intersecting
			# its swept fist, even if they intercept the selected opponent.
			var first:int=j
			var earliest:float=INF
			var contacts:Array=[]
			for k in range(ids.size()):
				if team_of(k)==team_of(i) or fighters[k].state in [F.KO,F.DOWN,F.GETUP] or actors[i].position.distance_to(actors[k].position)>2.0:
					continue
				var candidates:Array=Contact.contacts(info[i],before[i],after[i],before[k],after[k],dt)
				if not candidates.is_empty() and float(candidates[0].get("t",1.0))<earliest:
					earliest=float(candidates[0].get("t",1.0))
					first=k
					contacts=candidates
			resolve(i,first,info[i],contacts,dt)
	var west:=alive(0)
	var east:=alive(1)
	if west==0 or east==0 or clock>=LIMIT:
		if west==0 or east==0:
			winner=-1 if west==east else (0 if west>east else 1)
		else:
			var score:Array=[0.0,0.0]
			for i in range(ids.size()): score[team_of(i)]+=fighters[i].health/maxf(1.0,fighters[i].max_health)
			if practice:
				score[0]/=float(team_split)
				score[1]/=float(ids.size()-team_split)
			winner=-1 if absf(float(score[0])-float(score[1]))<0.001 else (0 if score[0]>score[1] else 1)
