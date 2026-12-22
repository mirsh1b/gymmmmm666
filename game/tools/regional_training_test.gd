extends SceneTree
# Standard fresh/legacy appearance, player/NPC payout, locality, bounds and wire parity.
const P=preload("res://anatomical_physique.gd")
const B=preload("res://training_balance.gd")
const Game=preload("res://game.gd")
const NPC=preload("res://npc_training.gd")
var checks:=0
var failures:=0
func check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		push_error(label)
func _initialize() -> void: call_deferred("_run")
func _run() -> void:
	var zero:=P.zero6()
	check(P.REGION_NAMES==["Грудь","Спина","Плечи","Пресс","Бицепс","Трицепс","Предплечья","Ноги"],"Eight named regions; no mirrored limb stats")
	var flat: Array=[]
	for slots: Array in P.REGION_CHANNELS: flat.append_array(slots)
	flat.sort()
	check(flat==range(16),"Each render channel belongs to exactly one real region")
	check(P.REGION_LOADS.size()>=B.EXERCISE_COUNT,"Every available exercise has an anatomical training map")
	var raw:=[]
	for i in range(16): raw.append(0.06+0.07*i)
	var p:=P.clean({"tone":3,"fat":15.0,"groups":raw},zero)
	var packet:=P.packet(p,zero,0.0)
	check(packet.size()==25 and P.unpack(packet,zero)==p,"Legacy asymmetries and fixed packet survive without spending an exercise")
	var g:=Game.new()
	g.physique=P.clean({},zero)
	for ex in range(P.REGION_LOADS.size()):
		for grip in (range(3) if ex==0 else [0]):
			var loads:=P.region_loads(ex,grip)
			check(loads.size()==8 and loads.max()>=0.60 and loads.min()>=0.0,"%s/%s has a main and support list"%[ex,grip])
			var before:=P.region_values(p)
			var dose:=[2.5,2.0,1.8,1.4,1.0,2.2]
			var amounts:=P.region_doses(dose,1.5,ex,grip)
			var copy:=p.duplicate(true)
			P.growth_step(copy,dose,ex,grip,false,-1,1.5)
			var after:=P.region_values(copy)
			for i in range(8):
				var expected:=B.muscle_gain(before[i],amounts[i])
				check(absf(after[i]-before[i]-expected)<0.000000001,"One credited region dose, including exact zero: %d/%d/%d"%[ex,grip,i])
				check((P.REGION_NAMES[i] in P.training_focus(ex,grip))==(float(loads[i])>0.0),"Journal reflects only actual region mapping")
			P.growth_step(copy,zero,ex,grip,false,-1,0.0)
			check(P.region_values(copy)==after,"Empty work pays nothing")
	# Saturated calves and asymmetric sleeves must not silently eat the paid average.
	var full:=P.clean({},zero)
	full.groups[5]=B.MAX_GROWTH;full.groups[6]=B.MAX_GROWTH-.00002
	var initial:=float(P.region_values(full)[7])
	var squat_dose:=P.region_doses([0,0,0,0,0,10.0],0.0,22)[7] as float
	P.growth_step(full,[0,0,0,0,0,10.0],22,0,false)
	check(absf(P.region_values(full)[7]-initial-B.muscle_gain(initial,squat_dose))<0.000000001 and full.groups.max()<=B.MAX_GROWTH,"One leg score remains exact with saturated regional detail slots")
	# Feed the same genuinely credited grip unit through both real payout entry points.
	var n: Dictionary=NPC.create_roster()[0];n.physique=P.clean({},zero)
	var a: Dictionary={"ex":9,"grip":0,"transition":false}
	NPC.reset_set(a);a.earned_grip=2.0
	g.exercise=9;g.reset_set();g.active=true;g.pending_grip=2.0;g.credit_work(3.2);g.finish_set()
	NPC.apply_earned(n,a)
	var pv:=P.region_values(g.physique);var nv:=P.region_values(n.physique)
	check(pv==nv and pv[6]>0.0 and pv.count(0.0)==7,"A clean grip-only hold grows forearms, not biceps; same payout for player and NPC")
	g.finish_set();check(P.region_values(g.physique)==pv,"Finishing the same set twice pays nothing")
	g.free()
	print("Regional training: %d checks, %d failures"%[checks,failures])
	quit(1 if failures else 0)
