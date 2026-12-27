extends SceneTree
# Compare the actual unmodified NPC training engine, matched starting profiles
# and random seeds. Shared practice now selects normal intensity rather than a
# maximal attempt; the test does not write any records, score, or profile.
const Train=preload("res://npc_training.gd")
const DT:=1./60.
var checks:=0
var failures:=0
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL "+msg)
func _initialize()->void:call_deferred("run")
func attempt(original:Dictionary,ex:int,kg:float,intensity:int,random_seed:int,cap:float)->Dictionary:
	seed(random_seed)
	var p:=original.duplicate(true)
	var a:={"ex":ex,"kg":kg,"grip":0,"intensity":intensity,"height":0.,"reps":0,"hold":0.,"air":-1.,"target":cap,"challenge":true}
	Train.reset_set(a)
	a.bad_unit=randf()<Train.risk(p,a)
	var outcome:="continue"
	for frame in range(60*120):
		outcome=Train.tick(p,a,DT)
		if outcome!="continue":break
	return {"outcome":outcome,"reps":a.reps,"hold":a.hold,"fatigue":p.fatigue,"grip_fatigue":p.grip_fatigue,"training":p.training,"earned":a.earned_g,"starting_strength":original.strength,"strength":p.strength}
func run()->void:
	seed(92176)
	var roster:=Train.create_roster()
	roster.append_array(preload("res://district_population.gd").make_profiles())
	var old_hist:Array=[0,0,0,0,0,0];var new_hist:Array=[0,0,0,0,0,0];var one_seeds:Array=[]
	var p:Dictionary=roster[1]
	for n in range(256):
		var a:=attempt(p,0,0.,3,99100+n,5.)
		var b:=attempt(p,0,0.,1,99100+n,5.)
		old_hist[int(a.reps)]+=1;new_hist[int(b.reps)]+=1
		ck(int(a.reps) in range(6) and int(b.reps) in range(6),"both capped sets count only completed repetitions")
		ck(a.outcome!="continue" and b.outcome!="continue" and a.training>0. and b.training>0.,"actual controller work and end")
		ck(int(b.reps)>=int(a.reps),"same initial state and random rolls, lower decision-error risk")
		if int(a.reps)==1 and int(b.reps)>1:one_seeds.append(99100+n)
		if a.reps==b.reps:ck(a==b,"equal real outcomes retain exact fatigue, time and earned dose")
	ck(not one_seeds.is_empty(),"one-rep shared exits reproduced under max-effort risk")
	ck(int(new_hist[5])>int(old_hist[5]) and int(new_hist[1])<int(old_hist[1]),"normal practice improves observed early endings")
	# Existing genuine failure mechanics: beginner must not get free reps at
	# physically impossible bench load even with the safer practice policy.
	for idx in range(4):
		var too_heavy:=attempt(roster[idx],6,525.,1,911+idx,5.)
		ck(too_heavy.reps==0 and too_heavy.outcome in ["fall","failed"],"normal intensity cannot bypass insufficient strength")
	# Same hold and bench logic, same capped workload and nonzero actual work.
	for ex in [4,6]:
		var samples:=0
		for original in roster:
			var kg:=20. if ex==6 else 0.
			if not Train.can_train(original,ex,kg):continue
			for sample in range(4):
				var cap:=3. if ex==4 else 5.
				var r:=attempt(original,ex,kg,1,12200+sample,cap)
				ck(r.training>0. and r.outcome!="continue" and (r.hold<=cap*2.+.05 if ex==4 else r.reps<=int(cap)),"real capped hold/bench")
				samples+=1
		if samples==0:
			ck(ex==4,"only front lever can be unavailable to fresh roster")
			var strongest:Dictionary=roster[0]
			for original in roster:
				if Train.reserve(original,ex,0.)>Train.reserve(strongest,ex,0.):strongest=original
			var unavailable:=attempt(strongest,ex,0.,1,12889,3.)
			ck(unavailable.hold<6. and unavailable.outcome in ["fall","failed"],"real insufficient old front-lever threshold not bypassed")
			# Explicit PRIVATE previously trained profile fixture, only for
			# positive controller coverage. Not a new resident or shipped buff.
			var trained:=strongest.duplicate(true);trained.strength.fill(200.);trained.grip=260.;trained.endurance.fill(180.);trained.grip_endurance=130.;trained.power=110.
			ck(Train.can_train(trained,ex,0.),"known prior-trained hold fixture satisfies authentic threshold")
			var held:=attempt(trained,ex,0.,1,1234,3.)
			ck(held.hold>=6. and held.hold<=6.05 and held.outcome=="done" and held.training>6.,"trained fixture completes actual six-second capped hold")
		else:ck(samples>0,"eligible fresh roster actual hold or bench controls")
	print("SHARED_PRACTICE_MATCHED ",JSON.stringify({"old_intensity":3,"normal_intensity":1,"old_hist_0_to_5":old_hist,"new_hist_0_to_5":new_hist,"one_rep_recovered_seeds":one_seeds}))
	print("Shared practice actual training: %d checks, %d failures"%[checks,failures]);quit(1 if failures else 0)
