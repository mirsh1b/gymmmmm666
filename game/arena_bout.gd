extends RefCounted
const Fighter=preload("res://combat_fighter.gd")
const AI=preload("res://combat_ai.gd")
const Pose=preload("res://combat_animation.gd")
const Athlete=preload("res://athlete.gd")
const Train=preload("res://npc_training.gd")
const Cosmetics=preload("res://cosmetic_catalog.gd")
const Wire=preload("res://arena_wire.gd")
const Contact=preload("res://combat_contact.gd")
const Relations=preload("res://arena_relationships.gd")
const FaceDamage=preload("res://face_damage.gd")
const FightFX=preload("res://combat_fx.gd")
var ids: Array=[]
var profiles: Array=[]
var actors: Array=[]
var fighters: Array=[]
var brains: Array=[]
var center:=Vector3.ZERO
var clock:=0.0
var result_time:=0.0
var winner:=-1
var hits:=0
var event:=0
var finished:=false
var recorded:=false
var dispute_reason:=-1
var ranked:=false
var contact_count:=0
var effects: Node3D
var last_impact: Array=[]

func setup(parent: Node, slot: int,pair: Array,roster: Array,seed_value: int,experience: Array=[]) -> void:
	ids=pair.duplicate()
	effects=FightFX.new()
	parent.add_child(effects)
	center=Wire.CENTERS[slot]
	for i in range(2):
		var p: Dictionary=roster[int(ids[i])].duplicate(true)
		p.mass=Train.mass(p)
		p.combat_skill=Relations.merged(p,experience[int(ids[i])] if int(ids[i])<experience.size() else [])
		p.outfit=Cosmetics.npc_outfit(p)
		profiles.append(p)
		var f:=Fighter.new()
		f.configure(p)
		fighters.append(f)
		var brain:=AI.new()
		brain.configure(p,seed_value+i*913,int(ids[i]))
		brains.append(brain)
		var actor:=Athlete.new()
		parent.add_child(actor)
		actor.set_height_cm(p.get("height_cm",178))
		actor.position=center+Vector3(-0.88 if i==0 else 0.88,0,0)
		actor.rotation.y=-PI*0.5 if i==0 else PI*0.5
		actor.anatomical_model.set_hairstyle(int(p.hair))
		actor.anatomical_model.set_outfit(p.outfit)
		actor.anatomical_model.set_face_damage(p.get("face_damage",[]))
		actor.anatomical_model.set_physique(p.get("physique",{}),p.growth,int(ids[i]))
		actor.anatomical_model.set_physiology(p.get("local_pump",[]),0.0)
		actor.set_meta("boxing_arena_center",center)
		actor.walk(0.0,0.0,p.growth)
		actors.append(actor)
	for i in range(2):
		Pose.pose(actors[i],fighters[i],profiles[i].growth,0.0,0.0,1.0/60.0,1.0,0.0)

func frame() -> Array:
	return [Wire.pack(actors[0],int(ids[0]),fighters[0],profiles[0]),Wire.pack(actors[1],int(ids[1]),fighters[1],profiles[1])]

func dispose() -> void:
	if is_instance_valid(effects):
		effects.queue_free()
	effects=null
	last_impact.clear()
	for a in actors:
		if is_instance_valid(a):
			a.hide()
			a.queue_free()
	actors.clear()

func aim(a: Node3D,b: Node3D,fighter: Fighter) -> Vector3:
	var p: Dictionary=b.last_pose
	var shoulder: Vector3=p.get("shoulder",Vector3(0,1.4,0))
	var head: Vector3=p.get("head",Vector3(0,1.7,0))
	var local_point: Vector3
	if fighter.state==Fighter.FINISH:
		local_point=shoulder.lerp(head,0.72)
	elif fighter.state==Fighter.HEAVY and Pose.heavy_style(fighter)==2:
		local_point=Vector3(p.get("hip",Vector3(0,0.88,0))).lerp(shoulder,0.40)+Vector3(0,0.04,-0.08)
	else:
		local_point=shoulder.lerp(head,0.50)+Vector3(0,0,-0.10)
	return a.to_local(b.to_global(local_point))

