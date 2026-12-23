extends RefCounted
# In normalized actor space; physical fixtures are in metres and are divided
# by stature exactly once. No timing, strength, progress or RPC changes here.
const SCOTT:=23
const FIRST_RING:=28
const LAST_RING:=33
const DB_SPACE:=Vector3(1.25,0,0)
const RING_R:=0.1075
const RING_GRIP:=0.0175
const RING_Y:=2.50
const RING_HALF:=0.265
const RING_TOP_Y:=3.54
const RING_TOP_X:=0.39

static func ik_kind(ex:int)->int:
	match ex:
		24:return 6
		28,29:return 0
		30,31:return 2
		32,33:return 5
		_:return 23 # neutral standing solver, explicit palm/elbow controls

static func dir_to(v:Vector3,fallback:Vector3)->Vector3:
	return v.normalized() if v.length_squared()>0.000001 else fallback

static func ring_frame(ex:int,t:float,sway:float,form:float,side:float)->Dictionary:
	# Two independently stabilized suspension points, not a reskinned fixed
	# bar. Each strap retains its true length; horizontal movement lifts it.
	var q:=smoothstep(0.0,1.0,clampf(t,0.0,1.0))
	var arc:=sin(PI*q)
	var width:=RING_HALF
	var z:=0.0
	var yaw:=0.95
	if ex in [28,29]:
		width=lerpf(RING_HALF,0.207,q);z=0.075*arc-(0.025 if ex==29 else 0.044)*q
		yaw=lerpf(0.95,0.32,q)
	elif ex in [30,31]:
		var transition:=smoothstep(0.36,0.70,q)
		# The two rings open gradually as the shoulders roll over the
		# wrists. A narrow, late flare drove tall athletes through a wrist.
		var passage:=sin(PI*smoothstep(0.20,0.84,q))
		width=RING_HALF-0.036*sin(PI*minf(1.0,q*1.9))+0.104*passage+0.030*sin(PI*transition)
		z=0.125*sin(TAU*q)-0.045*transition
		if ex==31:z+=0.19*sin(TAU*q)
		yaw=lerpf(0.95,1.25,transition)-0.35*arc
	else:
		width=lerpf(0.305,0.245,q) if ex==32 else 0.248+0.016*arc
		z=0.055*arc if ex==32 else 0.016*sin(TAU*q)
		yaw=lerpf(0.75,1.28,q)
	var correction:float=clampf(sway,-1,1)*0.024+(1.0-clampf(form,0,1))*0.009
	var x:=side*width+correction*(0.65+0.35*side)*arc
	z+=side*arc*(0.009+0.22*correction)
	var top:=Vector3(side*RING_TOP_X,RING_TOP_Y,0)
	var strap_len:=Vector2(RING_TOP_X-RING_HALF,RING_TOP_Y-(RING_Y+RING_R)).length()
	var attach:=Vector3(x,top.y-sqrt(maxf(0.02,strap_len*strap_len-pow(x-top.x,2)-z*z)),z)
	var center:=attach-Vector3.UP*RING_R
	return {"top":top,"attach":attach,"center":center,"hand":center-Vector3.UP*RING_R,"yaw":side*(yaw+0.05*correction)}

static func base(hip:Vector3,shoulder:Vector3,head:Vector3)->Dictionary:
	return {"hip":hip,"shoulder":shoulder,"head":head,"hands":[],"knees":[],"ankles":[],"pitch":[0.0,0.0],"twist":0.0,"gait":{"tool_poles":[],"tool_axes":[],"tool_palms":[],"tool_radii":[]}}

# Exact shoulder and elbow geometry independent of foot contact / standing
# height. Choose the physically higher intersection of the two limb spheres.
static func scott_shoulder(hip:Vector3,elbow:Vector3,trunk:float,upper:float,dx:float)->Vector3:
	var h:=Vector2(hip.y,hip.z);var e:=Vector2(elbow.y,elbow.z)
	var u:Vector2=(e-h).normalized();var d:=h.distance_to(e)
	var up2:=maxf(0.001,upper*upper-dx*dx)
	var v:=clampf((trunk*trunk-up2+d*d)/(2.0*d),0.0,trunk)
	var lift:=sqrt(maxf(0.0,trunk*trunk-v*v))
	var perp:=Vector2(-u.y,u.x)
	if perp.x<0:perp=-perp
	var s:=h+u*v+perp*lift
	return Vector3(0,s.x,s.y)

