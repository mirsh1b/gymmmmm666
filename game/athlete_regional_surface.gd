extends RefCounted
# Signed, metre-scale rest-space flesh morphs. The sparse atlas is shared
# across every athlete; it contains no player values or mutable per-pose state.
# The shared training rig still supplies skeleton, stature and contact anchors.
const N:=8 # lat+trap, L/R biceps, L/R triceps, forearms, chest, delts
const A:=Vector3(0.1916056,1.4251211,-0.0218080)
const E:=Vector3(0.3617634,1.2300166,-0.0195768)
const W:=Vector3(0.4971487,1.1012613,-0.2106007)
const ARM_AX:Vector3=Vector3(0.1701578,-0.1951045,0.0022312)
const FORE_AX:Vector3=Vector3(0.1353853,-0.1287553,-0.1910239)

# Layout is private to this immutable atlas; the public eight named training
# groups are projected by anatomical_physique. Side dominance is visual only.
static func coordinates(groups:Array)->Array:
	return [(float(groups[1])+float(groups[2]))*0.5,groups[11],groups[12],groups[13],groups[14],groups[15],groups[0],(float(groups[9])+float(groups[10]))*0.5,groups[3],groups[4]]

static func bell(v:float,c:float,w:float)->float:
	var x:float=(v-c)/w
	return exp(-x*x)

static func strength(v:float)->float:
	# Gradual beginner growth; no step change at a rank or at a bodyweight.
	return pow(clampf(v/1.6,0.0,1.0),0.87)

static func arm_point(q:Vector3,start:Vector3,edge:Vector3)->Array:
	var len2:=edge.length_squared()
	var t:float=(q-start).dot(edge)/len2
	var r:Vector3=q-start-edge*t
	var dir:Vector3=r.normalized()
	var front:Vector3=(Vector3.FORWARD-edge*Vector3.FORWARD.dot(edge)/len2).normalized()
	return [t,dir,dir.dot(front)]

# region, vertex and rest-direction lists are filled once, not once per body.
static func add_zone(indices:Array,deltas:Array,id:int,i:int,v:Vector3)->void:
	if v.length_squared()<0.000000000025:return
	indices[id].append(i);deltas[id].append(v)

