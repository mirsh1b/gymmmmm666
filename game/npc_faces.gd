extends RefCounted
# Stable NPC slot, independent of physique, name and RNG.
const BEARDS=["Гладко выбрит","Щетина","Усы","Эспаньолка","Короткая борода","Густая борода","Борода по челюсти","Усы и подбородок","Якорная борода","Удлинённая борода"]
const HAIR_COLORS=[Color("#211b18"),Color("#3a281f"),Color("#624532"),Color("#9a7951"),Color("#77716b")]
const IRIS_COLORS=[Color("#56331d"),Color("#647b65"),Color("#537f9a"),Color("#80754c")]
# jaw, chin, nose width, nose bridge, cheeks, brow, mouth, beard, hair, eyes
const FACES=[
	[-0.6,-0.4,-0.3,-0.4,-0.3,-0.2,0.1,0,2,2],
	[0.4,0.4,-0.4,0.4,-0.6,0.2,-0.2,1,1,1],
	[0.9,0.5,0.5,0.1,0.4,0.7,0.2,4,0,0],
	[0.1,-0.2,-0.5,-0.4,0.5,-0.4,0.4,0,3,2],
	[0.2,0.6,0.1,0.2,-0.2,0.3,0.1,3,2,1],
	[0.8,0.1,0.4,0.6,0.2,0.6,-0.1,5,0,0],
	[-0.2,0.2,-0.2,-0.5,0.4,-0.1,0.2,2,2,1],
	[1,0.8,0.6,0.2,0.3,0.8,0.3,4,1,0],
	[0.1,-0.4,0.3,-0.2,-0.4,0.2,0.5,1,0,3],
	[0.6,0.5,-0.1,0.5,0.4,0.8,-0.4,9,4,1],
	[0.3,0.8,-0.3,0.7,-0.5,0.5,-0.1,3,1,2],
	[0.7,0.1,0.8,-0.2,-0.4,0.6,0.4,1,0,0],
	[0.9,-0.3,0.2,0.4,0.6,0.7,-0.3,6,2,1],
	[0.4,0.7,0.5,0.7,-0.1,0.4,0.2,5,4,3],
	[-0.6,-0.5,0.1,-0.2,0.5,-0.3,0.3,0,3,2],
	[0.2,0.4,0.3,0.6,-0.4,0.5,-0.2,2,2,0],
	[-0.3,-0.1,0.6,-0.4,0.6,0.1,0.5,7,1,1],
	[-0.7,-0.3,-0.6,-0.4,-0.4,-0.5,-0.2,0,3,3],
	[0.1,0.6,-0.1,0.8,-0.6,0.2,0.1,4,4,2],
	[-0.4,-0.2,-0.2,0.1,0.4,-0.2,0.5,0,2,1],
	[0.5,0.2,0.2,-0.2,0.2,0.3,-0.3,1,1,0],
	[1,0.6,0.7,0.4,0.6,0.9,0.2,5,0,0],
	[0.4,0.2,-0.1,0.5,-0.2,0.2,0.3,4,2,2],
	[-0.1,0.7,0.4,0.1,-0.5,0.4,-0.2,2,1,1],
	[0.7,0.8,-0.2,0.6,-0.5,0.7,0.1,6,0,3],
	[0.4,-0.4,0.6,-0.3,0.7,0.5,0.4,8,2,0],
	[-0.5,0.3,-0.4,0.2,-0.3,-0.2,0.1,1,3,2],
	[0.5,0.4,0.4,0.7,0.1,0.6,-0.1,2,4,1],
	[-0.2,0.2,0.2,0.5,0.2,0.1,-0.4,3,4,3],
	[-0.4,-0.3,0.5,-0.5,0.5,-0.3,0.2,0,2,0],
	# Counter staff: never index their faces through the resident roster.
	[-0.25,0.66,-0.10,0.84,-0.52,-0.35,0.62,2,4,0],
	[0.96,0.66,0.48,0.35,0.12,0.40,-0.26,1,1,3],
	# The eight selectable player sculpts are independent of skin tone/hair.
	# Soft oval, angular malar, broad mandible, straight profile, open gaze,
	# high cheekbones, soft square, narrow oval. No face is a recolored NPC.
	[-0.53,-0.18,-0.26,0.05,0.18,-0.23,0.37,0,2,1],
	[-0.10,0.32,-0.51,0.43,0.98,0.08,-0.34,1,0,2],
	[0.99,0.52,0.46,-0.19,-0.18,0.48,0.51,3,1,0],
	[0.06,0.27,-0.21,0.85,-0.37,0.14,0.05,0,2,3],
	[-0.35,-0.04,0.33,-0.31,0.21,0.89,0.59,0,3,1],
	[0.19,-0.12,-0.38,0.31,0.88,-0.63,-0.15,2,1,0],
	[0.74,-0.29,0.42,-0.48,0.41,-0.17,0.36,1,0,3],
	[-0.88,0.79,-0.45,0.52,-0.58,0.11,-0.42,4,2,2]
]
const DEFAULT=[0.0,0.0,0.0,0.0,0.0,0.0,0.0,0,1,0]

