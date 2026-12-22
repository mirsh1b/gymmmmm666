extends RefCounted
# Game-only motion units. A timed pull is optional; no selection or benefit
# for holding the top, failed catches, stat inspection or an incomplete rep.
const NETWORK_MAX_HEIGHT:=1.40
static func allowed(ex:int)->bool:return ex in [0,28,29]
static func readiness(power:float,tired:float)->float:
	# Smooth and still distinct at 60/100/140/200, without uncapped speed.
	var p:=maxf(0.0,power-20.0)
	return p/(p+120.0)*(1.0-0.007*clampf(tired,0.0,100.0))
static func can_launch(ex:int,h:float,up_speed:float,ratio:float,sway:float,technique:float)->bool:
	return allowed(ex) and h>=0.08 and h<=0.28 and up_speed>=0.28 and ratio>=0.97 and sway<=0.33 and technique>=0.80
static func peak_height(power:float,tired:float,ratio:float)->float:
	return 1.0+(0.025+0.375*readiness(power,tired))*lerpf(0.50,1.0,smoothstep(0.97,1.30,ratio))
static func drive(power:float,tired:float)->float:return 1.08+0.65*readiness(power,tired)
static func extra_dose(actual_peak_speed:float,actual_height:float,ratio:float)->float:
	# An actual short explosive arc; no reward per frame or keypress. Even
	# unweighted high-reach practice helps a veteran, less than a challenging load.
	return (0.32+0.78*smoothstep(1.0,2.4,actual_peak_speed))*smoothstep(0.98,1.12,actual_height)*lerpf(1.0,0.42,smoothstep(1.6,2.5,ratio))
# The universal lifting-speed cap is useful for regular sets, but previously
# made a power-100 and power-200 athlete swing up at the exact same speed.
# Keep the release/catch timing and raw strength/grip/power gates unchanged.
static func windup_multiplier(power:float,tired:float)->float:
	var p:=maxf(0.0,power-65.0)
	return 1.0+0.60*p/(p+120.0)*(1.0-0.007*clampf(tired,0.0,100.0))

static func transfer_cap(cap:float,power:float,tired:float,press:bool)->float:
	var p:=maxf(0.0,power-44.0)
	var quality:=p/(p+110.0)*(1.0-0.0065*clampf(tired,0.0,100.0))
	return cap*(1.0+quality*(0.22 if press else 0.72))
