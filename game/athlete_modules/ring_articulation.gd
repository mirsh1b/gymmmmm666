extends RefCounted
## Handles are the constraint; elbows are not little flaps attached to a
## prerecorded torso. Build three rigid links from the handle inward. Shapes
## remain independent of physique, timing and scores.
const R:=.1075
const GRIP:=.0175
const HALF:=.265
const H:=2.50
const TOP:=3.54
const XTOP:=.39
static func smooth01(a:float,b:float,x:float)->float:return smoothstep(a,b,x)
static func axes(ex:int,t:float)->Vector3:
	# Two sagittal axes (upper arm, forearm): 0 = UP; positive Z points behind.
	var q:=smooth01(0,1,clampf(t,0.,1.))
	if ex in [28,29]:
		return Vector3(lerpf(.135,2.13,q),lerpf(-.035,-.16,q),0.)
	if ex in [30,31]:
		var pull:=smooth01(0.,.45,t);var roll:=smooth01(.36,.80,t);var press:=smooth01(.69,1.,t)
		var upper:=lerpf(.135,2.16,pull);upper=lerpf(upper,1.58,roll);upper=lerpf(upper,PI-.081,press)
		var lower:=lerpf(-.035,-.20,pull);lower=lerpf(lower,-PI+.25,roll);lower=lerpf(lower,-PI+.03,press)
		return Vector3(upper,lower,roll)
	if ex==32:return Vector3(lerpf(1.43,PI-.080,q),lerpf(-PI+.30,-PI+.03,q),1.)
	# An isometric straight-arm support is not another dip progressing upward.
	return Vector3(PI-.070+.020*sin(TAU*t),-PI+.035-.011*sin(TAU*t),1.)
static func frame(ex:int,t:float,sway:float,form:float,side:float)->Dictionary:
	var q:=smooth01(0.,1.,clampf(t,0.,1.));var arc:=sin(PI*q);var width:=HALF;var z:=0.;var yaw:=side*1.35
	if ex in [28,29]:
		width=lerpf(HALF,.230,q);z=.038*arc-.027*q;yaw=side*lerpf(1.32,.68,q)
	elif ex in [30,31]:
		var pull:=smooth01(0.,.43,t);var roll:=smooth01(.36,.80,t);var press:=smooth01(.70,1.,t)
		width=lerpf(HALF,.237,pull)+.057*sin(PI*roll)+.018*press
		z=.035*arc+.034*sin(TAU*q)-.035*roll
		if ex==31:z+=.19*sin(TAU*q)
		# The free handle follows the changing forearm line through turnover:
		# the neutral yaw at hang gives way to a diagonal false grip, then RTO.
		var turn:=smooth01(.21,.49,t);var settle:=smooth01(.54,.82,t)
		yaw=side*lerpf(lerpf(1.32,2.38,turn),PI-1.31,settle)
	elif ex==32:
		width=lerpf(.280,.252,q);yaw=side*(PI-lerpf(1.00,1.38,q));z=.020*arc
	else:
		width=.252+.002*arc;yaw=side*(PI-1.38+.018*arc);z=.004*sin(TAU*q)
	var shake:=clampf(sway,-1.,1.)*(.018 if ex!=29 else .013)+(.003*(1.-clampf(form,0.,1.)))
	var x:=side*width+shake*(.35+.48*side)*arc
	z+=side*arc*(.003+.20*shake)
	var top:=Vector3(side*XTOP,TOP,0);var l:=Vector2(XTOP-HALF,TOP-H-R).length()
	var attach:=Vector3(x,TOP-sqrt(maxf(.02,l*l-pow(x-top.x,2)-z*z)),z)
	var center:=attach-Vector3.UP*R
	return {"top":top,"attach":attach,"center":center,"hand":center-Vector3.UP*R,"yaw":yaw,"tangent":Vector3(cos(yaw),0.,-sin(yaw))}
static func elbow_from(sh:Vector3,w:Vector3,pole:Vector3,limb:Vector2)->Vector3:
	var d:=clampf(sh.distance_to(w),absf(limb.x-limb.y)+.001,limb.x+limb.y-.0005)
	var axis:Vector3=(w-sh).normalized();var t:float=(limb.x*limb.x-limb.y*limb.y+d*d)/(2.*d)
	var norm:=pole-axis*pole.dot(axis)
	if norm.length_squared()<.00002:norm=Vector3.BACK-axis*axis.z
	return sh+axis*t+norm.normalized()*sqrt(maxf(0.,limb.x*limb.x-t*t))
