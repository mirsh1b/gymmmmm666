extends SceneTree
# Probe physical cast heads through full motion, never just the unmoving grip centers.
const Athlete=preload("res://athlete.gd")
const Loads=preload("res://free_weights.gd")
var bad:=0
var checks:=0
var sample_count:=0
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		bad+=1
		if bad<12:push_error(msg)
func _initialize()->void:call_deferred("run")
# Conservative circular envelope of the real 6/8/12-sided head.
func distance_to_head(n:MeshInstance3D,pt:Vector3)->float:
	var p:=n.to_local(pt)
	var mesh:=n.mesh as CylinderMesh
	var d:=Vector2(Vector2(p.x,p.z).length()-mesh.top_radius,absf(p.y)-mesh.height*.5)
	return minf(maxf(d.x,d.y),0.0)+Vector2(maxf(d.x,0.),maxf(d.y,0.)).length()
func run()->void:
	var a:=Athlete.new();root.add_child(a)
	for cm:int in [167,178,195]:
		a.set_height_cm(cm)
		var g:Array=[.2,.2,.2,.2,.2,.2] if cm<185 else [1.4,1.4,1.4,1.4,1.4,1.4]
		for ex in [24,25,26,27]:
			var min_skull:=10.;var min_legs:=10.;var min_pair:=10.;var min_floor:=10.;var min_trunk:=10.
			for kg:float in Loads.DB_LOADS:
				a.walk(1./60.,0,g)
				for w in 24:a.pose(ex,0.,0.,1.,kg,g,0,false,1.,1./60.,ex,1.3)
				var eq=a.hand_equipment
				for f in 45:
					sample_count+=1
					var phase:=float(f)/44.
					a.pose(ex,phase,0.,1.,kg,g,0,false,1.,1./60.,ex,1.3)
					var left:Array=[];var right:Array=[]
					for i in (1 if ex==27 else 2):
						for j in 2:
							var head:MeshInstance3D=eq.db[i].get_node("BellHead%d"%j)
							if i==0:left.append(head)
							else:right.append(head)
							var raw:Dictionary=a.last_pose
							var clear:=distance_to_head(head,a.to_global(raw.head))-.095
							min_skull=minf(min_skull,clear)
							for leg in 2:
								var hip_joint:=Vector3(raw.hip)+Vector3.RIGHT*(float(leg)*2.-1.)*.095
								for t:float in [.18,.43,.70,1.]:
									var mid:=a.to_global(hip_joint.lerp(raw.knees[leg],t))
									var rad:=lerpf(.088,.063,t)*a.stature_scale
									min_legs=minf(min_legs,distance_to_head(head,mid)-rad)
							# Three overlapping core envelopes capture flank breadth as
							# well as the centreline. Use physiological rather than
							# equipment scaling for the underlying soft tissue.
							for t:float in [.18,.47,.72]:
								var center:=Vector3(raw.hip).lerp(raw.shoulder,t)
								for side:float in [-1.,0.,1.]:
									var c:=a.to_global(center+Vector3.RIGHT*side*.060)
									min_trunk=minf(min_trunk,distance_to_head(head,c)-.105*a.stature_scale)
							var bound:AABB=head.global_transform*head.get_aabb()
							min_floor=minf(min_floor,bound.position.y)
					for l in left:
						for r in right:
							# Exact separation along world X: a positive gap guarantees the
							# true heads are disjoint, without treating them as spheres.
							var lhs:AABB=l.global_transform*l.get_aabb();var rhs:AABB=r.global_transform*r.get_aabb()
							var gap:=maxf(lhs.position.x-rhs.end.x,rhs.position.x-lhs.end.x)
							min_pair=minf(min_pair,gap)
			print("CLEAR ex=",ex," cm=",cm," skull/legs/trunk/ground/pair=",min_skull,"/",min_legs,"/",min_trunk,"/",min_floor,"/",min_pair)
			ck(min_skull>=0.,"Bell passed into skull")
			ck(min_legs>=0. and min_trunk>=0.,"Bell into leg or centre of core")
			ck(min_floor>=0.,"Bell through the floor")
			ck(min_pair>=0.,"Two bells occupy the same space along the press/row/raise")
	a.free();print("DUMBBELL_clearance ",sample_count," physical poses, ",checks," checks, ",bad," failures");quit(1 if bad else 0)
