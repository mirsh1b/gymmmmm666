extends RefCounted
# Deterministic anatomy variation derived from an existing stable identity and
# immutable stature. Not a new progression stat or network/save schema.
# x: abdominal block spacing; y: biceps belly position; z: chest breadth;
# w: local fat distribution bias (waist vs thigh/chest).
static func for_identity(identity: int,stature: float) -> Vector4:
	var seed_value: int=roundi(stature*178.0)*97+(identity+1)*193
	var a:=float(posmod(seed_value*53+7,101))/100.0
	var b:=float(posmod(seed_value*71+31,103))/102.0
	var c:=float(posmod(seed_value*37+59,107))/106.0
	var d:=float(posmod(seed_value*29+23,109))/108.0
	return Vector4(lerpf(0.90,1.10,a),lerpf(0.35,0.51,b),lerpf(0.88,1.12,c),lerpf(0.78,1.22,d))
