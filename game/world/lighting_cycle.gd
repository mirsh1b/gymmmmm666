extends RefCounted
## Analytic day and night keys. All curves are periodic; no weather or clocks are owned here.
## The existing authoritative time drives every material, street fixture and reflection.
static func sample(hour:float)->Dictionary:
	var h:=fposmod(hour,24.0)
	var angle:float=(h-6.0)*TAU/24.0
	var elevation:=sin(angle)
	var daylight:=smoothstep(-0.15,0.32,elevation)
	var low_sun:float=(1.0-smoothstep(0.10,0.43,absf(elevation)))*smoothstep(-0.25,-0.02,elevation)
	var morning:float=smoothstep(-0.40,0.40,cos(angle))
	var daylight_altitude:=lerpf(2.5,58.0,smoothstep(0.,1.,maxf(elevation,0.)))
	var night_altitude:=lerpf(2.5,38.0,smoothstep(0.,1.,maxf(-elevation,0.)))
	return {"elevation":elevation,"daylight":daylight,"low_sun":low_sun,"morning":morning,
		"morning_warmth":morning*smoothstep(.04,.40,elevation)*(1.-smoothstep(.38,.83,elevation)),
		"altitude":lerpf(night_altitude,daylight_altitude,smoothstep(-.08,.08,elevation)),
		"heading":wrapf((h-12.)*15.-38.,-180.,180.),
		"edge_light":Color("#ffb17a").lerp(Color("#ffd0a4"),morning),
		"horizon_edge":Color("#dfa080").lerp(Color("#eac2ad"),morning),
		"mist":(1.-smoothstep(.04,.40,absf(elevation)))*(.35+.65*morning)}
