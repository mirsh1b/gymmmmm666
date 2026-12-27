extends SceneTree
## Fixed-state direct motion A/B: no override of power, body mass, or controller functions.
const Game=preload("res://game.gd")
const DT=1./60.
var checks:=0
var failures:=0
func check(ok:bool,detail:String)->void:
	checks+=1
	if not ok:
		failures+=1
		push_error(detail)

func setup(ex:int,kg:float,ratio:float)->Game:
	var g:=Game.new()
	g.height_cm=167
	g.growth.fill(.25)
	g.physique=Game.Physique.clean({},g.growth)
	g.endurance.fill(110.0)
	g.grip_strength=250.0;g.grip_endurance=130.0
	g.explosive_power=65.0
	g.exercise=ex;g.mass=kg
	var required:=g.demand()
	if ex==22:
		# Squat capacity also depends on the real leg-development budget.
		g.strength.fill(100.0)
		g.strength[5]=30.0+maxf(0.0,required*ratio-52.0)/2.5
	else:
		var w:=g.weights()
		for i in range(6):g.strength[i]=maxf(10.0,required*ratio*float(w[i]))
	g.reset_set()
	g.active=true
	return g

func drive(g:Game,limit_ticks:int)->int:
	for tick in range(limit_ticks):
		if g.failed or g.reps>0:return tick
		g.control_cooldown=maxf(0.0,g.control_cooldown-DT)
		g.decay_training_dose(DT)
		var effort:=g.dip_lowered if g.exercise==22 else not g.reached_top
		if g.uses_grip() and not g.grip_step(DT,effort or (g.height>0.0 and not g.reached_top)):return tick
		if g.exercise==22:g.squat_step(DT,effort,false)
		else:g.dynamic_step(DT,effort,g.sway>=.34 and g.control_cooldown<=0.0)
	return limit_ticks

func _initialize()->void:
	# Real supported weights: 0 lever; 40 squat; 28 Scott (10+10+bar); 4/20 dumbbells.
	var exercise_weights:=[[21,0.0],[22,40.0],[23,28.0],[26,4.0],[27,20.0],[0,0.0],[24,8.0]]
	for row in exercise_weights:
		var ex:int=row[0]
		var kg:float=row[1]
		var g:=setup(ex,kg,1.48)
		var ticks:=drive(g,3600)
		check(g.reps==1 and not g.failed,"completed real range ex=%d"%ex)
		check(g.earned_power>0.0,"eligible clean unit earns power ex=%d"%ex)
		var gain_dose:=g.earned_power
		var before:=g.explosive_power
		var ascent:=g.last_ascent_time
		g.finish_set()
		check(g.explosive_power>before,"earned dose increases durable power ex=%d"%ex)
		var after:=g.explosive_power
		g.finish_set()
		check(g.explosive_power==after,"repeated exit cannot earn power again ex=%d"%ex)
		print("POWER_QA ex=%d kg=%.1f ticks=%d first_ascent=%.6f dose=%.10f power_delta=%.10f"%[ex,kg,ticks,ascent,gain_dose,after-before])
		g.free()
		var partial:=setup(ex,kg,1.48)
		drive(partial,12)
		check(partial.reps==0 and partial.earned_power==0.0,"partial motion earns no power ex=%d"%ex)
		var partial_before:=partial.explosive_power
		partial.finish_set()
		check(partial.explosive_power==partial_before,"closing partial motion still earns nothing ex=%d"%ex)
		partial.free()
	print("POWER_QA %d checks, %d failures"%[checks,failures])
	quit(0 if failures==0 else 1)