static func clean_id(id: int) -> int:
	return id if id>=0 and id<FACES.size() else -1

static func profile(id: int) -> Array:
	return FACES[id] if clean_id(id)>=0 else DEFAULT

static func bell(v: float,c: float,w: float) -> float:
	var q: float=(v-c)/w
	return exp(-q*q)

# Common rest-space planes, not a substitute identity. Gives the cheek a
# malar shelf and the lower face a softer hollow, preserving the eye socket,
# brow attachment, mouth, scalp and every identity's expressive proportions.
static func facial_planes(p:Vector3)->Vector3:
	if p.y<1.557 or p.y>1.690 or p.z>0.0: return Vector3.ZERO
	var ax:=absf(p.x)
	var front:=1.0-smoothstep(-0.15,-0.07,p.z)
	var side:=smoothstep(0.026,0.042,ax)*(1.0-smoothstep(0.075,0.090,ax))
	var cheek:=bell(p.y,1.643-0.18*(ax-0.05),0.012)*bell(ax,0.054,0.025)
	var hollow:=bell(p.y,1.613,0.017)*bell(ax,0.058,0.015)
	var jaw:=bell(p.y,1.594,0.012)*bell(ax,0.060,0.017)
	var planes:=Vector3(signf(p.x)*(0.0025*cheek-0.0028*hollow+0.0015*jaw),0.0010*cheek,-0.0032*cheek+0.0027*hollow)*side*front
	# Nasal tip and alar wings, a split upper lip and a soft chin pad.
	# Gate by depth as well as height: the back of the head never changes.
	var nose_front:=1.0-smoothstep(-0.164,-0.149,p.z)
	var tip:=bell(p.y,1.634,0.009)*bell(ax,0.0,0.009)*nose_front
	var wing:=bell(p.y,1.628,0.007)*bell(ax,0.013,0.005)*nose_front
	var lip:=bell(p.y,1.610,0.0038)*bell(ax,0.007,0.005)*front
	var chin_pad:=bell(p.y,1.579,0.011)*bell(ax,0.0,0.027)*front
	planes+=Vector3(signf(p.x)*0.0014*wing,-0.0006*tip,-0.0019*tip-0.0011*wing-0.0009*lip-0.0013*chin_pad)
	# Roll the helix toward its outer edge and recess the centre of the pinna.
	var ear_depth:=bell(p.z,-0.046,0.014)*smoothstep(0.067,0.080,ax)
	planes.x+=signf(p.x)*ear_depth*(0.0017*bell(p.y,1.668,0.011)-0.0015*bell(p.y,1.650,0.010))
	return planes

# Keep the eye sockets, ears, scalp, neck and head bone pivot stable.
static func sculpt(p: Vector3,row: Array) -> Vector3:
	if p.y<1.545 or p.y>1.715 or p.z> -0.06:
		return p
	var x: float=absf(p.x)
	var front: float=1.0-smoothstep(-0.125,-0.065,p.z)
	var jaw: float=bell(p.y,1.591,0.029)*bell(x,0.045,0.032)*front
	var chin: float=bell(p.y,1.581,0.017)*bell(x,0.0,0.029)*front
	var nose: float=bell(p.y,1.640,0.024)*bell(x,0.0,0.020)*(1.0-smoothstep(-0.166,-0.147,p.z))
	var cheek: float=bell(p.y,1.637,0.024)*bell(x,0.050,0.023)*front
	var brow: float=bell(p.y,1.690,0.010)*bell(x,0.036,0.031)*front
	var mouth: float=bell(p.y,1.604,0.010)*bell(x,0.021,0.024)*front
	var d:=Vector3.ZERO
	d.x=p.x*(float(row[0])*0.22*jaw+float(row[2])*0.24*nose+float(row[4])*0.12*cheek+float(row[6])*0.15*mouth)
	d.y=-0.008*float(row[1])*chin+0.0025*float(row[5])*brow
	d.z=-0.008*float(row[1])*chin-0.010*float(row[3])*nose-0.006*float(row[4])*cheek-0.003*float(row[5])*brow
	return p+d

static func beard_name(id: int) -> String:
	return BEARDS[int(profile(id)[7])]
