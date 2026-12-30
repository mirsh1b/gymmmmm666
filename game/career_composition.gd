extends RefCounted
## Versioned compatibility projection, not an independent mass simulation.
## The stable growth/fat equations remain authoritative. The recorded frame
## reference is fixed at creation/migration so a paid height change cannot
## subtract measured muscle from an otherwise unchanged athlete.
const Legacy=preload("res://body_composition.gd")
const Genetics=preload("res://genetics.gd")
const VERSION=1
const MODE="legacy_projection"

static func recognized(value:Variant)->bool:
	return value is Dictionary and value.get("version")==VERSION and value.get("mode")==MODE

static func frame_height(value:Variant,height:int)->int:
	if recognized(value):
		var reference:Variant=value.get("frame_cm")
		if Genetics.valid(reference) and int(reference)<=height:return int(reference)
	return height

static func paid_regions(value:Variant)->Array:
	var out:Array=[0.,0.,0.,0.,0.,0.,0.,0.]
	if not recognized(value):return out
	var raw:Variant=value.get("paid_regions",[])
	if not raw is Array or raw.size()!=8:return out
	for i in range(8):
		var x:Variant=raw[i]
		if (x is int or x is float) and is_finite(float(x)):out[i]=clampf(float(x),0.,1.e9)
	return out

# Optional backwards-compatible anchor uses the already authoritative lean/fat
# pair at the first nutrition payout. Derive frame from that historical pair;
# never accept a stored frame number or let fat itself manufacture muscle.
static func nutrition_anchor(value:Variant)->Dictionary:
	if not recognized(value) or not Genetics.valid(value.get("frame_cm")):return {}
	var a:Variant=value.get("nutrition_frame",{})
	if not a is Dictionary:return {}
	var l:Variant=a.get("lean");var f:Variant=a.get("fat")
	if not (l is int or l is float) or not (f is int or f is float):return {}
	if not is_finite(float(l)) or not is_finite(float(f)):return {}
	var total:=float(l)+float(f)
	if total<50.-1.e-6 or total>130.+1.e-6 or float(f)/maxf(total,1.)<.09-1.e-7 or float(f)/maxf(total,1.)>.28+1.e-7:return {}
	return {"lean":float(l),"fat":float(f)}

static func anchor_nutrition(value:Variant,height:int,growth:Array,physique:Dictionary)->Dictionary:
	var out:=project(value,height,growth,physique)
	if not nutrition_anchor(out).is_empty():return out
	out.nutrition_frame={"lean":out.lean_kg,"fat":out.fat_kg}
	return out

static func stats(value:Variant,height:int,growth:Array,physique:Dictionary,pump:float=0.,conditioning:float=.5)->Dictionary:
	var reference:=frame_height(value,height)
	var c:=Legacy.describe(height,growth,physique,pump,conditioning,reference)
	var a:=nutrition_anchor(value)
	var lean:=float(c.muscle_kg)+float(c.other_kg)
	if not a.is_empty() and float(a.lean)<=lean+1.e-6 and int(value.frame_cm)<=height:
		var anchor_lean:=float(a.lean)
		# Fixed historical frame at unchanged lean; only earned lean contributes
		# incremental frame thereafter. Legacy untrained saves remain identical.
		var frame:=clampf(Legacy.frame_mass(anchor_lean+float(a.fat),anchor_lean,reference)+.20/.86*(lean-anchor_lean),0.,lean*.80)
		c.other_kg=frame;c.muscle_kg=lean-frame
	return c

static func project(value:Variant,height:int,growth:Array,physique:Dictionary)->Dictionary:
	var ref:=frame_height(value,height)
	var c:=stats(value,height,growth,physique,0.,.5)
	# Recompute the snapshot from the original authoritative state: never
	# trust an old/partially corrupt optional field for mass or earned tissue.
	var out:={"version":VERSION,"mode":MODE,"frame_cm":ref,"lean_kg":float(c.muscle_kg)+float(c.other_kg),"fat_kg":float(c.fat_kg),"frame_kg":float(c.other_kg),"paid_regions":paid_regions(value)}
	var a:=nutrition_anchor(value)
	if not a.is_empty() and float(a.lean)<=float(out.lean_kg)+1.e-6 and int(value.frame_cm)<=height:out.nutrition_frame=a
	return out

static func credit_paid(value:Variant,height:int,growth:Array,physique:Dictionary,fresh_regions:Array)->Dictionary:
	var out:=project(value,height,growth,physique)
	if fresh_regions.size()!=8:return out
	for i in range(8):
		var x:Variant=fresh_regions[i]
		if (x is int or x is float) and is_finite(float(x)) and float(x)>0.0:
			out.paid_regions[i]=minf(1.e9,float(out.paid_regions[i])+float(x))
	return out
