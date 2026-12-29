extends SceneTree
const Art=preload("res://stock_iron_mesh.gd")
const Bar=preload("res://plate_load.gd")
var evaluated:=0
var severe:=0
var bore_hits:=0
func face_height(rho:float,outer:float,w:float,web:float,bumper:bool)->float:
	var x:=[.025,.025*1.27,.025*1.46,outer*(.82 if bumper else .76),outer*(.89 if bumper else .84),outer*(.96 if bumper else .94),outer]
	var y:=[.5,.5,.5*web,.5*web,.5,.5,.39 if bumper else .365]
	if rho<x[0]:return -1.0
	for i in range(1,x.size()):
		if rho<=x[i]:
			return lerpf(y[i-1],y[i],inverse_lerp(x[i-1],x[i],rho))*w
	return -1.0
func bend(row:String,kg:float,r:float,w:float,sign_face:int=1,pendant:bool=false,web:float=.76,bumper:bool=false)->void:
	var node:=MeshInstance3D.new();root.add_child(node)
	Art.plate(node,r,w,kg,Color.WHITE,pendant,web,bumper)
	var stamp:MeshInstance3D=node.get_node("CastMark%d" % sign_face)
	var coords:PackedVector3Array=stamp.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var floor_r:=10.0;var min_gap:=10.0;var max_r:=0.;var inner:=0;var buried:=0
	for p in coords:
		var v:=stamp.transform*p
		var rho:=Vector2(v.x,v.z).length();var alpha:=fposmod(atan2(v.z,v.x),TAU/48.)-PI/48.
		var polar:=rho*cos(alpha)/cos(PI/48.)
		floor_r=minf(polar,floor_r);max_r=maxf(polar,max_r)
		var h:=face_height(polar,r,w,web,bumper)
		if polar<.025:inner+=1
		elif h>=0.0:
			var gap:=sign_face*v.y-h;min_gap=minf(min_gap,gap)
			if gap<-.0002:buried+=1
	evaluated+=1
	if buried:severe+=1
	if inner:bore_hits+=1
	print("%s %s kg actual glyph verts %d radial %.1f..%.1f mm, deepest relative to face %.2f mm, bore-cross %d and buried %d" %[row,kg,coords.size(),1000*floor_r,1000*max_r,1000*min_gap,inner,buried]);node.free()
func _initialize()->void:call_deferred("go")
const Yard=preload("res://yard.gd")
const Layout=preload("res://station_layout.gd")
const Scott=preload("res://world/scott_implement.gd")
func go()->void:
	for side in [-1,1]:
		for j in Bar.VALUES.size():bend("BENCH",Bar.VALUES[j],Bar.RADII[j],Bar.WIDTHS[j],side)
		for i in 5:
			var kg:float=[1.25,2.5,5.,10.,15.][i];var rad:float=Scott.RADII[i];bend("SCOTT",kg,rad,.020+.0016*kg,side,false,Scott.FACE_DEPTH[i],kg>=10.)
		for i in 6:
			bend("BELT",[25.,20.,15.,10.,5.,2.5][i],[.175,.16,.145,.13,.10,.075][i],[.055,.048,.043,.034,.025,.018][i],side,true)
	var y:=Yard.new();root.add_child(y);y.set_process(false)
	var rails:Array[AABB]=[]
	for q in y.get_children():
		if q is MeshInstance3D and q.mesh is BoxMesh and q.mesh.size.is_equal_approx(Vector3(.08,.08,1.84)):
			rails.append(q.global_transform*q.get_aabb())
	var contacts:=0;var floating:=0;var penetration:=0
	if rails.size()!=12:
		push_error("Expected twelve physical shelf rails across six tiers, got "+str(rails.size()));quit(1);return
	for i in 18:
		for tier in ["RackBell","RackMate"]:
			var bell=y.find_child(tier+str(i),true,false)
			if not bell:push_error("Missing "+tier+str(i));quit(1);return
			for head in bell.get_children():
				if not head.has_meta("casting_kg") or not head is MeshInstance3D:continue
				var n:=0
				for r in rails:
					for vv in head.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
						var v:Vector3=head.global_transform*vv
						if v.x<r.position.x-.00001 or v.x>r.end.x+.00001 or v.z<r.position.z-.00001 or v.z>r.end.z+.00001:continue
						# A lower-tier head below the higher rail is not IN the solid.
						# Test actual world vertices against every shelf rail volume.
						if v.y>r.position.y+.0005 and v.y<r.end.y-.0005:penetration+=1
						if absf(v.y-r.end.y)<.0005:n+=1
				if not n:floating+=1
				else:contacts+=1
	print("CASES ",evaluated," buried ",severe," bore crossed ",bore_hits,"; rack supported heads ",contacts," flying ",floating," penetrations ",penetration)
	y.queue_free();await process_frame
	quit(1 if severe or bore_hits or floating or penetration or contacts!=72 else 0)
