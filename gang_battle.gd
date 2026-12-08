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
const RootMotion=preload("res://combat_motion.gd")
const Damage=preload("res://face_damage.gd")
const RADIUS=4.5
const LIMIT=90.0
var ids:Array=[]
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
func setup(parent:Node,roster:Array,selected:Array,c:Vector3,seed_value:int)->void:
	ids=selected.duplicate()
	center=c
	for i in range(10):
		var id:int=ids[i]
		var p:Dictionary=roster[id].duplicate(true)
		p.mass=Train.mass(p)
		p.outfit=Cosmetics.npc_outfit(p)
		profiles.append(p)
		var f:=F.new()
		f.configure(p)
		f.configure_visual(p,id)
		fighters.append(f)
		var brain:=AI.new()
		brain.configure(p,seed_value+i*913,id)
		brains.append(brain)
		var actor:=Athlete.new()
		parent.add_child(actor)
		actor.set_height_cm(p.get("height_cm",178))
		actor.position=start_point(center,i)
		actor.rotation.y=-PI*0.5 if i<5 else PI*0.5
		actor.anatomical_model.set_hairstyle(int(p.hair))
		actor.anatomical_model.set_outfit(p.outfit)
		actor.anatomical_model.set_physique(p.get("physique",{}),p.growth,id)
		actor.anatomical_model.set_face_damage(p.get("face_damage",[]))
		actor.walk(0.0,0.0,p.growth)
		actors.append(actor)
		targets.append(i+5 if i<5 else i-5)
		Pose.pose(actor,f,p.growth,0.0,0.0,1.0/60.0,1.0,0.0)
func alive(t:int)->int:
	var count:=0
	for i in range(t*5,t*5+5):
		if fighters[i].state!=F.KO: count+=1
	return count
# Retain a viable opponent between actions. Prefer an unoccupied rival
# when a previous matchup ends, rather than stacking the entire team on one.
func target_for(i:int)->int:
	var f:F=fighters[i]
	if f.state in [F.KO,F.DOWN,F.GETUP]:
		return -1
	var previous:int=targets[i]
	var valid: bool=previous>=0 and previous<10 and (i<5)!=(previous<5) and fighters[previous].state not in [F.KO,F.DOWN,F.GETUP]
	# A committed animation cannot switch opponents halfway through.
	if f.state in [F.QUICK,F.HEAVY]:
		return previous if valid else -1
	if valid:
		if f.state==F.DODGE or actors[i].position.distance_to(actors[previous].position)<5.5:
			return previous
	var best:=-1
	var score:=INF
	for j in range(5 if i<5 else 0,10 if i<5 else 5):
		if fighters[j].state in [F.KO,F.DOWN,F.GETUP]: continue
		var assigned:=0
		for k in range(0 if i<5 else 5,5 if i<5 else 10):
			if k!=i and fighters[k].state not in [F.KO,F.DOWN,F.GETUP] and int(targets[k])==j:
				assigned+=1
		var cost:float=actors[i].position.distance_to(actors[j].position)+float(assigned)*2.0
		if cost<score:
			score=cost
			best=j
	return best
func frame()->Array:
	var result:Array=[]
	for i in range(10):
		result.append(Wire.pack(actors[i],int(ids[i]),fighters[i],profiles[i]))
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
	if info.is_empty() or j<0 or (i<5)==(j<5): return
	var f:F=fighters[i]
	var other:F=fighters[j]
	var action:int=info.action
	if action not in [F.QUICK,F.HEAVY] or f.physical_resolved: return
	for collision in contacts:
		f.physical_resolved=true
		var attacking_rig=actors[i].get_meta("combat_ragdoll",null)
		if attacking_rig!=null and collision.has("center"):
			var anchor: Dictionary=collision.duplicate()
			anchor.target_index=j
			attacking_rig.resist_hand(actors[i],int(collision.side),Vector3(collision.center),Vector3(collision.normal),Contact.fist(actors[i].anatomical_model,int(collision.side)),anchor)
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
			var world_direction: Vector3=Contact.impact_direction(collision)
			var transfer: float=clampf(float(collision.get("closing_speed",3.0))/3.0,0.65,1.25)
			if rig!=null:
				var direction:Vector3=world_direction.rotated(Vector3.UP,-target.global_rotation.y)
				rig.rebase(target)
				rig.impact(direction,amount*transfer,action==F.HEAVY,out=="block",target.to_local(Vector3(collision.point)))
				if out in ["down","ko"]:
					other.ko_source=target.last_pose.duplicate(true)
					other.ko_side=float(f.side)
					rig.release(direction,action==F.HEAVY)
			if out in ["hit","block"]:
				RootMotion.add_recoil(target,world_direction,amount,action==F.HEAVY,out=="block",transfer)
				Pose.react(target,float(f.side),action==F.HEAVY,out=="block",collision)
		break
	if float(info.age)+dt>=Contact.active_window(action,float(info.contact),float(info.duration)).y: f.physical_resolved=true