# Convert the contact point of a hand grip to a reachable wrist using the
# same hand length and grip radius as the production two-bone IK solver.
static func finish_hand(out:Dictionary,shoulder:Vector3,elbow:Vector3,wrist:Vector3,axis:Vector3,palm:Vector3,hand_len:float,radius:float)->void:
	axis=dir_to(axis,Vector3.DOWN)
	palm=dir_to(palm-axis*palm.dot(axis),Vector3.FORWARD)
	out.hands.append(wrist+axis*hand_len*0.52+palm*radius)
	out.gait.tool_axes.append(axis);out.gait.tool_palms.append(palm)
	out.gait.tool_poles.append(dir_to(elbow-shoulder,Vector3.BACK));out.gait.tool_radii.append(radius)

static func target(ex:int,phase:float,sway:float,form:float,scale_m:float,arm:Vector2,hand_len:float,trunk:float,body_width:float,mass:float)->Dictionary:
	var q:=clampf(phase,0,1) if ex in [30,31] else smoothstep(0,1,clampf(phase,0,1));var arc:=sin(PI*q)
	var inv:=1.0/scale_m;var hip:=Vector3(0,0.935,0);var shoulder:=hip+Vector3.UP*trunk
	var head:=shoulder+Vector3(0,0.27,-0.032)
	# Inverse-normalized physical casting diameter: fixed-size tools consume
	# more relative shoulder/leg clearance on a short athlete.
	var db_bulk:=clampf((preload("res://dumbbell_cast.gd").dims(mass).x*inv-.04)/.125,0.,1.15) if ex in [24,25,26,27] else 0.0
	var seat:=Vector3(0,0.46*inv+0.112,0.27*inv)
	if ex==23:
		hip=seat
		shoulder=scott_shoulder(hip,Vector3(0,0.932,-0.18)*inv,trunk,arm.x,0.17*inv-body_width)
		head=shoulder+Vector3(0,0.263,-0.066)
	elif ex==24:
		shoulder=Vector3(0,0.52*inv+0.13,-0.10)
		hip=shoulder+Vector3(0,-0.02,0.475).normalized()*trunk
		head=shoulder+Vector3(0,-0.008,-0.275)
	elif ex in [25,26,27]:
		var offset:=DB_SPACE*inv
		hip=offset+Vector3(0,0.847 if ex==25 else 0.935,0.05 if ex==25 else 0.0)
		var upper:=Vector3(0,0.49,-0.872).normalized() if ex==25 else Vector3.UP
		shoulder=hip+upper*trunk
		head=shoulder+(Vector3(0,0.160,-0.205) if ex==25 else Vector3(0,0.27,-0.025))
	else:
		var r0:=ring_frame(ex,phase,sway,form,-1.0);var r1:=ring_frame(ex,phase,sway,form,1.0)
		var mid:Vector3=(Vector3(r0.hand)+Vector3(r1.hand))*0.5*inv
		var loaded:=clampf(mass/60.0,0,1)
		var below:=arm.x+arm.y+hand_len*0.27-0.015
		var shoulder_rel:=Vector3(0,-below,0.07)
		var tilt:=0.03
		if ex in [28,29]:
			var high:=clampf(phase-1.0,0.0,0.28)
			shoulder_rel=Vector3(0,lerpf(-below,0.015,q)+0.52*high,lerpf(0.075,0.20,q)-0.16*high)
			tilt=0.04+arc*(0.085-0.035*loaded)
		elif ex in [30,31]:
			var pull:=smoothstep(0,0.48,q);var turnover:=smoothstep(0.31,0.82,q);var press:=smoothstep(0.65,1.0,q)
			# Pass AROUND rather than through the suspended palms. Maintain
			# forearm lever arm while shoulder height crosses the handle plane.
			var clearance_arc:float=0.086*exp(-pow((q-0.52)/0.18,2))
			shoulder_rel=Vector3(0,-below+(below-0.035)*pull+0.29*turnover+0.17*press,0.065+0.17*pull-0.40*turnover+0.15*press+clearance_arc)
			tilt=0.03+turnover*(1.0-press)*0.38
			if ex==31:tilt+=sin(q*TAU)*(0.26+absf(sway)*0.04)
		elif ex==32:
			shoulder_rel=Vector3(0,lerpf(0.18,0.44,q),lerpf(-0.175,-0.03,q));tilt=lerpf(0.31,0.04,q)
		else:
			shoulder_rel=Vector3(0,lerpf(0.19,0.435,q)+0.008*arc,lerpf(-0.15,-0.025,q));tilt=lerpf(0.20,0.04,q)+0.014*arc
		shoulder=mid+shoulder_rel
		hip=shoulder-Vector3(0,cos(tilt),-sin(tilt))*trunk
		head=shoulder+Vector3(0,0.267,-0.044)
	var out:=base(hip,shoulder,head)
	out.gait["tool_kind"]=ex;out.gait["exercise_grip"]=0.7;out.gait["exercise_drive"]=0.72+0.14*arc
	for i in 2:
		var side:=float(-1 if i==0 else 1);var body_side:float=-side if ex==24 else side
		var s:=shoulder+Vector3.RIGHT*body_side*body_width
		var knee:=hip+Vector3(body_side*0.13,-0.44,-0.045)
		var ankle:=Vector3(hip.x+body_side*0.14,0.074*inv,0.07)
		if ex==23:knee=hip+Vector3(body_side*0.18,-0.105,-0.37);ankle=Vector3(body_side*0.26,0.075*inv,-0.19*inv)
		elif ex==24:knee=Vector3(body_side*0.19,0.42,0.75);ankle=Vector3(body_side*0.225,0.075*inv,0.86)
		elif ex==25:knee=hip+Vector3(body_side*0.15,-0.40,-0.18);ankle=Vector3(hip.x+body_side*0.17,0.075*inv,0.045)
		elif ex>=28:
			var kip:=sin(q*TAU)*0.33 if ex==31 else 0.0
			knee=hip+Vector3(side*0.11,-0.418,-0.05+kip);ankle=knee+Vector3(0,-0.386,0.15+kip*0.45)
		out.knees.append(knee);out.ankles.append(ankle)
		if ex>=28:
			var ring:=ring_frame(ex,phase,sway,form,side);var hand:Vector3=ring.hand*inv
			out.hands.append(hand)
			var above:=0.0 if ex in [28,29] else (1.0 if ex in [32,33] else smoothstep(0.25,0.83,phase))
			var ang:=lerpf(0.37,PI-0.38,above)
			var haxis:=Vector3(0,cos(ang),-sin(ang))
			var palm:=dir_to(Vector3(-0.23*side,0.48,0.82)-haxis*Vector3(-0.23*side,0.48,0.82).dot(haxis),Vector3.BACK)
			if ex in [32,33]:
				# The lowest point of the ring has a horizontal tangent. Let both
				# neutral grips turn with the *actual* ring, not an imaginary bar.
				var thumbward:=side*Vector3.RIGHT.rotated(Vector3.UP,float(ring.yaw))
				var across:=thumbward.cross(Vector3.UP)*side
				haxis=(across*0.94-Vector3.UP*0.34).normalized()
				palm=dir_to(Vector3.DOWN-haxis*Vector3.DOWN.dot(haxis),Vector3.DOWN)
			out.gait.tool_axes.append(haxis);out.gait.tool_palms.append(palm);out.gait.tool_radii.append(RING_GRIP*inv)
			out.gait.tool_poles.append(Vector3(side*lerpf(0.60,0.33,above),lerpf(-0.64,-0.10,above),0.88))
			continue
		var e:=s;var w:=s;var haxis:=Vector3.DOWN;var paxis:=Vector3.FORWARD
		if ex==23:
			e=Vector3(side*0.17,0.932,-0.18)*inv
			var angle:=lerpf(-0.46,1.73,q)
			haxis=Vector3(0,sin(angle),-cos(angle));w=e+haxis*arm.y;paxis=Vector3(0,-haxis.z,haxis.y)
		elif ex==24:
			var upper:=Vector3(body_side*lerpf(0.76,0.27+.20*db_bulk,q),lerpf(-0.17,0.97,q),lerpf(0.63,0.03,q)).normalized()
			haxis=Vector3(body_side*lerpf(-0.06,-.12+.27*db_bulk,q),0.99,-0.15+0.08*q).normalized()
			e=s+upper*arm.x;w=e+haxis*arm.y;paxis=Vector3(0,0.18,0.98)
		elif ex==25:
			var theta:=lerpf(0.10,1.98,q)
			e=s+Vector3(side*(.27+.45*db_bulk),-cos(theta),sin(theta)).normalized()*arm.x
			haxis=Vector3(side*(.10+.26*db_bulk),-0.99,0.13-0.23*q).normalized();w=e+haxis*arm.y;paxis=Vector3(0,-0.1,-1.0)
		elif ex==26:
			var theta:=lerpf(.23+.30*db_bulk,1.53,q)
			e=s+Vector3(side*sin(theta),-cos(theta),-0.09).normalized()*arm.x
			haxis=Vector3(side*sin(theta-0.10),-cos(theta-0.10),-0.30).normalized()
			w=e+haxis*arm.y;paxis=Vector3(0,-0.05,-1)
		elif ex==27:
			e=s+Vector3(side*.04,.96,.39+.26*db_bulk).normalized()*arm.x
			var dx:float=side*0.042*inv-e.x+hip.x
			var theta:=lerpf(-0.98,1.43,q)
			var yz:=sqrt(maxf(0.001,pow(arm.y+0.52*hand_len,2)-dx*dx))
			haxis=Vector3(dx,yz*sin(theta),yz*cos(theta)).normalized()
			w=e+haxis*arm.y;paxis=Vector3(0,0.0,1.0)
		finish_hand(out,s,e,w,haxis,paxis,hand_len,0.014*inv)
	return out
