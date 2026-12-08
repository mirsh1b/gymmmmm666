extends SceneTree
const Crowd = preload("res://npc_crowd.gd")
const Train = preload("res://npc_training.gd")
const Origins = preload("res://npc_origins.gd")
const Social = preload("res://npc_social.gd")
const Dialogue = preload("res://npc_dialogue.gd")
const Remote = preload("res://remote_athlete.gd")
const Balance = preload("res://training_balance.gd")
const Faces = preload("res://npc_faces.gd")
var failures: int = 0

func _initialize() -> void:
	call_deferred("_run")

func check(value: bool,message: String) -> void:
	if not value:
		failures+=1
		push_error(message)

func _run() -> void:
	seed(154)
	var crowd := Crowd.new()
	crowd.become_authority([])
	check(crowd.profiles.size()==30 and crowd.agents.size()==30,"Thirty real profiles and agents")
	var physiques: Dictionary={}
	var bios: Dictionary={}
	var plans: Dictionary={}
	var names: Dictionary={}
	var faces: Dictionary={}
	var beards: Dictionary={}
	var face_shapes: Dictionary={}
	var aliases: Dictionary={}
	var initial_profiles: Array=crowd.profiles.duplicate(true)
	var initial_states: Array=crowd.snapshots()
	var remote := Remote.new()
	root.add_child(remote)
	remote.set_process(false)
	for i in range(30):
		var resident: Dictionary=crowd.profiles[i]
		check(int(resident.origin_slot)==i and int(resident.origin_version)==Origins.VERSION,"Stable resident origin %d"%i)
		var lowest: float=1.0
		for g in resident.growth:
			lowest=minf(lowest,float(g))
		check(lowest>0.0,"Every resident starts with trained muscles %d"%i)
		physiques[JSON.stringify(resident.growth)]=true
		names[resident.name]=true
		var alias:=Origins.nickname(resident)
		aliases[alias]=true
		check(not alias.is_empty() and Origins.display_name(resident)==str(resident.name)+" «"+alias+"»","Unique displayed alias %d"%i)
		check(Dialogue.answer(resident,[],{},"nickname")==Origins.nickname_story(resident) and Origins.nickname_story(resident).length()>50,"Personal nickname story %d"%i)
		var bio: String=Origins.biography(resident)
		check(bio.length()>100 and not Origins.advice(resident).is_empty(),"Individual lore %d"%i)
		bios[bio]=true
		plans[JSON.stringify(Origins.plan(resident))]=true
		check(resident.records.is_empty() and int(resident.sets)==0 and float(resident.training)==0.0,"Prior experience is not a fabricated live record")
		check(Dialogue.answer(resident,[],{},"personality")==bio,"Biography available in dialogue")
		var goal: Array=Social.goal(resident)
		check(goal==Origins.goals(resident)[0],"Individual initial goal")
		check(initial_states[i][13]==resident.growth,"Real physique in replicated pose")
		var copy: Dictionary=resident.duplicate(true)
		Origins.initialize(copy,i)
		check(copy==resident,"Origin migration is idempotent")
		var available: bool=false
		for ex in Origins.plan(resident):
			check(int(ex)>=0 and int(ex)<Balance.EXERCISE_COUNT,"Valid exercise ID")
			if Train.can_train(resident,int(ex),20.0 if int(ex)==6 else 0.0):
				available=true
		check(available,"Each resident has an achievable training exercise")
		for item in Origins.goals(resident):
			check(int(item[0])>=0 and int(item[0])<Balance.EXERCISE_COUNT and float(item[1])>=0.0 and float(item[1])<=Balance.max_weight(int(item[0])) and float(item[2])>0.0,"Valid goal")
		# The actual remote actor consumes the normal 19-channel pose packet.
		var packet: Array=JSON.parse_string(JSON.stringify(initial_states[i]))
		var identity: Dictionary=Faces.identity(i)
		faces[JSON.stringify(identity)]=true
		beards[int(identity.beard)]=true
		remote.actor.anatomical_model.set_npc_face(i)
		var model=remote.actor.anatomical_model
		var shape: PackedVector3Array=model.face_offsets
		face_shapes[hash(shape)]=true
		check(model.face_slot==i and int(model.material_slots[0].get_shader_parameter("beard_style"))==int(identity.beard),"Actual face and beard applied %d"%i)
		var changed: int=0
		for offset in shape:
			if offset.length_squared()>0.00000001:
				changed+=1
		check(changed>100,"Actual facial geometry differs %d"%i)
		remote.set_npc_snapshot(packet,str(resident.name),"NPC",true)
		remote._process(1.0/60.0)
		var actual: Array=remote.actor.anatomical_model.last_growth
		check(actual.size()==6,"Real model received growth")
		if actual.size()==6:
			for k in range(6):
				check(is_equal_approx(float(actual[k]),float(resident.growth[k])),"Replicated body morph %d/%d"%[i,k])
		check(remote.actor.anatomical_model.loaded,"Real anatomical mesh loaded")
		await process_frame
	check(aliases.size()==30,"Thirty unique nicknames")
	check(faces.size()==30 and face_shapes.size()==30 and beards.size()==10,"30 distinct morphs and 10 beard styles")
	remote.actor.anatomical_model.set_npc_face(-1)
	check(remote.actor.anatomical_model.face_offsets.is_empty() and int(remote.actor.anatomical_model.material_slots[0].get_shader_parameter("beard_style"))==0,"Human face is unchanged")
	check(physiques.size()==30 and bios.size()==30 and plans.size()==30 and names.size()==30,"All 30 residents have distinct bodies, stories, programs and names")
	check(Train.mass(crowd.profiles[9])>Train.mass(crowd.profiles[17])+20.0,"Experienced coach differs visibly from newcomer")
	# Goal advancement uses actual records, not biography claims.
	var achiever: Dictionary=crowd.profiles[0].duplicate(true)
	var goal: Array=Social.goal(achiever)
	achiever.records["0:0:0"]=float(goal[2])
	check(Social.goal(achiever)==Origins.goals(achiever)[1],"Real record advances personal goal")
	crowd.become_authority([])
	for i in range(30):
		check(crowd.profiles[i].growth==initial_profiles[i].growth and crowd.profiles[i].name==initial_profiles[i].name,"New world origins are deterministic")
	var original: Array=Train.create_roster()
	original[0].strength[0]=123.0
	original[0].growth[0]=0.97
	original[0].records={"0:0:0":7.0}
	original[0].sets=11
	original[0].mastery[0]=87.0
	original[0].relations={"solo":{"trust":13.0}}
	var old_name: String=original[0].name
	crowd.become_authority(original)
	check(crowd.profiles.size()==30 and crowd.profiles[0].strength[0]==123.0,"Legacy profile migration")
	check(crowd.profiles[0].name==old_name and crowd.profiles[0].growth[0]==0.97 and crowd.profiles[0].records==original[0].records and crowd.profiles[0].sets==11 and crowd.profiles[0].mastery[0]==87.0 and crowd.profiles[0].relations.solo.trust==13.0,"Migration preserves prior progress and memory")
	var saved: Array=JSON.parse_string(JSON.stringify(crowd.profiles))
	var checkpoint: Array=JSON.parse_string(JSON.stringify(crowd.checkpoint_data()))
	var next := Crowd.new()
	next.become_authority(saved,checkpoint)
	check(next.agents.size()==30,"Handoff keeps roster")
	for i in range(30):
		check(int(next.profiles[i].origin_slot)==i and Origins.biography(next.profiles[i])==Origins.biography(crowd.profiles[i]),"Handoff keeps identity")
		check(Origins.display_name(next.profiles[i])==Origins.display_name(crowd.profiles[i]),"Handoff keeps nickname")
		check(next.agents[i].pos.is_equal_approx(crowd.agents[i].pos),"Handoff keeps position")
		for j in range(6):
			check(is_equal_approx(float(next.profiles[i].growth[j]),float(crowd.profiles[i].growth[j])),"Handoff keeps muscle growth")
	next.free()
	crowd.free()
	remote.queue_free()
	await process_frame
	print("NPC origins: ",physiques.size()," physiques, ",bios.size()," biographies, ",plans.size()," programs; failures=",failures)
	quit(0 if failures==0 else 1)