func step(dt:float)->void:
	if finished: return
	clock+=dt
	if winner!=-2:
		result_time+=dt
		for i in range(10):
			var f:F=fighters[i]
			if f.state in [F.DOWN,F.GETUP]: f.tick(dt)
			Pose.pose(actors[i],f,profiles[i].growth,clock,0.0,dt,1.0,result_time)
		finished=result_time>=2.2
		return
	var before:Array=[]
	var info:Array=[]
	var speed:Array=[]
	var moves:Array=[]
	for i in range(10):
		var a:Node3D=actors[i]
		var f:F=fighters[i]
		var j:=target_for(i)
		targets[i]=j
		var m:=Vector3.ZERO
		if j>=0 and f.state!=F.KO:
			var b:Node3D=actors[j]
			m=brains[i].step(dt,f,fighters[j],a.position,b.position,center,RADIUS,a.position.distance_to(b.position))*2.05*f.movement_factor()
		moves.append(m)
		before.append(Contact.snapshot(a,f.guarding))
		info.append(Contact.action_info(f))
	for i in range(10):
		var a:Node3D=actors[i]
		var f:F=fighters[i]
		var j:int=targets[i]
		var old:Vector3=a.position
		if j>=0 and f.state not in [F.DOWN,F.KO,F.GETUP]:
			var direction:Vector3=actors[j].position-old
			a.rotation.y=rotate_toward(a.rotation.y,atan2(-direction.x,-direction.z),dt*10.0)
	speed=RootMotion.move_all(actors,fighters,moves,center,RADIUS,dt)
	for i in range(10):
		var a: Node3D=actors[i]
		var f:F=fighters[i]
		if f.state==F.DOWN and f.age>=0.76:
			var rag=a.get_meta("combat_ragdoll",null)
			f.ko_landed=rag!=null and rag.landed
		f.tick(dt)
	# Avoid constructing an extra set of anatomical capsules when no
	# hand constraint is active. Cache only the actual contacted targets.
	var current: Array=[]
	current.resize(10)
	for i in range(10):
		var rig=actors[i].get_meta("combat_ragdoll",null)
		if rig==null or not rig.has_active_contacts():
			continue
		for hand in range(2):
			var contact: Dictionary=rig.hand_contacts[hand]
			var j: int=int(contact.get("target_index",-1))
			if j>=0 and j<10 and current[j]==null:
				current[j]=Contact.snapshot(actors[j],fighters[j].guarding)
		rig.follow_group_contacts(current)
	var aims: Array=[]
	for i in range(10):
		aims.append(aim(i,int(targets[i])))
	for i in range(10):
		Pose.pose(actors[i],fighters[i],profiles[i].growth,clock,float(speed[i]),dt,1.0,0.0,aims[i])
	for i in range(10):
		var rig=actors[i].get_meta("combat_ragdoll",null)
		if rig!=null:
			rig.try_support_fall(actors[i],fighters[i])
	var after:Array=[]
	for i in range(10): after.append(Contact.snapshot(actors[i],fighters[i].guarding))
	var contacts: Array=[]
	var interrupted: Array=[]
	for i in range(10):
		var j: int=targets[i]
		contacts.append(Contact.contacts(info[i],before[i],after[i],before[j],after[j],dt) if j>=0 and not info[i].is_empty() else [])
		interrupted.append(INF)
		if j>=0 and contacts[i].is_empty() and not info[i].is_empty():
			resolve(i,j,info[i],[],dt)
	for entry in Contact.ordered_events(contacts,targets):
		var i: int=int(entry.from)
		var j: int=int(entry.to)
		if float(entry.time)>float(interrupted[i])+0.08:
			continue
		resolve(i,j,info[i],[entry.hit],dt)
		if fighters[j].state in [F.STAGGER,F.DOWN,F.KO]:
			interrupted[j]=minf(float(interrupted[j]),float(entry.time))
	var west:=alive(0)
	var east:=alive(1)
	if west==0 or east==0 or clock>=LIMIT:
		if west==east:
			var score:Array=[0.0,0.0]
			for i in range(10): score[0 if i<5 else 1]+=fighters[i].health/maxf(1.0,fighters[i].max_health)
			winner=-1 if absf(float(score[0])-float(score[1]))<0.001 else (0 if score[0]>score[1] else 1)
		else: winner=0 if west>east else 1
