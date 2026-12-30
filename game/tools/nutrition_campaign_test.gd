extends SceneTree
const G=preload("res://game.gd")
const Slots=preload("res://save_slots.gd")
const N=preload("res://sport_nutrition.gd")
const E=preload("res://economy.gd")
const DT=1./60.
var bad:=0
var checks:=0
var candidate:=OS.get_cmdline_user_args().has("--candidate")
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:bad+=1;printerr("FAIL ",msg)
func real_rep(g:G,goal:int)->int:
	for tick in range(3600):
		if g.failed:return -1
		if g.reps>=goal:return tick
		g.control_cooldown=maxf(0.,g.control_cooldown-DT);g.decay_training_dose(DT)
		var effort:=g.dip_lowered if g.exercise==22 else not g.reached_top
		if g.uses_grip() and not g.grip_step(DT,effort or (g.height>0. and not g.reached_top)):return -1
		if g.exercise==22:g.squat_step(DT,effort,false)
		else:g.dynamic_step(DT,effort,g.sway>=.34 and g.control_cooldown<=0.)
	return -1
func body(g:G)->Dictionary:
	var c:=G.CareerComposition.stats(g.composition_v1,g.height_cm,g.growth,g.physique)
	return {"mass":c.total_kg,"fat_pct":c.fat_percent,"fat":c.fat_kg,"lean":float(c.muscle_kg)+float(c.other_kg),"muscle":c.muscle_kg,"kcal":g.nutrition.kcal,"strength":g.strength.duplicate(),"cash":g.economy.balance}
func buy(g:G,id:String)->bool:
	if not g.nutrition.can_use(id):return false
	if not g.economy.purchase_stock(id,id):return false
	return g.economy.consume_stock(id) and g.nutrition.consume(id)
func run(kg:float,fat:float,mode:String,wallet:int)->Dictionary:
	var g:=G.new();var d:="user://nutrition-campaign-%d-%d-%s-%d-%d"%[Time.get_ticks_usec(),int(kg),mode,int(fat),wallet]
	g.save_store=Slots.new(d,d+"/legacy.json");g.slot_index=0;g.nickname="Nutrition QA";g.height_cm=167
	g.growth.fill((kg-50.)/50.);g.physique=G.Physique.clean({"fat":fat},g.growth)
	g.strength.fill(25.+kg*.60);g.endurance.fill(100.+kg*.50);g.grip_strength=210.;g.grip_endurance=170.
	g.nutrition.restore({"kcal":0.});g.economy.balance=wallet
	var target:float={"cut":1000.,"maintain":2800.,"bulk":5200.}[mode]
	var buy_id:="meal" if wallet>=200 else "snack"
	while g.nutrition.kcal<target:
		if not buy(g,buy_id):break
	var start:=body(g);var seconds:=0.;var units:=0;var cost_before:=g.economy.balance;var initial_cost:=wallet-cost_before
	var previous:=start.duplicate(true);var paid:=0
	var last_groups:Array=g.physique.groups.duplicate()
	for s in range(60):
		if g.nutrition.kcal<target-200.:
			if wallet>=900 and g.nutrition.remaining==0:buy(g,"protein")
			buy(g,buy_id)
		g.exercise=1 if s%2==0 else 22;g.mass=20. if g.exercise==22 else 0.
		g.reset_set();g.active=true
		var ticks:=real_rep(g,5)
		ck(ticks>=0,"real clean route %s %d %d %d"%[mode,kg,fat,s]);if ticks<0:break
		seconds+=ticks*DT;g.total_training+=ticks*DT;units+=g.reps
		g.finish_set();var next:=body(g)
		if candidate:
			ck(float(next.lean)>=float(previous.lean)-1.e-7 and float(next.muscle)>=float(previous.muscle)-1.e-7,"no paid existing lean/muscle loss")
			ck(absf(float(next.mass)-g.body_mass())<1.e-7 and absf(float(next.fat)+float(next.lean)-float(next.mass))<1.e-7 and float(next.mass)>=50.-1.e-7 and float(next.mass)<=130.+1.e-7,"actual mass coherent and bounded")
			for k in range(16):ck(float(g.physique.groups[k])>=float(last_groups[k])-1.e-8,"no regional loss")
			last_groups=g.physique.groups.duplicate()
		if previous.kcal>=3.:paid+=1
		# True recover path with measured duration, no resetting physical stats.
		g.resting=true
		for i in range(60):
			if g.max_fatigue()<=.001:break
			g.recover_step(.5);g.decay_training_dose(.5);seconds+=.5
		previous=next
	var result:=body(g);var before_idle:=result.duplicate(true)
	g.resting=true;g.recover_step(1440.);g.decay_training_dose(1440.)
	ck(body(g)==before_idle,"idle composition/energy/cash invariant")
	var reader:=G.new();reader.save_store=g.save_store;reader.slot_index=0;reader.load_game();var back:=body(reader)
	ck(absf(float(result.lean)-float(back.lean))<.00001 and absf(float(result.muscle)-float(back.muscle))<.00001 and absf(float(result.mass)-float(back.mass))<.00001 and absf(float(result.fat)-float(back.fat))<.00001 and absf(float(result.kcal)-float(back.kcal))<.00001,"durable mass/fat/reserve")
	var row={"kg":kg,"initial_fat_pct":fat,"mode":mode,"wallet":wallet,"start":start,"end":result,"units":units,"paid_sets":paid,"seconds":seconds,"game_days":seconds/1440.,"spent":wallet-g.economy.balance,"initial_cost":initial_cost}
	print("CAMPAIGN ",JSON.stringify(row));reader.free();g.free()
	return row