static func build(vertices:PackedVector3Array,bones:PackedInt32Array,weights:PackedFloat32Array,tints:PackedColorArray)->Array:
	var ix:Array=[];var delta:Array=[]
	for j in N:ix.append(PackedInt32Array());delta.append(PackedVector3Array())
	for i in vertices.size():
		var p:Vector3=vertices[i];var safe:float=tints[i].a
		if p.y<1.005 or p.y>1.515 or safe<0.0001:continue
		var trunk:=0.0;var upper:=0.0;var fore:=0.0
		for j in 4:
			var b:int=bones[i*4+j];var w:float=weights[i*4+j]
			if b==0:trunk+=w
			elif b in [2,8]:upper+=w
			elif b in [3,9]:fore+=w
		var x:=absf(p.x);var y:=p.y;var z:=p.z;var side:=signf(p.x);var q:=Vector3(x,y,z)
		if trunk>0.0001:
			var outer:=smoothstep(0.045,0.128,x)
			var dorsal:=smoothstep(-0.027,0.042,z)
			var lat:=bell(y,1.247+0.20*x,0.112)*outer*dorsal
			var scap:=bell(x,0.089,0.065)*bell(y,1.348+0.21*x,0.064)*dorsal
			var neck_fade:=1.0-smoothstep(1.437,1.490,y)
			# Broad paired lats, slanting scapular planes and a stable spinal
			# channel: growth is not an isotropic expansion of the back.
			var ridge:=bell(x,0.067+0.32*(y-1.22),0.035)*bell(y,1.323,0.098)*dorsal
			var lower_lat:=bell(x,0.115+0.32*(y-1.17),0.041)*bell(y,1.208,0.092)*dorsal
			var back:=Vector3(side*(0.060*lat+0.012*scap+0.007*lower_lat),0.004*scap,0.035*scap+0.020*lat+0.011*ridge)
			var lumbar:=bell(x,0.046+0.20*(y-1.11),0.027)*bell(y,1.177,0.106)*dorsal
			var shoulder_blade:=bell(x,0.11+0.4*(y-1.315),0.029)*bell(y,1.336,0.063)*dorsal
			back.z+=0.012*lumbar+0.009*shoulder_blade-0.007*bell(x,0.,0.028)*bell(y,1.285,0.133)*dorsal
			add_zone(ix,delta,0,i,back*trunk*safe*neck_fade)
			var chest_gate:=smoothstep(1.237,1.269,y)*(1.0-smoothstep(1.407,1.455,y))*(1.0-smoothstep(-0.082,-0.033,z))
			var pec:=bell(x,0.093,0.076)*bell(y,1.318+0.16*x,0.068)*chest_gate
			var inferior:=bell(x,0.099,0.066)*bell(y,1.272+0.14*x,0.022)*chest_gate
			var clavic:=bell(x,0.091,0.067)*bell(y,1.38+0.13*x,0.030)*chest_gate
			var border:=bell(x,0.104,0.071)*bell(y,1.258+0.11*x,0.014)*chest_gate
			add_zone(ix,delta,6,i,Vector3(side*(0.014*pec+0.004*inferior),0.002*pec,-0.052*pec-0.016*inferior-0.010*clavic+0.008*border)*safe*trunk)
		if upper>0.0001:
			var h:=arm_point(q,A,ARM_AX);var t:float=h[0];var dir:Vector3=h[1];var ant:float=h[2]
			if t<0.94 and t> -0.15:
				var radial:=dir*Vector3(side,1,1)*safe*upper
				# Muscle bellies leave a common undeformed tendon at the elbow.
				# The biceps sits in front, the triceps wraps the posterior and
				# lateral arm instead of enlarging the exact same cylinder.
				var gate:=smoothstep(0.16,0.32,t)*(1.0-smoothstep(0.72,0.91,t))
				var space:=lerpf(0.50,1.0,smoothstep(-0.7,0.25,dir.x))
				var bi:=gate*bell(t,0.51,0.25)*smoothstep(-0.06,0.77,ant)
				var tri:=gate*bell(t,0.47+0.075*maxf(dir.x,0.0),0.28)*(0.84*smoothstep(-0.07,0.77,-ant)+0.16*smoothstep(0.50,0.94,dir.x))
				var bi_peak:=bell(t,0.57-0.06*dir.x,0.16)*smoothstep(0.35,0.86,ant)
				var brachialis:=gate*bell(t,0.69,0.16)*bell(ant,0.15,0.36)*maxf(dir.x,0.)
				var bicipital_seam:=gate*bell(t,0.52,0.22)*bell(ant,0.39,0.20)*maxf(dir.x,0.)
				add_zone(ix,delta,1 if side<0 else 2,i,radial*space*(0.048*bi+0.024*gate*bi_peak+0.0105*brachialis-0.0065*bicipital_seam))

				var tr_lat:=bell(t,0.53,0.19)*maxf(dir.x,0.0)*smoothstep(-0.02,0.51,-ant)
				add_zone(ix,delta,3 if side<0 else 4,i,radial*space*(0.051*tri+0.024*gate*tr_lat+0.013*gate*bell(t,0.40,0.23)*smoothstep(0.4,0.93,-ant)-0.007*gate*bell(t,0.65,0.14)*bell(ant,-0.91,0.17)))
				var cap:=bell(t,0.13,0.20)*(1.0-smoothstep(0.36,0.55,t))*smoothstep(-0.16,0.32,dir.x)
				add_zone(ix,delta,7,i,radial*cap*(0.027+0.022*maxf(dir.x,0.0)+0.013*maxf(ant,0.)+0.012*maxf(-ant,0.0)-0.008*bell(ant,0.44,0.22)+0.010*bell(t,0.18,0.14)*bell(ant,0.02,0.52)))
		if fore>0.0001:
			var h:=arm_point(q,E,FORE_AX);var t:float=h[0];var dir:Vector3=h[1]
			var taper:=smoothstep(0.04,0.19,t)*(1.0-smoothstep(0.63,0.88,t))
			var ext:=bell(t,0.29,0.22)*maxf(dir.x,0.0);var flex:=bell(t,0.40,0.27)*(0.55+0.45*maxf(float(h[2]),0.0))
			add_zone(ix,delta,5,i,dir*Vector3(side,1,1)*safe*fore*taper*(0.024*flex+0.022*ext+0.010*bell(t,0.25,0.16)*maxf(-float(h[2]),0)+0.006*bell(float(h[2]),0.60,0.30)*bell(t,0.42,0.19)-0.004*bell(float(h[2]),0.16,0.22)*bell(t,0.48,0.2)))
	return [ix,delta]

static func offsets(atlas:Array,key:Array,n:int)->PackedVector3Array:
	var result:=PackedVector3Array()
	if key.size()<21 or atlas.size()!=2:return result
	result.resize(n)
	var src:Array=[0,3,3,4,4,3,1,2]
	for zone in N:
		# The three authored weight frames already contain an average arm,
		# shoulder, etc. Subtract that coarse component before applying
		# separately earned volume. No double inflation at high body mass.
		var amount:=strength(float(key[13+zone]))-strength(float(key[src[zone]]))
		if absf(amount)<0.000001:continue
		var ids:PackedInt32Array=atlas[0][zone];var ds:PackedVector3Array=atlas[1][zone]
		for k in ids.size():result[ids[k]]+=ds[k]*amount
	return result
