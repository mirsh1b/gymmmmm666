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

static func stats(value:Variant,height:int,growth:Array,physique:Dictionary,pump:float=0.,conditioning:float=.5)->Dictionary:
	return Legacy.describe(height,growth,physique,pump,conditioning,frame_height(value,height))

static func project(value:Variant,height:int,growth:Array,physique:Dictionary)->Dictionary:
	var ref:=frame_height(value,height)
	var c:=Legacy.describe(height,growth,physique,0.,.5,ref)
	# Recompute the snapshot from the original authoritative state: never
	# trust an old/partially corrupt optional field for mass or earned tissue.
	return {"version":VERSION,"mode":MODE,"frame_cm":ref,"lean_kg":float(c.muscle_kg)+float(c.other_kg),"fat_kg":float(c.fat_kg),"frame_kg":float(c.other_kg),"paid_regions":paid_regions(value)}

static func credit_paid(value:Variant,height:int,growth:Array,physique:Dictionary,fresh_regions:Array)->Dictionary:
	var out:=project(value,height,growth,physique)
	if fresh_regions.size()!=8:return out
	for i in range(8):
		var x:Variant=fresh_regions[i]
		if (x is int or x is float) and is_finite(float(x)) and float(x)>0.0:
			out.paid_regions[i]=minf(1.e9,float(out.paid_regions[i])+float(x))
	return out