func budget_plan(wallet:int)->Dictionary:
	var g:=G.new();var d:="user://nutrition-budget-%d-%d"%[Time.get_ticks_usec(),wallet]
	g.save_store=Slots.new(d,d+"/legacy.json");g.slot_index=0;g.nickname="Бюджет QA";g.height_cm=167
	g.growth.fill(.6);g.physique=G.Physique.clean({"fat":18.},g.growth);g.strength.fill(73.);g.endurance.fill(140.);g.grip_strength=210.;g.grip_endurance=170.
	g.nutrition.restore({"kcal":0.});g.economy.balance=wallet
	var food:="snack" if wallet==25 else "meal";var portions:=0;var boosts:=0;var boost_units:=0;var seconds:=0.;var units:=0
	while g.nutrition.kcal<1000.:
		ck(buy(g,food),"actual budget food purchase");portions+=1
	var start:=body(g)
	for s in 60:
		if wallet>=900 and g.nutrition.remaining==0:
			var chosen:="spark" if g.economy.balance>=160 else "protein"
			if buy(g,chosen):boosts+=1
		g.exercise=1 if s%2==0 else 22;g.mass=20. if g.exercise==22 else 0.;g.reset_set();g.active=true
		var old_boost:=g.nutrition.remaining;var ticks:=real_rep(g,5);ck(ticks>=0,"budget same clean work");if ticks<0:break
		boost_units+=old_boost-g.nutrition.remaining;units+=g.reps;seconds+=ticks*DT;g.total_training+=ticks*DT;g.finish_set()
		g.resting=true
		for i in 60:
			if g.max_fatigue()<=.001:break
			g.recover_step(.5);g.decay_training_dose(.5);seconds+=.5
	var end:=body(g);ck(units==300 and g.nutrition.kcal>3. and end.lean>=start.lean-1.e-7,"same fully funded 300 units, no lean loss")
	var row={"wallet":wallet,"food":food,"portions":portions,"boosts":boosts,"boosted_units":boost_units,"seconds":seconds,"spent":wallet-g.economy.balance,"start":start,"end":end,"units":units}
	print("BUDGET ",JSON.stringify(row));g.free();return row
func _initialize()->void:
	if OS.get_cmdline_user_args().has("--budget"):
		var a:=budget_plan(25);var b:=budget_plan(100);var c:=budget_plan(1000)
		ck(int(a.portions)==2 and int(b.portions)==1 and int(c.portions)==1,"same kcal, half as many food portions with quality meal")
		ck(float(b.end.lean)>float(a.end.lean) and float(c.end.lean)>float(b.end.lean) and int(c.boosted_units)>0,"modest food quality and actual paid fictional boost earn more lean")
		print("BUDGET RESULT ",checks," checks ",bad," failures");quit(1 if bad else 0);return
	for kg in [50.,80.,100.,130.]:
		for fat in [10.,18.,26.]:
			for mode in ["cut","maintain","bulk"]:run(kg,fat,mode,200)
	for wallet in [25,100,900]:
		for mode in ["cut","bulk"]:run(80.,18.,mode,wallet)
	print("CAMPAIGN RESULT ",checks," checks ",bad," failures");quit(1 if bad else 0)
