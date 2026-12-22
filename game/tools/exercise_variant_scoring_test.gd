extends SceneTree
# Drive the game's actual set integrators, including failing, partial and eccentric attempts.
const Game=preload("res://game.gd")
const T=preload("res://exercise_variants.gd")
var failures:=0
var checks:=0
func check(ok:bool,why:String)->void:
	checks+=1
	if not ok:failures+=1;push_error(why)
func _initialize()->void: call_deferred("_run")
func fixture(ex:int,id:int,power:float,load_kg:float)->Game:
	var g:=Game.new()
	g.exercise=ex;g.selected_technique_for=ex;g.selected_technique=id;g.mass=load_kg
	g.strength.fill(power);g.reset_set()
	return g
func _run()->void:
	var dt:=1./60.
	for ex:int in [0,1,4,5]:
		for id in range(1,T.LABELS[ex].size()):
			var mass:=7.5 if ex in [0,5] else 0.
			var g:=fixture(ex,id,200.,mass)
			var key:=g.record_key()
			if g.timed_technique():
				for tick in range(160):g.static_step(dt,true,false)
				check(g.reps==0 and g.best_hold>1.0 and is_equal_approx(g.best_hold,g.records.get(key,-1.0)),"Complete loaded/weightless hold: "+key)
				var pb:=g.best_hold
				for tick in range(100):g.static_step(dt,false,false)
				check(g.height==0.0 and g.hold_time==0.0 and g.records.get(key,-1.0)==pb,"Releasing hold stops timing: "+key)
			else:
				if ex==5:
					for tick in range(100):g.dynamic_step(dt,false,false)
					check(g.dip_lowered and g.reps==0,"Lower onto the rails before pushing")
				for tick in range(400):
					g.dynamic_step(dt,true,false)
					if g.reached_top or g.reps>0 or g.failed:break
				if ex!=5:
					check(g.reps==0 and g.reached_top,"Concentric alone gives no credit: "+key)
					for tick in range(135):g.dynamic_step(dt,false,false)
				check(not g.failed and g.reps==1 and g.records.get(key,0.)==1.0,"One complete clean rep: "+key)
				var partial:=fixture(ex,id,200.,mass)
				for tick in range(6):partial.dynamic_step(dt,true,false)
				for tick in range(30):partial.dynamic_step(dt,false,false)
				check(partial.reps==0 and partial.records.is_empty(),"Half reps earn no records: "+key)
				partial.free()
			check(g.records.size()==1,"Variant does not touch classic PB: "+key)
			g.free()
			var weak:=fixture(ex,id,2.0,mass)
			if ex==5 and not weak.timed_technique():
				for tick in range(100):weak.dynamic_step(dt,false,false)
			for tick in range(400):
				if weak.timed_technique():weak.static_step(dt,true,false)
				else:weak.dynamic_step(dt,true,false)
				if weak.failed:break
			check(weak.failed and weak.reps==0 and weak.records.is_empty(),"Too little strength: no free rep/hold: "+key)
			weak.free()
	print("Exercise scoring: ",checks," checks, failures=",failures)
	quit(0 if failures==0 else 1)
