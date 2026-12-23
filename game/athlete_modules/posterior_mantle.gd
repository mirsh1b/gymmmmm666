extends RefCounted
## Latissimus originates low by the thoracolumbar sheet and wraps laterally
## under the posterior axilla. This is the actual bound body; no shoulder
## sphere, second mesh or redraw of the rib-cage front. Spine/waist stay put.
static func bell(v:float,c:float,w:float)->float:
	var x:=(v-c)/w;return exp(-x*x)
static func band(v:float,a:float,b:float,c:float,d:float)->float:
	return smoothstep(a,b,v)*(1.-smoothstep(c,d,v))
static func surface(p:Vector3,back:float,torso:float)->Vector3:
	var z:=p.z;var y:=p.y;var x:=absf(p.x)
	if torso<.001 or back<.10 or z<-.054 or x>.225 or y<.999 or y>1.507:return Vector3.ZERO
	var mature:=pow(clampf((back-.10)/1.50,0.,1.),.86)
	var rear:=smoothstep(-.012,.071,z);var flank:=smoothstep(.068,.144,x)*(1.-smoothstep(.188,.225,x))
	var region:=torso*mature*band(y,.999,1.070,1.440,1.507)
	var t:=smoothstep(1.049,1.328,y)
	var seam_x:=.054+.102*t
	var fan:=bell(x,seam_x,.048+.018*t)*band(y,1.018,1.117,1.341,1.410)
	var ax:=bell(y,1.284,.104)
	# Outward sweep follows the costal arc, broadest below the armpit.
	var widen:=flank*ax*smoothstep(-.054,-.001,z)*(1.-smoothstep(1.344,1.410,y))
	var x_shift:=.031*widen+.015*fan*flank*rear
	var lat:=.021*fan*(.42+.58*flank)
	var lumbar:=bell(x,.039+.12*(y-1.10),.027)*bell(y,1.139,.122)
	var spinal:=bell(x,.012,.017)*bell(y,1.285,.122)
	# Infraspinatus and teres lie below the scapular spine; the lower edge
	# wraps toward the arm but stops before its posterior deltoid.
	var scap:=bell(y,1.330+.25*x,.033)*bell(x,.090,.061)
	var teres:=bell(y,1.292+.37*x,.022)*bell(x,.128,.045)
	var seam:=bell(y,1.305+.28*x,.012)*bell(x,.118,.049)
	var trap:=bell(x,.013+.60*(y-1.300),.028)*band(y,1.265,1.319,1.403,1.472)
	var lower_edge:=bell(x,.080+.43*(y-1.150),.015)*bell(y,1.241,.077)
	var z_shift:=rear*(lat+.010*lumbar+.0025*spinal+.0095*scap+.010*teres-.0045*seam+.007*trap-.005*lower_edge)
	# The sidewall under the humerus is a *sliding space*, not the part
	# of the lat that can project into the upper arm at the bottom of a dip.
	# Redirect hypertrophic volume behind this crease; do not move the grip.
	var underarm:=smoothstep(1.217,1.263,y)*(1.-smoothstep(1.366,1.424,y))
	var behind:=smoothstep(.017,.068,z)
	x_shift*=1.-underarm*(1.-behind)
	var crease:=bell(x,.125,.044)*bell(y,1.315,.050)*bell(z,.000,.038)
	x_shift-=.018*crease*smoothstep(.71,1.,mature)
	# Preserve the width below the contact patch. The lat descends its
	# lateral costal origin instead of bulging inside the humeral fossa.
	var wing:=flank*smoothstep(-.046,-.008,z)*bell(y,1.226,.074)*(1.-smoothstep(1.249,1.282,y))
	x_shift+=.023*wing
	z_shift+=.009*fan*rear*band(y,1.096,1.208,1.311,1.37)
	return Vector3(signf(p.x)*x_shift,0.,z_shift)*region
