extends RefCounted
## High-quality daylight transmitted through two real clear clerestories, local
## to the lifting hall. Reallocate broad fill; don't grade HUD, sky or streets.
static func attach(p)->void:
	for x in [-4.4,9.6]:
		var window:=Vector3(float(x),3.72,-19.77)
		var key:=SpotLight3D.new();key.name="DaylightThroughClerestory"
		key.position=window;key.basis=Basis.looking_at((Vector3(x-.70,.45,-12.1)-window).normalized(),Vector3.UP)
		key.light_color=Color("#e2ecf6");key.spot_range=11.2;key.spot_attenuation=1.14;key.spot_angle=49.;key.spot_angle_attenuation=1.3
		key.shadow_bias=.026;key.shadow_normal_bias=.32;key.visible=false
		p.add_child(key);p.clerestory_keys.append(key)
static func sync(p)->void:
	var night:=clampf(p.current_night,0.,1.);var fade:=smoothstep(.15,.80,night)
	var high:bool=p.current_quality>=2
	var transfer:float=(1.-fade) if high else 0.
	for bank in p.hall_daylight_lamps:
		bank.light_energy=lerpf(4.15,2.35,fade)-2.40*transfer
		bank.light_color=Color("#fff1e0").lerp(Color("#ffeaca"),fade)
	for i in p.clerestory_keys.size():
		var key:SpotLight3D=p.clerestory_keys[i]
		key.visible=high and transfer>.008
		key.shadow_enabled=key.visible and (i==0 or p.current_quality>=3)
		key.light_energy=transfer*(2.15 if p.current_weather==0 else .86)
