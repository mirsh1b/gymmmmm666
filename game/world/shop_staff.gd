extends Node3D
## Staff operate the two permanent counters. They are not resident roster slots,
## competitors, traffic entries, remote peers, or objects in the scenery belt.
const Athlete=preload("res://athlete.gd")
const District=preload("res://district_map.gd")
const Uniform=preload("res://world/shop_workwear.gdshader")
const Balance=preload("res://training_balance.gd")
const POSITIONS:=[Vector3(-14.18,0,19),Vector3(14.18,0,19)]
const HEIGHT:=[174,190]
const MASS:=[70.,95.]
const IDENTITIES:=[30,31]
const STORES:=["grocery","sports"]
var staff:Array[Athlete]=[]
var growths:Array=[]
var clock:=0.0
func setup(park)->void:
	for index in 2:
		var actor:=Athlete.new()
		actor.name="GroceryKeeper" if index==0 else "SportsKeeper"
		actor.position=POSITIONS[index]
		# Athletes face local -Z; look across the worktop towards the customer.
		actor.rotation.y=-PI*.5 if index==0 else PI*.5
		add_child(actor)
		actor.set_height_cm(HEIGHT[index])
		var growth:Array=[]
		growth.resize(6);growth.fill((float(MASS[index])-50.)/50.)
		var physique:={"fat":20. if index==0 else 13.,"tone":2 if index==0 else 4}
		actor.anatomical_model.set_physique(physique,growth,IDENTITIES[index])
		actor.anatomical_model.set_hairstyle(6 if index==0 else 2)
		actor.anatomical_model.set_outfit([2,0,0,0] if index==0 else [7,1,0,0])
		actor.idle_clock=1.27+float(index)*2.1
		actor.walk(0.,0.,growth)
		# Each body owns its material; only these two actors draw a garment pass.
		var uniform:=ShaderMaterial.new()
		uniform.shader=Uniform
		uniform.set_shader_parameter("apron",index==0)
		uniform.set_shader_parameter("cotton",Color("#bcc0af") if index==0 else Color("#385664"))
		uniform.set_shader_parameter("trim",Color("#476447") if index==0 else Color("#baaa7a"))
		actor.anatomical_model.material_slots[0].next_pass=uniform
		actor.set_meta("store",STORES[index])
		actor.set_meta("identity",IDENTITIES[index])
		actor.set_meta("game_mass_kg",Balance.body_mass(growth))
		park.obstacle(POSITIONS[index],Vector2(.44,.44))
		staff.append(actor);growths.append(growth)
func _process(delta:float)->void:
	# Quiet service posture; real breathing and weight shifts use the actual rig.
	clock+=delta
	if clock<.075:return
	for i in staff.size():staff[i].walk(minf(clock,.13),0.,growths[i])
	clock=0.
