extends RefCounted
## Low-frequency paired rectus columns and diagonal outer sheath. These live
## in the exported CPU skin mesh, not a painted texture. Finer tendinous
## intersections and the covering adipose layer remain dynamic on the GPU.
static func bell(v:float,c:float,w:float)->float:
	var x:=(v-c)/w;return exp(-x*x)
static func surface(p:Vector3,rect:float,oblique:float)->Vector3:
	var x:=absf(p.x);var y:=p.y
	if x>.16 or y<1.002 or y>1.29 or p.z>.010:return Vector3.ZERO
	var front:=1.-smoothstep(-.085,-.032,p.z)
	var edge:=smoothstep(1.002,1.043,y)*(1.-smoothstep(1.233,1.29,y))*(1.-smoothstep(.137,.16,x))
	var width:=.065+.013*smoothstep(1.145,1.234,y)
	var u:=x/width;var level:=y-.008*u*(1.7-u)-.003*tanh(p.x/.012)
	var rows:=.35*bell(level,1.038,.036)+.8*bell(level,1.094,.030)+bell(level,1.154,.025)+.85*bell(level,1.208,.023)
	var transverse:=bell(level,1.124,.014)+.84*bell(level,1.182,.013)
	var columns:=(.0075*rows*bell(u,.49,.48)-.0027*transverse*bell(u,.51,.48)-.0023*bell(x,0.,.011))*front
	var wraps:=bell(x,.093,.027)*(1.-smoothstep(-.033,.010,p.z))*(.0040*bell(y-.61*(x-.089),1.155,.044)-.0018*bell(y-.61*(x-.089),1.191,.019))
	var r:=smoothstep(.22,1.16,rect);var o:=smoothstep(.22,1.16,oblique)
	return Vector3(signf(p.x)*.17*wraps*o,0.,-(columns*r+wraps*o))*edge
