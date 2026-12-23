extends SceneTree
# Checks scoped weather parameters, not subjective image acceptance.
const Yard=preload("res://yard.gd")
func _initialize()->void:call_deferred("run")
func run()->void:
	var y:=Yard.new();root.add_child(y);y.set_process(false)
	var w=y.weather;var env:Environment=w.environment
	var checks:=0;var failures:=0;var preset_fails:=0;var max_step:=0.
	for mode in 7:
		w.set_weather(mode)
		for preset in [0,1,2,3]:
			w.set_quality(preset)
			for time in [1,2,3,4]:
				w.set_time_mode(time)
				var density:=float(w.Climate.SKY[mode][8])
				if mode==0:density+=.0018*float(w.LightingCycle.sample(w.hour).mist)
				var clear_noon:bool=mode==0 and time==2
				var expected_sky:=.14 if clear_noon else 1.
				var expected_density:float=density*(.42 if clear_noon else 1.)
				checks+=2
				if absf(env.fog_sky_affect-expected_sky)>.0001 or absf(env.fog_density-expected_density)>.0001:preset_fails+=1
	w.set_weather(0);w.set_quality(2)
	var previous:=1.
	for minute in range(24*60):
		w.hour=minute/60.;w.apply_lighting()
		max_step=maxf(max_step,absf(previous-env.fog_sky_affect))
		# A full in-game minute should change the coverage by less than 1.3%.
		if absf(previous-env.fog_sky_affect)>.013:failures+=1
		previous=env.fog_sky_affect;checks+=1
	failures+=preset_fails
	print("CLEAR_DAY_ATMOSPHERE checks=",checks," preset_failures=",preset_fails," max_change_per_minute=",max_step," failures=",failures)
	y.free();quit(1 if failures>0 else 0)
