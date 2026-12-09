extends RefCounted
# Regional rest-space sculpt for the post-100 kg athlete. All coordinates
# are in metres on the original mesh, not on the posed character.
# No random values, saved fields, bone scaling or renderer dependencies.
const UPPER_A=Vector3(0.1916056,1.4251211,-0.0218080)
const UPPER_B=Vector3(0.3617634,1.2300166,-0.0195768)
const FORE_B=Vector3(0.4971487,1.1012613,-0.2106007)
const HIP=Vector3(0.1117661,0.9503302,0.0038998)
const KNEE=Vector3(0.1553082,0.5164645,-0.0313106)
const ANKLE=Vector3(0.1999373,0.0736461,-0.0192598)
const FULL_ARM_SHIFT=0.05004384

static func bell(v: float,center: float,width: float) -> float:
	var d: float=(v-center)/width
	return exp(-d*d)

static func envelope(t: float,lo: float,hi: float) -> float:
	return smoothstep(0.0,lo,t)*(1.0-smoothstep(hi,1.0,t))

# Chest/back are not uniformly inflated: the ribcage widens more than
# the waist; pectoral, lat and trapezius heads have separate directions.
static func torso(p: Vector3,c: Vector3) -> Vector3:
	var x: float=absf(p.x)
	var y: float=p.y
	var z: float=p.z
	var front: float=1.0-smoothstep(-0.075,0.018,z)
	var rear: float=smoothstep(0.005,0.085,z)
	var trunk: float=1.0-smoothstep(0.19,0.31,x)
	# Pectoralis major is split into a clavicular shelf and a fuller
	# sternocostal belly. A narrow inferior fold keeps the chest from
	# reading as one inflated oval when the athlete is viewed obliquely.
	var pec: float=bell(x,0.105,0.095)*bell(y,1.33,0.092)*front*trunk*(1.0-smoothstep(0.155,0.245,x))
	var pec_clavicular: float=bell(x,0.112,0.086)*bell(y,1.397-0.12*x,0.043)*front*trunk
	var pec_lower: float=bell(x,0.112,0.086)*bell(y,1.292+0.16*x,0.048)*front*trunk
	var pec_fold: float=bell(x,0.108,0.092)*bell(y,1.248+0.22*x,0.013)*front*trunk
	var sternum: float=bell(x,0.0,0.012)*bell(y,1.335,0.075)*front
	# Rectus abdominis: four soft paired rows with a subtle linea alba and
	# tendinous intersections; the grooves are deliberately shallow.
	var abs_gate: float=smoothstep(0.985,1.025,y)*(1.0-smoothstep(1.215,1.255,y))*trunk*front
	var abs_rows: float=bell(y,1.045,0.027)+bell(y,1.105,0.027)+bell(y,1.165,0.026)+0.68*bell(y,1.211,0.022)
	var abs_bellies: float=abs_gate*abs_rows*bell(x,0.050,0.043)
	var abs_intersections: float=abs_gate*(bell(y,1.075+0.07*x,0.009)+bell(y,1.135+0.07*x,0.009)+0.75*bell(y,1.193+0.08*x,0.009))*bell(x,0.053,0.045)
	var linea_alba: float=abs_gate*bell(x,0.0,0.010)
	# Serratus slips descend diagonally from the ribs; the oblique wall
	# wraps around the flank instead of widening the entire waist.
	var serratus_axis: float=y+0.55*(x-0.15)
	var serratus: float=front*trunk*bell(x,0.166,0.034)*(bell(serratus_axis,1.174,0.017)+0.92*bell(serratus_axis,1.218,0.017)+0.72*bell(serratus_axis,1.260,0.016))
	var oblique: float=trunk*bell(x,0.158,0.052)*bell(y,1.105,0.105)
	# Posterior layers separate the lat sweep, teres/scapular shelf and
	# erector spinae from the central spinal groove.
	var lat: float=bell(x,0.155,0.086)*bell(y,1.24,0.135)*rear*trunk
	var lat_sweep: float=bell(x,0.164+0.10*(y-1.10),0.050)*bell(y,1.165,0.145)*rear*trunk
	var flank: float=bell(x,0.167,0.063)*bell(y,1.245,0.145)*trunk
	var trap: float=bell(x,0.083,0.085)*bell(y,1.43,0.074)*rear
	var scapular: float=bell(x,0.112,0.058)*bell(y,1.365-0.20*x,0.047)*rear
	var erector: float=bell(x,0.037,0.024)*bell(y,1.13,0.135)*rear
	var spine_groove: float=bell(x,0.012,0.009)*bell(y,1.18,0.15)*rear
	var core: float=bell(y,1.095,0.105)*trunk
	var lower: float=bell(y,0.945,0.085)*trunk
	var lateral: float=clampf(c.x/0.18,-1.0,1.0)
	var depth: float=clampf(c.z/0.10,-1.0,1.0)
	return Vector3(
		lateral*(0.012*pec+0.026*lat+0.021*flank+0.006*core+0.007*lower+0.004*oblique),
		0.010*trap+0.002*scapular,
		depth*(0.038*pec+0.0045*pec_clavicular+0.0025*pec_lower-0.0022*pec_fold-0.0015*sternum+0.0042*abs_bellies-0.0014*abs_intersections-0.0010*linea_alba+0.0040*serratus+0.027*lat+0.0035*lat_sweep+0.023*trap+0.0030*scapular+0.0028*erector-0.0014*spine_groove+0.010*core+0.008*lower))

