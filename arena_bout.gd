extends RefCounted
const Fighter=preload("res://combat_fighter.gd")
const AI=preload("res://combat_ai.gd")
const Pose=preload("res://combat_animation.gd")
const Athlete=preload("res://athlete.gd")
const Train=preload("res://npc_training.gd")
const Cosmetics=preload("res://cosmetic_catalog.gd")
const Wire=preload("res://arena_wire.gd")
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

func setup(parent: Node, slot: int,pair: Array,roster: Array,seed_value: int,experience: Array=[]) -> void:
	ids=pair.duplicate()
	center=Wire.CENTERS[slot]
	for i in range(2):
		var p: Dictionary=roster[int(ids[i])].duplicate(true)
		p.mass=Train.mass(p)
		if int(ids[i])<experience.size():
			p.combat_skill=experience[int(ids[i])]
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
		actor.position=center+Vector3(-0.88 if i==0 else 0.88,0,0)
		actor.rotation.y=-PI*0.5 if i==0 else PI*0.5
		actor.anatomical_model.set_hairstyle(int(p.hair))
		actor.anatomical_model.set_outfit(p.outfit)
		actor.walk(0.0,0.0,p.growth)
		actors.append(actor)

func frame() -> Array:
	return [Wire.pack(actors[0],int(ids[0]),fighters[0],profiles[0]),Wire.pack(actors[1],int(ids[1]),fighters[1],profiles[1])]

func dispose() -> void:
	for a in actors:
		if is_instance_valid(a):
			a.hide()
			a.queue_free()
	actors.clear()

func step(dt: float) -> void:
	if finished:
		return
	clock+=dt
	var speed: Array=[0.0,0.0]
	if winner<0:
		var moves: Array=[]
		for i in range(2):
			var a: Node3D=actors[i]
			var b: Node3D=actors[1-i]
			var f: Fighter=fighters[i]
			var direction: Vector3=b.position-a.position
			if f.state not in [Fighter.DOWN,Fighter.KO,Fighter.GETUP]:
				a.rotation.y=rotate_toward(a.rotation.y,atan2(-direction.x,-direction.z),dt*10.0)
			var m: Vector3=brains[i].step(dt,f,fighters[1-i],a.position,b.position,center,2.27,direction.length())
			moves.append(m*2.05*f.movement_factor())
		for i in range(2):
			var a: Node3D=actors[i]
			var b: Node3D=actors[1-i]
			var next: Vector3=center+(a.position+Vector3(moves[i])*dt-center).limit_length(2.27)
			if next.distance_to(b.position)>=0.72:
				speed[i]=a.position.distance_to(next)/maxf(dt,0.0001)
				a.position=next
		var actions: Array=[]
		var ages: Array=[fighters[0].age,fighters[1].age]
		for i in range(2):
			var f: Fighter=fighters[i]
			var other: Fighter=fighters[1-i]
			if f.state==Fighter.DOWN and f.age>=0.76:
				f.ko_landed=true
			actions.append(Fighter.IDLE if other.state==Fighter.FINISH and f.state==Fighter.DOWN else f.tick(dt))
		for i in range(2):
			var action:=int(actions[i])
			var a: Node3D=actors[i]
			var b: Node3D=actors[1-i]
			var f: Fighter=fighters[i]
			var other: Fighter=fighters[1-i]
			var out: String="miss"
			if f.state==Fighter.FINISH and a.position.distance_to(b.position)<=1.05:
				for cue in Fighter.FINISH_CUES:
					var moment: float=float(cue)*f.duration
					if float(ages[i])<moment and f.age>=moment:
						out=other.receive_finish(f.attack_damage(Fighter.FINISH)/float(Fighter.FINISH_CUES.size()),true)
			elif action in [Fighter.QUICK,Fighter.HEAVY] and Fighter.in_range(a.position,a.rotation.y,b.position,action):
				out=other.receive(f.attack_damage(action),action==Fighter.HEAVY)
			if out in ["hit","down","ko","block","ground_hit"]:
				event=2 if out in ["down","ko"] else 1
				hits+=1
				if out!="block":
					f.hits+=1
				if out in ["hit","block"]:
					Pose.react(b,float(f.side),action==Fighter.HEAVY,out=="block")
		var fa: Fighter=fighters[0]
		var fb: Fighter=fighters[1]
		if fa.state==Fighter.KO or fb.state==Fighter.KO or clock>=90.0:
			var diff:=fa.health/fa.max_health-fb.health/fb.max_health
			winner=int(ids[0]) if diff>0.001 or (absf(diff)<=0.001 and fa.hits>=fb.hits) else int(ids[1])
			event=3
	else:
		result_time+=dt
		if result_time>=2.2:
			finished=true
	for i in range(2):
		var a: Node3D=actors[i]
		var b: Node3D=actors[1-i]
		var f: Fighter=fighters[i]
		Pose.pose(a,f,profiles[i].growth,clock,float(speed[i]),dt,1.0,result_time,a.to_local(b.position+Vector3(0,1.4,0)))
