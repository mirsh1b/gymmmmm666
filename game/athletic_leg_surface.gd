extends RefCounted
# Build the lower body on the *neutral leg*, not on a radial extrapolation of
# the heavyweight torso mesh. The knee, ankle and shoe remain anatomical
# landmarks at all weights. Fine insertions are part of the lit surface.
const HIP:=Vector3(0.1117661,0.9503302,0.0038998)
const KNEE:=Vector3(0.1553082,0.5164645,-0.0313106)
const ANKLE:=Vector3(0.1999373,0.0736461,-0.0192598)

static func bell(v:float,c:float,w:float)->float:
	var x:float=(v-c)/w
	return exp(-x*x)
static func band(t:float,a:float,b:float,c:float,d:float)->float:
	return smoothstep(a,b,t)*(1.0-smoothstep(c,d,t))

static func frame(p:Vector3,a:Vector3,b:Vector3)->Array:
	var axis:Vector3=b-a;var t:float=(p-a).dot(axis)/axis.length_squared()
	var radial:Vector3=(p-a-axis*t).normalized()
	var forward:Vector3=(Vector3.FORWARD-axis*(axis.dot(Vector3.FORWARD)/axis.length_squared())).normalized()
	return [t,radial,radial.dot(forward)]

# Return pinned reference + trained delta, profiled for each individual vertex.
# A lateral and a medial vastus peak at different heights. The calf carries
# two posterior heads and a long soleus rather than a ball around the shin.
static func parts(p:Vector3,thigh:float,shin:float,pelvis:float)->Array:
	var x:=absf(p.x);var y:=p.y
	if y<0.064 or y>1.025 or x>0.32:return []
	var q:=Vector3(x,y,p.z);var mirror:=Vector3(signf(p.x),1,1)
	var base:=Vector3.ZERO
	var glutes:=Vector3.ZERO;var quads:=Vector3.ZERO;var hamstrings:=Vector3.ZERO;var calves:=Vector3.ZERO
	var lower_owner:float=clampf(thigh+shin,0,1)
	if thigh>0.0001:
		var f:=frame(q,HIP,KNEE);var t:float=f[0];var dir:Vector3=f[1];var ant:float=f[2]
		var lateral:=clampf(dir.x,0,1);var medial:=clampf(-dir.x,0,1)
		var anterior:=maxf(ant,0);var posterior:=maxf(-ant,0)
		var belly:=band(t,-0.13,0.11,0.79,1.02)
		var quad_front:=bell(t,0.43,0.33)*pow(anterior,1.3)
		var vastus_lat:=bell(t,0.45,0.29)*lateral*(0.39+0.61*anterior)
		var teardrop:=bell(t,0.76,0.144)*medial*(0.33+0.67*anterior)
		var ham_outer:=bell(t,0.39,0.31)*posterior*(0.47+0.53*lateral)
		var ham_inner:=bell(t,0.57,0.25)*posterior*(0.49+0.51*medial)
		var adduct:=bell(t,0.21,0.24)*medial
		# Separate anterior and posterior bellies. The adductor supports
		# both groups and does not become an extra unearned training stat.
		var wrap:=dir*mirror*thigh*belly*(1.0-0.21*medial)
		# Layer the directional heads on a continuous cross section. A
		# lateral thigh must widen under training even when it faces neither
		# a forward quad bell nor a narrowly posterior hamstring bell.
		var share:=clampf(0.52+0.31*ant+0.095*lateral-0.065*medial,0.17,0.88)
		var column:=0.058*(0.70+0.30*bell(t,0.38,0.42))
		quads=wrap*(column*share+0.025*quad_front+0.028*vastus_lat+0.017*teardrop+0.013*adduct)
		# The lower medial head descends closer to the patella than the
		# outer head. Separate it from rectus without inflating the whole
		# thigh; the zero-training reference and both attachments stay put.
		var rectus_edge:=bell(t,0.52,0.24)*bell(ant,0.73,0.13)*lateral
		quads+=wrap*(0.0058*teardrop+0.0028*vastus_lat-0.0055*rectus_edge)
		var front_channel:=bell(t,0.54,0.25)*bell(ant,0.69,0.16)*maxf(dir.x,0.)
		var med_channel:=bell(t,0.62,0.20)*bell(ant,0.51,0.16)*medial
		quads+=wrap*(0.009*teardrop+0.008*vastus_lat-0.009*front_channel-0.006*med_channel+0.006*bell(t,0.37,0.22)*pow(anterior,4.0))
		hamstrings=wrap*(column*(1.0-share)+0.038*ham_outer+0.035*ham_inner-0.007*bell(dir.x,0.04,0.18)*posterior*bell(t,0.48,0.25)+0.012*adduct)
		base+=dir*mirror*thigh*belly*(0.0040*quad_front+0.004*ham_outer+0.003*adduct)
	if shin>0.0001:
		var f:=frame(q,KNEE,ANKLE);var t:float=f[0];var dir:Vector3=f[1];var ant:float=f[2]
		var lat:=clampf(dir.x,0,1);var med:=clampf(-dir.x,0,1)
		var rear:=clampf(-ant,0,1);var front:=clampf(ant,0,1)
		var gast_lat:=bell(t,0.29,0.182)*lat*(0.32+0.68*rear)
		var gast_med:=bell(t,0.38,0.208)*med*(0.32+0.68*rear)
		var rear_belly:=bell(t,0.335,0.231)*rear
		var soleus:=bell(t,0.56,0.24)*(0.52*rear+0.34*lat+0.22*med)
		var tibial:=bell(t,0.44,0.27)*front*(0.25+0.75*lat)
		var long_taper:=band(t,0.02,0.14,0.70,0.92)
		# Gastrocnemius heads sit high and behind; the soleus keeps a broad
		# lower calf that runs into a thin, unchanged Achilles and ankle.
		var side_sweep:=bell(t,0.37,0.28)*(0.94*lat+0.82*med)
		var muscle:=0.028*gast_lat+0.033*gast_med+0.032*rear_belly+0.025*soleus+0.006*tibial+0.026*side_sweep
		calves=dir*mirror*shin*long_taper*muscle
		# Paired gastrocnemius heads turn into one Achilles tendon. Read
		# the two training-dependent oblique planes, not a circular shin.
		var midline:=bell(t,0.365,0.18)*bell(dir.x,-0.05,0.23)*rear
		calves+=dir*mirror*shin*long_taper*(0.0095*gast_med+0.0068*gast_lat-0.0098*midline)
		base+=dir*mirror*shin*long_taper*(0.003*rear_belly+0.002*soleus)
	var glute_gate:=maxf(smoothstep(-0.027,0.033,p.z),0.60*smoothstep(0.07,0.165,x))*band(y,0.805,0.899,0.960,1.025)*pelvis
	if glute_gate>0.0:
		var seat:=bell(x,0.092,0.072)*glute_gate
		glutes=Vector3(signf(p.x)*(0.014*seat+0.022*smoothstep(0.066,0.16,x)*glute_gate),0.002*seat,0.048*seat*smoothstep(-0.010,0.064,p.z))
		base+=Vector3(0,0,0.003*seat)
	var blend:=clampf(lower_owner+glute_gate,0,1)*smoothstep(0.064,0.116,y)*(1.0-smoothstep(0.955,1.025,y))
	if blend<0.0001:return []
	return [base,glutes,quads,hamstrings,calves,blend]

static func build(vertices:PackedVector3Array,bones:PackedInt32Array,weights:PackedFloat32Array)->Array:
	var ix:=PackedInt32Array();var neutral:=PackedVector3Array();var mixv:=PackedFloat32Array()
	var glutes:=PackedVector3Array();var quads:=PackedVector3Array()
	var hamstrings:=PackedVector3Array();var calves:=PackedVector3Array()
	for i in vertices.size():
		var p:Vector3=vertices[i]
		if p.y<0.064 or p.y>1.025:continue
		var thigh:=0.0;var shin:=0.0;var pelvis:=0.0
		for j in 4:
			var id:int=bones[i*4+j];var w:float=weights[i*4+j]
			if id in [5,11]:thigh+=w
			elif id in [6,12]:shin+=w
			elif id==0:pelvis+=w
		var result:=parts(p,thigh,shin,pelvis)
		if result.is_empty():continue
		ix.append(i);neutral.append(result[0]);glutes.append(result[1])
		quads.append(result[2]);hamstrings.append(result[3]);calves.append(result[4]);mixv.append(result[5])
	return [ix,neutral,glutes,quads,hamstrings,calves,mixv]
