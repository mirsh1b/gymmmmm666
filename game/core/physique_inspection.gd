extends RefCounted
const State = preload("res://core/session_state.gd")

# Only the privately inspected athlete changes. Limit shape reconstruction during
# an F2 transition; on completion reuse the same arrays instead of allocating per frame.
static func update_inspection(g: State, dt: float) -> void:
	if g.inspect_stage != g.preview_stage:
		var continuing := g.inspect_stage >= 0 and not g.inspect_draw_profile.is_empty()
		g.inspect_start_growth = (g.inspect_draw_growth if continuing else g.growth).duplicate()
		g.inspect_start_profile = (g.inspect_draw_profile if continuing else State.Physique.clean(g.physique,g.growth)).duplicate(true)
		g.inspect_draw_growth = g.inspect_start_growth.duplicate()
		g.inspect_draw_profile = g.inspect_start_profile.duplicate(true)
		g.inspect_stage = g.preview_stage
		g.inspect_age = 0.0
		g.inspect_last_sample = -1
	const DURATION := 0.6
	const STEPS := 12
	g.inspect_age = minf(DURATION, g.inspect_age + maxf(dt,0.0))
	var sample := mini(STEPS, floori(g.inspect_age/DURATION*STEPS))
	if sample == g.inspect_last_sample:
		return
	g.inspect_last_sample = sample
	var t := smoothstep(0.0,1.0,float(sample)/STEPS)
	var value := State.Composition.preview_growth(g.inspect_stage)
	var target_growth: Array = [value,value,value,value,value,value]
	var fat := float(State.Composition.PREVIEW_FAT[g.inspect_stage])
	var target := State.Physique.clean({"tone":g.inspect_start_profile.tone,"fat":fat},target_growth)
	# At the same total mass, extra fat displaces muscle. The authored regional
	# mesh coordinates stay within the existing sixteen-channel data contract.
	var lean_ratio := (100.0-fat)/(100.0-State.Composition.REFERENCE_FAT)
	for i in range(16):
		var amount := clampf(float(target.groups[i])*lean_ratio,0.0,State.Balance.MAX_GROWTH)
		g.inspect_draw_profile.groups[i] = lerpf(float(g.inspect_start_profile.groups[i]),amount,t)
	for i in range(6):
		g.inspect_draw_growth[i] = lerpf(float(g.inspect_start_growth[i]),value,t)
	g.inspect_draw_profile.fat = lerpf(float(g.inspect_start_profile.fat),fat,t)
