extends RefCounted
## Contest-only straight-arm plank; uses the existing floor push-up rig (top
## position). Neither holding Space nor an AI can rescue depleted core capacity.
const Rules = preload("res://competition/rules.gd")

static func form_step(form: float, dt: float, fatigue: float, strength: float, body: float) -> float:
	var support := strength * (1.0-clampf(fatigue,0.0,100.0)*0.007) / maxf(22.0,body*0.44)
	return clampf(form - dt * (0.001 + 0.20*maxf(0.0,1.0-support)),0.0,1.0)

static func player(g, dt: float, effort: bool) -> void:
	g.height=1.0
	var form := form_step(g.form, dt, g.fatigue[5], g.strength[5], g.body_mass())
	if not effort or form < 0.90 or g.hold_time >= Rules.LIMIT_SECONDS:
		g.hold_broken=true
		g.failed=true
		g.npc_crowd.submit_duel_player(g.exercise,g.mass,g.grip,0,g.best_hold)
		return
	g.form=form
	g.hold_time=minf(Rules.LIMIT_SECONDS,g.hold_time+dt)
	g.best_hold=g.hold_time
	g.consume(dt, Rules.PLANK_WEIGHTS, 0.72, false) # physical cost, no fake push-up records

static func resident(p: Dictionary, a: Dictionary, dt: float) -> String:
	a.height=1.0
	a.form=form_step(a.form,dt,p.fatigue[5],p.strength[5],preload("res://training_balance.gd").body_mass(p.growth))
	if a.form<0.90 or a.hold>=Rules.LIMIT_SECONDS: return "done"
	a.hold=minf(Rules.LIMIT_SECONDS,float(a.hold)+dt)
	p.training+=dt
	preload("res://npc_training.gd").consume(p,a,dt,0.72,false,Rules.PLANK_WEIGHTS)
	return "continue"
