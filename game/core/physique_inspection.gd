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
		g.inspect_target_profile=State.Composition.preview_profile(g.inspect_stage,g.inspect_start_profile.tone,g.height_cm)
		var distance:=0.0
		for old:float in g.inspect_start_growth: distance=maxf(distance,absf(State.Composition.preview_growth(g.inspect_stage)-old))
		# A large wrap (130 -> 50 kg) gets more time rather than skipping a
		# tenth of the entire weight range on a single geometry-rebuild tick.
		g.inspect_duration=lerpf(.60,1.10,smoothstep(.55,1.60,distance))
	if g.inspect_age>=g.inspect_duration and g.inspect_last_sample>=0: return
	g.inspect_age=minf(g.inspect_duration,g.inspect_age+maxf(dt,0.0))
	var progress:=clampf(g.inspect_age/g.inspect_duration,0.,1.)
	# Fat is a shader channel, so it can interpolate every frame without a
	# mesh rebuild. Bound only the expensive durable region/shape rebuilds.
	var dest:Dictionary=g.inspect_target_profile
	g.inspect_draw_profile.fat=lerpf(float(g.inspect_start_profile.fat),float(dest.fat),smoothstep(0.,1.,progress))
	var steps:=ceili(24.0*g.inspect_duration)
	var sample:=mini(steps,floori(progress*steps))
	if sample==g.inspect_last_sample: return
	g.inspect_last_sample=sample
	var t:=smoothstep(0.,1.,float(sample)/steps)
	var value:=State.Composition.preview_growth(g.inspect_stage)
	for i in 16:
		g.inspect_draw_profile.groups[i]=lerpf(float(g.inspect_start_profile.groups[i]),float(dest.groups[i]),t)
	for i in 6:
		g.inspect_draw_growth[i]=lerpf(float(g.inspect_start_growth[i]),value,t)