# Directional muscle cross-sections along the full limb. Taper at joints
# so elbows/knees remain believable and fingers/feet retain their fit.
static func limb(p: Vector3,c: Vector3,a: Vector3,b: Vector3,shift: float,kind: int) -> Vector3:
	var axis: Vector3=(b-a).normalized()
	var length: float=a.distance_to(b)
	var t: float=clampf((p-a).dot(axis)/length,0.0,1.0)
	var origin: Vector3=a+Vector3(shift,0,0)
	var radial: Vector3=c-origin-axis*(c-origin).dot(axis)
	if radial.length_squared()<0.00000001:
		return Vector3.ZERO
	var direction: Vector3=radial.normalized()
	var front_axis: Vector3=(Vector3.FORWARD-axis*Vector3.FORWARD.dot(axis)).normalized()
	var front: float=clampf(direction.dot(front_axis),-1.0,1.0)
	var outer: float=absf(direction.dot(axis.cross(front_axis).normalized()))
	var belly: float=0.0
	match kind:
		0: # Upper arm: separate biceps and triceps heads, with soft insertions.
			var cap: float=bell(t,0.17,0.22)*smoothstep(0.0,0.14,t)
			var bi_long: float=bell(t,0.47,0.27)*maxf(front,0.0)*(0.78+0.22*outer)
			var bi_short: float=bell(t,0.42,0.25)*maxf(front,0.0)*(0.82+0.18*(1.0-outer))
			var tri_long: float=bell(t,0.40,0.29)*maxf(-front,0.0)*(0.80+0.20*outer)
			var tri_lateral: float=bell(t,0.51,0.24)*maxf(-front,0.0)*outer
			var tri_medial: float=bell(t,0.68,0.20)*maxf(-front,0.0)*(1.0-0.45*outer)
			var bi_groove: float=bell(t,0.49,0.28)*pow(maxf(0.0,1.0-outer),9.0)
			var tri_groove: float=bell(t,0.48,0.27)*pow(maxf(0.0,1.0-outer),8.0)
			belly=(0.015*cap+0.011*bi_long+0.009*bi_short+0.011*tri_long+0.008*tri_lateral+0.006*tri_medial-0.0018*bi_groove-0.0015*tri_groove+0.008*outer*bell(t,0.46,0.28))*envelope(t,0.12,0.68)
		1: # Forearm: brachioradialis, flexor and extensor compartments.
			var brachioradialis: float=bell(t,0.31,0.24)*maxf(front,0.0)
			var flexor_mass: float=bell(t,0.44,0.28)*maxf(front,0.0)*(0.76+0.24*(1.0-outer))
			var extensor_mass: float=bell(t,0.47,0.29)*maxf(-front,0.0)*(0.74+0.26*outer)
			var compartment_groove: float=bell(t,0.46,0.26)*pow(maxf(0.0,1.0-outer),9.0)
			belly=(0.0068*brachioradialis+0.0040*flexor_mass+0.0043*extensor_mass+0.0018*outer*bell(t,0.40,0.30)-0.0017*compartment_groove)*envelope(t,0.16,0.70)
		2: # Thigh: rectus femoris, vasti and hamstring bellies.
			var inner: float=1.0-smoothstep(-0.65,-0.10,direction.x)
			var quad_front: float=maxf(front,0.0)
			var ham_back: float=maxf(-front,0.0)
			var rectus: float=bell(t,0.44,0.31)*quad_front
			var vastus_lateral: float=bell(t,0.43,0.33)*quad_front*(0.68+0.32*outer)
			var vastus_medial: float=bell(t,0.65,0.23)*quad_front*(1.0-0.30*outer)
			var ham_lateral: float=bell(t,0.39,0.31)*ham_back*(0.72+0.28*outer)
			var ham_medial: float=bell(t,0.48,0.32)*ham_back*(0.82+0.18*(1.0-outer))
			var quad_groove: float=bell(t,0.49,0.30)*pow(maxf(0.0,1.0-outer),8.0)
			belly=(0.013*rectus+0.012*vastus_lateral+0.010*vastus_medial+0.007*ham_lateral+0.006*ham_medial-0.0016*quad_groove)*envelope(t,0.12,0.76)
			belly*=1.0-0.30*inner
		3: # Calf: distinct medial/lateral gastrocnemius heads and soleus.
			var medial_gastroc: float=bell(t,0.31,0.25)*maxf(-front,0.0)*(0.68+0.32*(1.0-outer))
			var lateral_gastroc: float=bell(t,0.38,0.26)*maxf(-front,0.0)*(0.68+0.32*outer)
			var soleus: float=bell(t,0.57,0.24)*maxf(-front,0.0)
			var achilles_groove: float=bell(t,0.36,0.25)*pow(maxf(0.0,1.0-outer),8.0)
			belly=(0.012*medial_gastroc+0.0105*lateral_gastroc+0.0040*soleus+0.003*outer*bell(t,0.40,0.30)-0.0020*achilles_groove)*envelope(t,0.10,0.68)
	if kind in [0,1]:
		belly*=1.0-0.60*smoothstep(0.12,0.82,-direction.x)
	return direction*belly