func finish_move(a: Node3D,b: Node3D,f: Fighter,dt: float) -> float:
	var old: Vector3=a.position
	if not a.has_meta("finish_origin") or f.age<=0.0001:
		a.set_meta("finish_origin",old)
	var start: Vector3=a.get_meta("finish_origin")
	var hip: Vector3=b.to_global(Vector3(b.last_pose.hip))
	var shoulder: Vector3=b.to_global(Vector3(b.last_pose.shoulder))
	var target: Vector3=hip.lerp(shoulder,0.30)
	target.y=center.y
	target=center+(target-center).limit_length(2.27)
	var progress:=clampf((f.age+dt)/maxf(f.duration,0.001),0.0,1.0)
	a.position=old.move_toward(start.lerp(target,smoothstep(0.0,0.27,progress)*(1.0-smoothstep(0.84,1.0,progress))),7.0*dt)
	var forward: Vector3=b.to_global(Vector3(b.last_pose.head))-hip
	forward.y=0.0
	if forward.length_squared()>0.02:
		a.rotation.y=rotate_toward(a.rotation.y,atan2(-forward.x,-forward.z),dt*11.0)
	return old.distance_to(a.position)/maxf(dt,0.0001)

func resolve(side: int,info: Dictionary,contacts: Array,dt: float) -> void:
	if info.is_empty():
		return
	var f: Fighter=fighters[side]
	var other: Fighter=fighters[1-side]
	var actor: Node3D=actors[side]
	var target: Node3D=actors[1-side]
	var action:=int(info.action)
	for collision in contacts:
		var bit:=1<<int(collision.index)
		if (f.physical_hits&bit)!=0:
			continue
		f.physical_hits|=bit
		contact_count+=1
		var out: String=other.receive_finish(f.attack_damage(action),true) if action==Fighter.FINISH else other.receive(f.attack_damage(action),action==Fighter.HEAVY,bool(collision.guard),true)
		FaceDamage.apply_contact(target,collision,f.attack_damage(action),out)
		if out in ["hit","down","ko","block","ground_hit"]:
			event=maxi(event,2 if out in ["down","ko"] else 1)
			hits+=1
			if out in ["hit","down","ko","ground_hit"]:
				var impact_point: Vector3=Vector3(collision.point)
				var impact_normal: Vector3=Vector3(collision.get("normal",Vector3.UP)).normalized()
				if impact_normal.length_squared()<0.001:
					impact_normal=Vector3.UP
				var impact_index: int=clampi(int(collision.index),0,4)
				var is_finish: bool=action==Fighter.FINISH
				var heavy: bool=action==Fighter.HEAVY
				var is_ko: bool=out=="ko"
				if is_instance_valid(effects):
					if is_finish:
						effects.finish_burst(impact_point,is_ko,impact_normal,impact_index)
					else:
						effects.hit(impact_point,impact_normal,heavy,is_ko)
				last_impact=[impact_point.x,impact_point.y,impact_point.z,impact_normal.x,impact_normal.y,impact_normal.z,1 if is_finish else 0,1 if heavy else 0,1 if is_ko else 0,impact_index]
			if out!="block":
				f.hits+=1
				if action!=Fighter.FINISH:
					f.clean_hits+=1
			var rig=target.get_meta("combat_ragdoll",null)
			var direction: Vector3=Vector3(collision.direction).rotated(Vector3.UP,-target.global_rotation.y)
			if rig!=null:
				rig.rebase(target)
				if out in ["down","ko"] and action!=Fighter.FINISH:
					other.ko_source=target.last_pose.duplicate(true)
					other.ko_side=float(f.side)
					rig.release(direction,action==Fighter.HEAVY)
				else:
					rig.impact(direction,f.attack_damage(action),action==Fighter.HEAVY,out=="block",target.to_local(Vector3(collision.point)))
			if out in ["hit","block"]:
				Pose.react(target,float(f.side),action==Fighter.HEAVY,out=="block",Pose.reaction_zone(target,collision),float(collision.get("closing_speed",3.0)))
		if action!=Fighter.FINISH:
			f.physical_resolved=true
			return
	if float(info.age)+dt>=Contact.active_window(action,float(info.contact),float(info.duration),dt).y:
		f.physical_resolved=true