static func target(ex:int,t:float,sway:float,form:float,scale_m:float,arm:Vector2,hlen:float,trunk:float,body_width:float,mass:float,readiness:float)->Dictionary:
	var q:=smooth01(0.,1.,clampf(t,0.,1.));var inv:=1./scale_m
	var a:=axes(ex,t);var load:=clampf(mass/65.,0.,1.) if ex==29 else 0.
	var effort:float=(1.-smooth01(.90,1.68,readiness))*(1.-.55*clampf(form,0.,1.))
	var pulse:float=sin(PI*q);var press:=a.z
	var ga:={"tool_kind":ex,"tool_axes":[],"tool_palms":[],"tool_poles":[],"tool_radii":[],"exercise_grip":.83,"exercise_drive":.71+.16*pulse+.10*load}
	var hands:Array=[];var shoulders:Array[Vector3]=[];var knees:Array=[];var ankles:Array=[]
	var upper_ang:=a.x;var fore_ang:=a.y
	if ex in [28,29,30,31]:upper_ang+=effort*.05*pulse;fore_ang-=load*.03*pulse
	var lean:=0.
	if ex in [28,29]:lean=.025+.105*q-.035*load*q
	elif ex in [30,31]:lean=.04+.38*press*(1.-smooth01(.73,1.,t))+.035*press
	elif ex==32:lean=lerpf(.31,.035,q)
	else:lean=.025
	if ex==31:lean+=.27*sin(TAU*q)*(1.-.75*smooth01(.62,1.,t))
	for i in 2:
		var side:=float(-1 if i==0 else 1);var info:=frame(ex,t,sway,form,side);var h:Vector3=info.hand*inv
		var tangent:Vector3=info.tangent
		var flare:=.010+.020*pulse+effort*.008*pulse
		if ex==33:flare=.0045+.001*sin(TAU*t)
		var desired_x:float=lerpf(side*body_width,h.x,.58)+side*flare
		var fx:=clampf((h.x-desired_x)/arm.y,-.32,.32)
		var f:=Vector3(fx,cos(fore_ang)*sqrt(1.-fx*fx),sin(fore_ang)*sqrt(1.-fx*fx))
		var hd:Vector3=(f-tangent*f.dot(tangent)).normalized()
		if hd.length_squared()<.2:hd=Vector3.UP
		# False grip rolls the wrist over the ring during the transition;
		# it never detaches a palm or spins a forearm 180° in a single frame.
		if ex==30:hd=hd.rotated(tangent,side*.11*(1.-smooth01(.54,.91,t)))
		var palm:Vector3=hd.cross(tangent).normalized()
		var wrist:=h-hd*hlen*.52-palm*GRIP*inv
		var elbow:=wrist-f*arm.y;var ux:=clampf((elbow.x-side*body_width)/arm.x,-.52,.52)
		var u:=Vector3(ux,cos(upper_ang)*sqrt(1.-ux*ux),sin(upper_ang)*sqrt(1.-ux*ux))
		var sh:=elbow-u*arm.x
		var pole:=u
		if ex in [30,31]:
			# Pass the chest *ahead* of the handles. Without this lane the
			# sagittal upper arm and forearm point at one another in turnover:
			# the hand can be contacted even though the elbow folds to 170°.
			var gate:=smooth01(.31,.44,t)*(1.-smooth01(.66,.83,t))
			sh.z=lerpf(sh.z,minf(sh.z,wrist.z-.195),gate)
			var nominal:Vector3=(Vector3.UP*cos(fore_ang)+Vector3(sin(float(info.yaw)),0,cos(float(info.yaw)))*sin(fore_ang)).normalized()
			if ex==30:nominal=nominal.rotated(tangent,side*.075*(1.-smooth01(.54,.91,t)))
			hd=nominal;palm=hd.cross(tangent).normalized()
			wrist=h-hd*hlen*.52-palm*GRIP*inv
			for refine in 3:
				var axis:Vector3=(wrist-sh).normalized()
				var lateral:Vector3=(Vector3.RIGHT*side-axis*axis.x*side).normalized()
				var normal:=lateral.cross(axis).normalized()*side
				var phi:=lerpf(1.47,-1.37,smooth01(.30,.82,t))
				pole=lateral*cos(phi)+normal*sin(phi)
				var guide:=elbow_from(sh,wrist,pole,arm)
				var solved:Vector3=(wrist-guide).normalized()
				var projected:Vector3=solved-tangent*solved.dot(tangent)
				var weight:=smooth01(.18,.65,projected.length());projected=projected.normalized()
				var alignment:=nominal.dot(projected)
				var correction:=atan2(tangent.dot(nominal.cross(projected)),alignment)
				correction=.43*tanh(correction/.43)*weight*smooth01(-.16,.60,alignment)
				hd=nominal.rotated(tangent,correction)
				palm=hd.cross(tangent).normalized()
				wrist=h-hd*hlen*.52-palm*GRIP*inv
		shoulders.append(sh)
		hands.append(h);ga.tool_axes.append(hd);ga.tool_palms.append(palm);ga.tool_poles.append(pole);ga.tool_radii.append(GRIP*inv)
	var center:Vector3=(shoulders[0]+shoulders[1])*.5
	var hip:=center-Vector3(0,cos(lean),-sin(lean))*trunk
	var head:=center+Vector3(0,.269,-.036-.035*pulse)
	var arch:=sin(TAU*q) if ex==31 else 0.
	for i in 2:
		var side:=float(-1 if i==0 else 1)
		var thigh_pitch:=.09-.12*q if ex in [28,29] else .02
		var knee_bend:=.24+.15*q if ex in [28,29] else (.36+.22*(1.-q) if ex==32 else .20)
		if ex in [30,31]:thigh_pitch=lerpf(.07,-.19,press)+.38*arch;knee_bend=.23+.38*sin(PI*press)+.25*maxf(0.,arch)
		var knee:=hip+Vector3(side*.095,-.432*cos(thigh_pitch),-.432*sin(thigh_pitch))
		var ankle:=knee+Vector3(side*.009,-.421*cos(knee_bend-thigh_pitch),.421*sin(knee_bend-thigh_pitch))
		knees.append(knee);ankles.append(ankle)
	return {"hip":hip,"shoulder":center,"head":head,"hands":hands,"knees":knees,"ankles":ankles,"pitch":[.13+.14*press,.13+.14*press],"twist":.008*sway*pulse,"gait":ga}