static func offset(source: Vector3,mid: Vector3,full: Vector3,bone: int,growth: float) -> Vector3:
	if growth<=1.0:
		return Vector3.ZERO
	var q: float=clampf((growth-1.0)/0.6,0.0,1.0)
	var side: float=-1.0 if source.x<0.0 else 1.0
	var p:=Vector3(absf(source.x),source.y,source.z)
	var c:=Vector3(absf(full.x),full.y,full.z)
	var regional:=Vector3.ZERO
	var carry: float=0.0
	var t: float=0.0
	match bone:
		0:
			regional=torso(source,full)
			carry=smoothstep(0.86,1.02,source.y)*(1.0-smoothstep(1.46,1.54,source.y))
		1: # Neck only. Never change the face, jaw or scalp.
			carry=0.25*bell(source.y,1.49,0.055)*(1.0-smoothstep(1.51,1.55,source.y))
			regional=Vector3(clampf(source.x/0.08,-1.0,1.0)*0.007,0,clampf(source.z/0.08,-1.0,1.0)*0.004)*carry
		2,8:
			t=(p-UPPER_A).dot(UPPER_B-UPPER_A)/(UPPER_B-UPPER_A).length_squared()
			carry=envelope(clampf(t,0.0,1.0),0.12,0.78)
			regional=limb(p,c,UPPER_A,UPPER_B,FULL_ARM_SHIFT,0)
			regional.x*=side
		3,9:
			t=(p-UPPER_B).dot(FORE_B-UPPER_B)/(FORE_B-UPPER_B).length_squared()
			carry=envelope(clampf(t,0.0,1.0),0.12,0.70)
			regional=limb(p,c,UPPER_B,FORE_B,FULL_ARM_SHIFT,1)
			regional.x*=side
		5,11:
			t=(p-HIP).dot(KNEE-HIP)/(KNEE-HIP).length_squared()
			carry=envelope(clampf(t,0.0,1.0),0.12,0.80)
			regional=limb(p,c,HIP,KNEE,0.0,2)
			regional.x*=side
		6,12:
			t=(p-KNEE).dot(ANKLE-KNEE)/(ANKLE-KNEE).length_squared()
			carry=envelope(clampf(t,0.0,1.0),0.12,0.72)
			regional=limb(p,c,KNEE,ANKLE,0.0,3)
			regional.x*=side
		_: # Palms, fingers and feet: original 100 kg surface/rig fit.
			return Vector3.ZERO
	# Preserve part of the existing muscle shape gradient at the 100 kg
	# boundary, then gradually favour the specific sculpt at larger weights.
	var inherited: Vector3=full-mid
	var inherited_gain: float=0.68
	if bone in [2,3,8,9]:
		# The legacy 100 kg morph already gives the upper limbs substantial
		# volume. Do not stack the full torso-scale extrapolation on top.
		inherited_gain=0.52
		# The original morph translates the complete arm with the clavicle.
		# Do not extrapolate that translation past the fixed max bind anchor.
		inherited.x-=side*(0.05004384-0.02677888)
		# Suppress medial bulk from the legacy extrapolation as well.
		if inherited.x*side<0.0:
			inherited.x*=0.45
	var old_shape: Vector3=inherited.limit_length(0.060)*carry*(q*inherited_gain*(1.0-0.24*q))
	var sculpt: Vector3=regional*(q*(0.65+0.35*q))
	var maximum: float=0.052
	if bone in [2,8]:
		maximum=0.046
	elif bone in [3,9]:
		maximum=0.032
	elif bone in [6,12]:
		maximum=0.035
	return (old_shape+sculpt).limit_length(maximum)