# Ground animations can leave the two roots closer than the normal gap.
# Never require a full gap in a single movement step to escape an overlap.
func repair_upright_overlap(dt: float) -> void:
	for f in fighters:
		if not Contact.upright_for_separation(f.state):
			return
	var a: Node3D=actors[0]
	var b: Node3D=actors[1]
	var delta:=a.position-b.position
	delta.y=0.0
	var gap:=delta.length()
	var anatomical:=Contact.trunk_separation(Contact.snapshot(a,fighters[0].guarding),Contact.snapshot(b,fighters[1].guarding)).limit_length(maxf(dt,0.0)*1.8)
	if gap>=0.72 and anatomical.length_squared()<0.000001:
		return
	var root_correction:=Vector3.ZERO
	if gap<0.72:
		var outward:=delta.normalized()
		if gap<0.0001:
			var radial:=a.position-center
			radial.y=0.0
			outward=Vector3(-radial.z,0,radial.x).normalized() if radial.length_squared()>0.01 else Vector3.RIGHT
		root_correction=outward*minf((0.72-gap)*0.5,maxf(dt,0.0)*2.5)
	var correction:=root_correction+anatomical*0.5
	var next_a:=center+(a.position+correction-center).limit_length(2.27)
	var next_b:=center+(b.position-correction-center).limit_length(2.27)
	if next_a.distance_to(next_b)>gap:
		a.position=next_a
		b.position=next_b

func step(dt: float) -> void:
	if is_instance_valid(effects):
		effects.step(dt)
	if finished:
		return
	clock+=dt
	var speed: Array=[0.0,0.0]
	var before: Array=[]
	var info: Array=[]
	if winner<0:
		repair_upright_overlap(dt)
		var moves: Array=[]
		for i in range(2):
			var a: Node3D=actors[i]
			var b: Node3D=actors[1-i]
			var f: Fighter=fighters[i]
			var direction: Vector3=b.position-a.position
			var m: Vector3=brains[i].step(dt,f,fighters[1-i],a.position,b.position,center,2.27,direction.length())
			moves.append(m*2.05*f.movement_factor())
		for i in range(2):
			before.append(Contact.snapshot(actors[i],fighters[i].guarding))
			info.append(Contact.action_info(fighters[i]))
		for i in range(2):
			var a: Node3D=actors[i]
			var b: Node3D=actors[1-i]
			var f: Fighter=fighters[i]
			if f.state==Fighter.FINISH:
				speed[i]=finish_move(a,b,f,dt)
				continue
			if f.state in [Fighter.DOWN,Fighter.KO,Fighter.GETUP]:
				continue
			var direction: Vector3=b.position-a.position
			a.rotation.y=rotate_toward(a.rotation.y,atan2(-direction.x,-direction.z),dt*10.0)
			var next: Vector3=center+(a.position+Vector3(moves[i])*dt-center).limit_length(2.27)
			if next.distance_to(b.position)>=0.72 or next.distance_to(b.position)>a.position.distance_to(b.position)+0.00001:
				speed[i]=a.position.distance_to(next)/maxf(dt,0.0001)
				a.position=next
		for i in range(2):
			var f: Fighter=fighters[i]
			var other: Fighter=fighters[1-i]
			if f.state==Fighter.DOWN and f.age>=0.76:
				var rag=actors[i].get_meta("combat_ragdoll",null)
				f.ko_landed=rag!=null and rag.landed
			if not (other.state==Fighter.FINISH and f.state==Fighter.DOWN):
				f.tick(dt)
	else:
		result_time+=dt
		for f in fighters:
			if f.state in [Fighter.DOWN,Fighter.GETUP]:
				f.tick(dt)
		if result_time>=2.2:
			finished=true
	var aims: Array=[aim(actors[0],actors[1],fighters[0]),aim(actors[1],actors[0],fighters[1])]
	for i in range(2):
		Pose.pose(actors[i],fighters[i],profiles[i].growth,clock,float(speed[i]),dt,1.0,result_time,aims[i])
	if winner>=0:
		return
	repair_upright_overlap(dt)
	var after: Array=[Contact.snapshot(actors[0],fighters[0].guarding),Contact.snapshot(actors[1],fighters[1].guarding)]
	var contacts: Array=[Contact.contacts(info[0],before[0],after[0],before[1],after[1],dt),Contact.contacts(info[1],before[1],after[1],before[0],after[0],dt)]
	for i in range(2):
		resolve(i,info[i],contacts[i],dt)
	var fa: Fighter=fighters[0]
	var fb: Fighter=fighters[1]
	if (fa.state==Fighter.KO or fb.state==Fighter.KO or clock>=90.0) and fa.state!=Fighter.FINISH and fb.state!=Fighter.FINISH:
		var diff:=fa.health/fa.max_health-fb.health/fb.max_health
		winner=int(ids[0]) if diff>0.001 or (absf(diff)<=0.001 and fa.hits>=fb.hits) else int(ids[1])
		event=3
