extends RefCounted
## Record authoritative inputs/rep dynamics without creating a career, starting NPCs or saving.
const Game=preload("res://game.gd")
const DT=1./60.
static func record(ex:int,variant:int,grip:int,kg:float,phys:Array,tired:float)->Dictionary:
	var g:=Game.new()
	g.exercise=ex;g.selected_technique_for=ex;g.selected_technique=variant;g.grip=grip;g.growth=phys.duplicate();g.mass=kg
	g.strength.fill(210. if tired<65. else (95. if tired<95. else 52.))
	g.endurance.fill(110.);g.explosive_power=85.;g.fatigue.fill(tired);g.power_fatigue=tired;g.reset_set();g.mounted=true;g.active=true
	# Equal relative load, not equal absolute strength. The smaller athlete
	# otherwise performs an easy rep even at 88% fatigue. Set actual stats
	# once and let the production gameplay/visual ratio evolve by itself.
	if ex==1 and tired>=85.:
		var starting_strength:float=float(g.strength[0])*1.22/maxf(.05,g.visual_strength_ratio())
		g.strength.fill(starting_strength)
	var frames:Array=[];var release:=false;var stayed:=0
	var top:=-1;var first_clap:=-1
	for tick in range(330):
		var effort:=true;var tap:=false
		if g.failed:
			g.height=move_toward(g.height,0.0,DT*(3.4 if ex==6 else 1.4)) # Same controlled release as Game._physics_process.
		elif ex==9:
			g.hang_step(DT,true)
		elif g.timed_technique():
			effort=tick<155
			g.static_step(DT,effort,tick==120)
		else:
			if ex==5 and not g.dip_lowered and g.reps==0:effort=false
			if g.reached_top:release=true
			if release:effort=false
			if ex==2 and not g.transitioned:
				var win:=g.muscle_up_window()
				tap=g.height>=win.x and g.height<=win.y and g.velocity>=g.muscle_up_min_speed()
			g.RepetitionStep.advance(g,g.rep_cycle,DT,effort,tap,false)
		if top<0 and g.height>.98 and (ex!=5 or g.dip_lowered or g.reps>0):top=tick
		if first_clap<0 and ex==1 and variant==3 and g.height>=.88:first_clap=tick
		frames.append([g.height,g.sway,g.form,g.visual_strength_ratio(),g.max_fatigue()*.01,g.failed,int(g.rep_cycle.phase) if g.rep_cycle.exercise_id==ex else -1,g.reps,g.hold_time])
		if g.failed or g.reps>0:stayed+=1
		if stayed>=16 or (ex==9 and tick>=98) or (g.timed_technique() and tick>=207):break
	var data:={"frames":frames,"rep":g.reps,"failed":g.failed,"best":g.best_hold,"top_tick":top,"clap_tick":first_clap}
	g.free();return data
