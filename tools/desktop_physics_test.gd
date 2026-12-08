extends SceneTree
# Confirm equal simulated seconds across native control frequencies.
const Game=preload("res://game.gd")
const Fighter=preload("res://combat_fighter.gd")
const Athlete=preload("res://athlete.gd")
const Weather=preload("res://visual_weather.gd")
var failures:=0
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,msg: String) -> void:
	if not ok:
		failures+=1
		push_error(msg)
func sample(rate: int) -> Dictionary:
	var dt:=1.0/float(rate)
	var g:=Game.new()
	g.exercise=0
	g.reset_set()
	var f:=Fighter.new()
	f.configure({})
	f.begin(Fighter.QUICK)
	var count:=0
	var speed:=0.0
	var travel:=0.0
	for i in range(rate*2):
		g.consume(dt,g.weights(),0.55,true)
		if f.tick(dt)==Fighter.QUICK:
			count+=1
		speed=Athlete.locomotion_speed(speed,Athlete.WALK_SPEED,dt)
		travel+=speed*dt
	g.credit_work(3.2)
	var result: Dictionary={"fatigue":float(g.fatigue[0]),"work":float(g.earned_work[0]),"growth":float(g.earned_growth[0]),"travel":travel,"speed":speed,"hits":count,"stamina":f.stamina}
	g.free()
	return result
func _run() -> void:
	var w:=Weather.new()
	w.set_graphics_option("physics",0)
	check(Engine.physics_ticks_per_second==60,"Standard control tick")
	var standard:=sample(60)
	w.set_graphics_option("physics",1)
	check(Engine.physics_ticks_per_second==120 and Engine.max_physics_steps_per_frame==16,"Native 120 Hz actual engine setting")
	var high:=sample(120)
	for key in ["fatigue","work","growth"]:
		check(absf(float(standard[key])-float(high[key]))<0.0001,"No additional training from higher tick: "+key)
	check(absf(float(standard.travel)-float(high.travel))<0.08 and absf(float(standard.speed)-float(high.speed))<0.04,"Locomotion agrees across tick rates")
	check(standard.hits==1 and high.hits==1,"Exactly one punch contact cue at each tick rate")
	check(absf(float(standard.stamina)-float(high.stamina))<0.5,"Recovery time independent of rate")
	w.set_graphics_option("physics",0)
	w.free()
	print("Desktop physics 60/120 Hz: ",standard," / ",high," failures=",failures)
	quit(0 if failures==0 else 1)
