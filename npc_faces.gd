extends RefCounted
# Stable resident slot, no random calls or network schema change.
const BEARD_NAMES=["Гладко выбрит","Щетина","Короткая борода","Густая борода","Эспаньолка","Усы","Якорь","Борода по челюсти","Van Dyke","Длинная борода"]
const BEARDS=[0,1,2,0,4,3,1,2,5,9,1,2,4,6,0,7,5,0,1,8,7,3,2,0,9,6,1,5,8,4]
const SKINS=[Color(1.09,1.04,1.00),Color.WHITE,Color(0.91,0.84,0.76),Color(0.81,0.72,0.63),Color(0.96,0.88,0.82),Color(1.04,0.96,0.91)]
const HAIR=[Color("#342922"),Color("#5a4030"),Color("#241f1d"),Color("#806144"),Color("#635c53"),Color("#8b6750"),Color("#46352b")]
const IRIS=[Color("#77502d"),Color("#66817c"),Color("#596d88"),Color("#8b7044"),Color("#445846")]
static func identity(slot: int) -> Dictionary:
	if slot<0 or slot>=30:
		return {}
	return {"slot":slot,"beard":BEARDS[slot],"skin":SKINS[(slot*5+floori(float(slot)/6.0))%SKINS.size()],"hair":HAIR[(slot*3+floori(float(slot)/7.0))%HAIR.size()],"iris":IRIS[(slot*3+floori(float(slot)/5.0))%IRIS.size()],
		"jaw":float((slot*7+2)%11-5)/5.0,"nose":float((slot*5+1)%13-6)/6.0,"chin":float((slot*3+4)%9-4)/4.0,"cheek":float((slot*9+1)%13-6)/6.0,
		"nose_width":float((slot*4+3)%11-5)/5.0,"brow":0.76+float((slot*7+1)%9)*0.073,"brow_raise":float((slot*5)%7-3)*0.00055,"density":0.85+float(slot%4)*0.05}
static func bell(v: float,c: float,w: float) -> float:
	var d: float=(v-c)/w
	return exp(-d*d)
static func deform(p: Vector3,f: Dictionary) -> Vector3:
	if f.is_empty() or p.y<1.535 or p.y>1.705:
		return Vector3.ZERO
	var x:=absf(p.x)
	var front:=1.0-smoothstep(-0.095,-0.030,p.z)
	var face:=smoothstep(1.535,1.565,p.y)*(1.0-smoothstep(1.670,1.705,p.y))
	var jaw:=bell(p.y,1.580,0.030)*front
	var cheek:=bell(p.y,1.638,0.019)*bell(x,0.052,0.028)*front
	var nose:=bell(p.y,1.646,0.023)*bell(x,0.0,0.019)*(1.0-smoothstep(-0.139,-0.112,p.z))
	var chin:=bell(p.y,1.568,0.023)*bell(x,0.0,0.043)*front
	var delta:=Vector3(p.x*(float(f.jaw)*0.20*jaw+float(f.cheek)*0.14*cheek+float(f.nose_width)*0.18*nose),-float(f.chin)*0.008*chin,-float(f.nose)*0.011*nose-float(f.chin)*0.004*chin)
	var style:=int(f.beard)
	if style in [2,3,4,6,7,8,9]:
		var central:=bell(x,0.0,0.037)
		var lower:=bell(p.y,1.567,0.022)*front
		var amount:=0.003 if style==2 or style==7 else (0.014 if style==9 else 0.006)
		var shape:=central if style in [4,6,8] else 0.55+0.45*central
		delta+=Vector3(signf(p.x)*amount*0.35*lower*shape,-amount*0.85*lower*shape,-amount*lower*shape)
	return delta*face
