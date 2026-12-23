extends SceneTree
# Controlled fixtures isolate one variable; these are not fresh-career timelines.
const D=preload("res://tools/career_field_driver.gd")
const C=preload("res://body_composition.gd")
const P=preload("res://anatomical_physique.gd")
var checks:=0
var bad:=0
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:bad+=1;push_error(msg)
func _initialize()->void:
	call_deferred("run")
func run()->void:
	var g:=D.new_player()
	ck(g.explosive_effort==50.,"fresh default")
	g.set_explosive_effort(999.);ck(g.explosive_effort==100.,"upper clamp")
	g.set_explosive_effort(-999.);ck(g.explosive_effort==0.,"lower clamp")
	g.strength.fill(105.);g.endurance.fill(110.);g.explosive_power=90.;g.grip_strength=170.;g.grip_endurance=115.
	g.growth.fill(.50);g.physique=P.clean({"fat":9.},g.growth)
	var lean_mass:=g.body_mass()
	var bench:=D.bench_single(g,60);var lean_pull:=D.probe(g,0,50.,60);var lean_ring:=D.probe(g,28,50.,60)
	g.physique.fat=28.
	var fat_mass:=g.body_mass()
	var soft_bench:=D.bench_single(g,60);var soft_pull:=D.probe(g,0,50.,60);var soft_ring:=D.probe(g,28,50.,60)
	var soft:=C.describe(178,g.growth,g.physique,0.,.5,true)
	ck(is_equal_approx(soft.total_kg,g.body_mass()),"the scale reads the mass lifted on bars")
	ck(is_equal_approx(soft.muscle_kg+soft.fat_kg+soft.other_kg,soft.total_kg),"all career mass is accounted for")
	ck(is_equal_approx(bench,soft_bench) and lean_mass<fat_mass,"fixed trained tissue: adipose mass adds weight not pressing force")
	ck(soft_pull.reps<lean_pull.reps and soft_ring.reps<lean_ring.reps,"more bodyweight reduces real successful pulls and ring pulls")
	print("FIXED MUSCLE lean/fat ",[lean_mass,fat_mass]," kg; actual bench ",[bench,soft_bench],", pulls ",[lean_pull.reps,soft_pull.reps],", rings ",[lean_ring.reps,soft_ring.reps])
	var rows:=[]
	g.physique.fat=14.
	for hz in [30,60,120]:
		var points:=[]
		for level in [0.,50.,100.]:
			var r:=D.probe(g,5,level,hz)
			points.append([r.reps,r.first_ascent])
		ck(points[2][1]<points[1][1] and points[1][1]<points[0][1],"higher effort moves a full rep measurably faster")
		ck(points[2][0]<points[1][0] and points[1][0]<points[0][0],"high effort costs repetitions instead of free speed")
		rows.append(points)
	print("FIXED ABILITY dip [reps, ascent s] at 0/50/100%, 30/60/120 Hz ",rows)
	for i in 3:
		ck(absi(rows[0][i][0]-rows[2][i][0])<=1 and absf(rows[0][i][1]-rows[2][i][1])<=.05,"timestep stability")
	g.exercise=6
	g.physique.groups.fill(0.)
	var naked:=g.bench_limit(true)
	for slot in P.REGION_CHANNELS[0]:g.physique.groups[slot]=1.
	ck(g.bench_limit(true)>naked,"actual tissue can improve bench even with exactly fixed neural strength")
	g.physique.groups.fill(0.)
	for slot in P.REGION_CHANNELS[7]:g.physique.groups[slot]=1.
	ck(g.bench_limit(true)==naked,"leg tissue doesn't magically improve flat bench")
	g.exercise=26;var db:=g.capacity(g.weights())
	for slot in P.REGION_CHANNELS[2]:g.physique.groups[slot]=1.
	ck(g.capacity(g.weights())>db,"lateral raise benefits from deltoid development")
	g.work_debt=73.;g.reset_set();ck(g.work_debt==73.,"closing a set cannot clear unpaid whole-body fatigue")
	var unchanged:=g.strength.duplicate();var old_power:=g.explosive_power;var slim:=g.physique.duplicate(true)
	D.rest(g,1000.)
	ck(g.work_debt==0. and g.strength==unchanged and g.explosive_power==old_power and g.physique==slim,"idle time recovers fatigue without creating any tissue or stats")
	g.free();print("EFFORT AND COMPOSITION ",checks," checks, ",bad," failures");quit(1 if bad else 0)
