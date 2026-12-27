extends RefCounted
## Purely local rendering history. The scorer legitimately resets phase on E.
const Timing=preload("res://athlete_modules/static_release_timing.gd")
const Balance=preload("res://training_balance.gd")
var shown:=0.
var previous_contact:=0.
var origin:=-1.
var start_contact:=1.

static func unease(v:float)->float:
	return .5-sin(asin(clampf(1.-2.*v,-1.,1.))/3.)

static func curve(samples:Array,t:float)->float:
	var f:=clampf(t,0.,1.)*float(samples.size()-1)
	var i:=mini(floori(f),samples.size()-2)
	return lerpf(samples[i],samples[i+1],f-i)/65535.0
func hinted(target:Dictionary)->Dictionary:
	if origin<0.:return target
	var out:=target.duplicate()
	var gait:Dictionary=target.get("gait",{}).duplicate()
	gait.static_return=true
	out.gait=gait
	return out

func sample(ex:int,raw:float,contact:float,dt:float,same_motion:bool)->Vector2:
	var previous:=previous_contact
	previous_contact=contact
	if ex not in Balance.STATICS:
		origin=-1.;shown=0.
		return Vector2(raw,contact)
	var visible:=contact
	if dt>0. and same_motion and contact<previous and previous>0.:
		if origin<0.:
			origin=shown;start_contact=previous
		if ex!=33 and origin>.02:
			# Feet land before the hands leave the ground. Blending a fully
			# inverted body straight into upright collapses the torso and can
			# flip a knee even with smoothly moving controller targets.
			var t:=clampf(1.-unease(contact)/maxf(unease(start_contact),.001),0.,1.)
			if Timing.BY_EX.has(ex):
				# A held handstand needs a gentler first downward frame than its
				# final settling step. Keep peak cruising speed unchanged.
				var ease_in:=.19 if ex==16 else (.14 if ex==12 else .18)
				var ease_out:=.04 if ex==16 else (.085 if ex==12 else .025)
				var cruise:=1.-.5*(ease_in+ease_out)
				var u:=t
				if t<ease_in:u=t*t/(2.*ease_in*cruise)
				elif t>1.-ease_out:u=1.-pow(1.-t,2)/(2.*ease_out*cruise)
				else:u=(t-ease_in*.5)/cruise
				var clip:Array=Timing.BY_EX[ex]
				t=lerpf(curve(clip[0],u),curve(clip[1],u),smoothstep(.39,1.,origin))
			var lower_finish:=.66 if ex in Balance.FLOOR_STATICS else .61
			var release_at:=.52 if ex in Balance.FLOOR_STATICS else .49
			shown=maxf(raw,origin*(1.-smoothstep(0.,lower_finish,t)))
			visible=start_contact*(1.-smoothstep(release_at,1.,t))
		else:
			shown=maxf(raw,origin*clampf(contact/start_contact,0.,1.))
	else:
		origin=-1.;shown=raw
	return Vector2(shown,visible)
