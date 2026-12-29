extends SceneTree
# QA-only: the same six real Yard supports; optionally capture matched original
# game frames by changing only their UV mesh, after opening a real saved career.
const Yard=preload("res://yard.gd")
const Slots=preload("res://save_slots.gd")
const Layout=preload("res://station_layout.gd")
const Art=preload("res://world/lifting_room_art.gd")
var checks:=0
var bad:=0
var baseline:=false
var out:=""
func ck(b:bool,m:String)->void:
	checks+=1
	if not b:
		bad+=1
		if bad<=16:push_error(m)
func _initialize()->void:call_deferred("go")
func anisotropy(a:Vector3,b:Vector3,c:Vector3,u:Vector2,v:Vector2,w:Vector2)->float:
	var e:=b-a;var f:=c-a;var d:=e.length();var x:=f.dot(e/d);var y:=(f-e*x/d).length()
	var j0:=(v-u)/d;var j1:=(w-u-j0*x)/y
	var det:=absf(j0.cross(j1))
	var sum:=j0.length_squared()+j1.length_squared()
	# s_max/s_min = s_max^2 / abs(det); stable even for degenerate UVs.
	return INF if det<1e-12 else .5*(sum+sqrt(maxf(0.,sum*sum-4.*det*det)))/det
func tangent(a:PackedFloat32Array,i:int)->Vector3:
	return Vector3(a[i*4],a[i*4+1],a[i*4+2])
func mesh_contract(n:MeshInstance3D)->void:
	var size:Vector3=n.get_meta("support_envelope_metres")
	var ref:=legacy_mesh(size)
	var m:=n.mesh as ArrayMesh
	ck(m.get_surface_count()==1 and m.get_aabb().is_equal_approx(ref.get_aabb()) and m.get_aabb().size.is_equal_approx(size),"Original support envelope and one draw")
	ck(n.material_override==Art.material(0) and n.get_child_count()==0,"Exact live upholstery material; no new collider, child or overlay")
	var a:=m.surface_get_arrays(0);var r:=ref.surface_get_arrays(0)
	var pos:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var norm:PackedVector3Array=a[Mesh.ARRAY_NORMAL];var uv:PackedVector2Array=a[Mesh.ARRAY_TEX_UV]
	var ii:PackedInt32Array=a[Mesh.ARRAY_INDEX];var t:PackedFloat32Array=a[Mesh.ARRAY_TANGENT]
	var rp:PackedVector3Array=r[Mesh.ARRAY_VERTEX];var rn:PackedVector3Array=r[Mesh.ARRAY_NORMAL];var ru:PackedVector2Array=r[Mesh.ARRAY_TEX_UV];var ri:PackedInt32Array=r[Mesh.ARRAY_INDEX]
	ck(ii.size()==1728 and ii.size()==ri.size(),"576 triangles, same topology")
	ck(pos.size()<=370 and pos.size()>=rp.size(),"Bounded redundant seam vertices, no subdividing")
	for i in ii.size():
		ck(pos[ii[i]]==rp[ri[i]] and norm[ii[i]]==rn[ri[i]],"Original triangle vertex and normal in exact original order")
	var old_max:=0.;var new_max:=0.;var old_over:=0;var new_over:=0
	for i in range(0,ii.size(),3):
		var p:=ii[i];var q:=ii[i+1];var v:=ii[i+2];var op:=ri[i];var oq:=ri[i+1];var ov:=ri[i+2]
		var old:=anisotropy(rp[op],rp[oq],rp[ov],ru[op],ru[oq],ru[ov]);var ratio:=anisotropy(pos[p],pos[q],pos[v],uv[p],uv[q],uv[v])
		old_max=maxf(old_max,old);new_max=maxf(new_max,ratio)
		if old>2.:old_over+=1
		if ratio>2.:new_over+=1
		ck(is_finite(ratio),"Finite area UV map for each exact original triangle")
		if not baseline:ck(ratio<2.003,"Bounded grain anisotropy")
	var cap:Dictionary={};var seam:Dictionary={}
	for i in pos.size():
		var tv:=tangent(t,i)
		ck(tv.is_finite() and absf(tv.length()-1.)<.0002 and absf(tv.dot(norm[i]))<.0002 and absf(absf(t[i*4+3])-1.)<.0002,"Finite orthonormal tangent frame")
		if norm[i].y>.99999 and is_equal_approx(pos[i].y,size.y*.5):
			ck(uv[i].is_equal_approx(Vector2(pos[i].x,pos[i].z)),"Original top-cap UV and grain scale")
			ck(not cap.has(pos[i]),"No split vertex/tangent seam across top cap")
			cap[pos[i]]=i
		# UV wrap only lives at the +X, +Z straight tangent of the lower side.
		if is_zero_approx(uv[i].x) or is_equal_approx(uv[i].x*4.,roundf(uv[i].x*4.)):
			var k:=[pos[i],norm[i],uv[i].y]
			if not seam.has(k):seam[k]=[]
			seam[k].append(i)
	ck(cap.size()==33,"32 rim points and one top center")
	var wraps:=0;var max_seam:=0.
	for k in seam:
		var indexes:Array=seam[k]
		if indexes.size()!=2:continue
		var sa:int=indexes[0];var sb:int=indexes[1]
		var gap:=absf(uv[sa].x-uv[sb].x)*4.
		if gap<1.:continue
		wraps+=1
		var angle:=rad_to_deg(tangent(t,sa).angle_to(tangent(t,sb)));max_seam=maxf(max_seam,angle)
		if not baseline:
			ck(absf(gap-roundf(gap))<.00002,"Repeat phase aligns both closure endpoints")
			ck(angle<.005 and t[sa*4+3]==t[sb*4+3],"Analytic side-wrap tangent and handedness identical")
	if not baseline:
		ck(wraps==5,"Exactly five phase-matched side wrap rows below existing piping")
		ck(old_max>100. and new_max<2.003 and old_over>=160 and new_over<=28,"Measured correction of inherited UV chart defect")
	else:
		ck(new_max>100.,"Negative-control renderer/source still exhibits inherited distortion")
	print("PAD_UV size=",size," triangles=",ii.size()/3," vertices_old/new=",rp.size(),"/",pos.size()," anisotropy_old/new=",old_max,"/",new_max," >2_old/new=",old_over,"/",new_over," wrap_rows=",wraps," max_wrap_tangent_deg=",max_seam)
func pads(y:Node3D)->Array[MeshInstance3D]:
	var result:Array[MeshInstance3D]=[]
	for n in y.get_children():
		if n is MeshInstance3D and n.has_meta("support_envelope_metres"):result.append(n)
	return result
func pad_contract(y:Node3D)->Array[MeshInstance3D]:
	var result:=pads(y)
	var expect:Array=[]
	for id in [2,5,8,17]:expect.append([Layout.center(id)+Vector3(0,.46,.15),Vector3(.36,.12,1.58),0.])
	expect.append([Layout.center(16)+Vector3(0,.42,.39),Vector3(.52,.08,.42),0.])
	expect.append([Layout.center(16)+Vector3(0,.851,-.215),Vector3(.64,.082,.402),-atan2(.23,.33)])
	ck(result.size()==6,"Six current live support pads")
	for n in result:
		var match_index:=-1
		for i in expect.size():
			if n.position.is_equal_approx(expect[i][0]) and n.get_meta("support_envelope_metres")==expect[i][1] and is_equal_approx(n.rotation.x,expect[i][2]):
				match_index=i;break
		ck(match_index>=0,"Exact existing pad station, center, size, rotation")
		if match_index>=0:expect.remove_at(match_index)
		mesh_contract(n)
	ck(expect.is_empty(),"No missing station support")
	return result
func key(code:Key,unicode_value:=0)->void:
	for down in [true,false]:
		var e:=InputEventKey.new();e.pressed=down;e.keycode=code;e.physical_keycode=code;e.unicode=unicode_value if down else 0
		Input.parse_input_event(e);Input.flush_buffered_events()
func frames(n:int)->void:
	for i in n:await process_frame
func native_game()->void:
	if DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus":
		ck(false,"Native A/B requires genuine Forward+, not headless");return
	var app=load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	var path:="user://pad-proof-%d-%d"%[OS.get_process_id(),Time.get_ticks_usec()]
	app.store=Slots.new(path,path+"/unused.json");root.add_child(app);await frames(4)
	ck(is_instance_valid(app.menu) and app.menu.visible and not app.store.occupied(0),"Unoccupied new career / actual menu")
	key(KEY_1);await frames(2)
	ck(is_instance_valid(app.menu.nickname_dialog) and app.menu.nickname_dialog.visible,"1 opens new athlete dialog")
	if bad:quit(1);return
	app.menu.nickname_input.grab_focus()
	for item in [[KEY_P,112],[KEY_A,97],[KEY_D,100]]:key(item[0],item[1])
	ck(app.menu.nickname_input.text=="pad","Actual typed nickname")
	await frames(2);app.menu.nickname_input.grab_focus();key(KEY_ENTER);await frames(2)
	var deadline:=Time.get_ticks_msec()+90000
	while (not is_instance_valid(app.game) or not app.game.session_ready) and Time.get_ticks_msec()<deadline:await process_frame
	ck(is_instance_valid(app.game) and app.game.session_ready and app.store.occupied(0),"Real saved solo career")
	if bad:quit(1);return
	var g=app.game;var y=g.yard;var p=y.park
	var crowd_deadline:=Time.get_ticks_msec()+60000
	while g.npc_crowd.actors.size()<30 and Time.get_ticks_msec()<crowd_deadline:await process_frame
	ck(g.nickname=="pad" and p.render_batches.size()>100 and g.npc_crowd.actors.size()==30,"Actual live Game and 30 residents")
	var actual:=pad_contract(y)
	if bad:quit(1);return
	var originals:Array[Mesh]=[]
	for n in actual:originals.append(n.mesh)
	y.weather.set_quality(2);y.weather.set_weather(0);y.weather.set_time_mode(2);y.sync_time_visuals();p.set_visuals(2,0)
	app.process_mode=Node.PROCESS_MODE_DISABLED
	DirAccess.make_dir_recursive_absolute(out)
	root.mode=Window.MODE_WINDOWED;root.min_size=Vector2i.ZERO;root.size=Vector2i(1280,720)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED);Engine.max_fps=0
	await frames(4)
	print("PAD_NATIVE OS=",OS.get_name()," backend=",RenderingServer.get_current_rendering_method()," driver=",RenderingServer.get_current_rendering_driver_name()," adapter=",RenderingServer.get_video_adapter_name()," viewport=",root.size)
	# Exact real Game camera transforms/light are held across both captures. The
	# legacy mesh reproduces the baseline source literally, not a reconstruction.
	for view in [["bench",Layout.center(5)+Vector3(0,.46,.15),Vector3(.84,.68,1.04)],["scott",Layout.center(16)+Vector3(0,.851,-.215),Vector3(.62,.54,.42)],["seat",Layout.center(16)+Vector3(0,.42,.39),Vector3(-.57,.43,.50)]]:
		y.camera.global_position=view[1]+view[2];y.camera.look_at(view[1]);y.camera.current=true;y.camera.fov=52.
		for label in ["before","after"]:
			for i in actual.size():
				actual[i].mesh=legacy_mesh(actual[i].get_meta("support_envelope_metres")) if label=="before" else originals[i]
			for i in 10:
				await process_frame;await RenderingServer.frame_post_draw
			var times:Array[float]=[];var draws:Array[int]=[];var prim:Array[int]=[]
			for i in 12:
				var now:=Time.get_ticks_usec();await process_frame;await RenderingServer.frame_post_draw
				times.append((Time.get_ticks_usec()-now)/1000.);draws.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)));prim.append(int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
			times.sort();draws.sort();prim.sort()
			var im:Image=root.get_texture().get_image();var file:=out.path_join(str(view[0])+"-"+label+".png")
			ck(im!=null and not im.is_empty() and im.save_png(file)==OK and im.get_width()>=940 and im.get_height()>=530,"Actual unscaled original Game viewport")
			print("PAD_FRAME view=",view[0]," side=",label," camera=",y.camera.global_transform," size=",im.get_size()," p50_ms=",times[6]," p95_ms=",times[11]," draw_calls=",draws[6]," primitives=",prim[6])
	app.queue_free();await frames(3)
func go()->void:
	for a in OS.get_cmdline_user_args():
		if a=="--baseline":baseline=true
		if a.begins_with("--png="):out=a.trim_prefix("--png=")
	seed(270612)
	if not out.is_empty():await native_game()
	else:
		var y:=Yard.new();root.add_child(y);await process_frame
		pad_contract(y)
		y.free();await process_frame
	print("PAD_UV_END checks=",checks," errors=",bad)
	quit(1 if bad else 0)
# Independent negative fixture: exact d42b207 hall_pad.gd before this change,
# only the function/cache names are changed to avoid the production dependency.
static var _legacy_cache:Dictionary={}
static func legacy_mesh(size:Vector3)->ArrayMesh:
	if _legacy_cache.has(size):return _legacy_cache[size]
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hx:=size.x*.5;var hz:=size.z*.5;var hy:=size.y*.5
	var corner:=minf(.046,minf(hx,hz)*.27)
	var bands:Array=[[.80,-1.,-.7],[.98,-.78,-.2],[1.,-.52,0.],[.994,.16,.0],[.969,.20,.0],[1.,.26,.08],[.975,.67,.40],[.89,.94,.76],[.81,1.,1.]]
	var rings:Array=[];var norms:Array=[]
	for band in bands:
		var pts:Array[Vector3]=[];var ns:Array[Vector3]=[]
		var r:float=corner*band[0];var yy:float=hy*band[1]
		for k in 4:
			var xx:float=1. if k in [0,3] else -1.;var zz:float=1. if k<2 else -1.
			for j in 8:
				var a:float=PI*.5*(k+float(j)/7.);var n:=Vector3(cos(a),0,sin(a))
				pts.append(Vector3(xx*(hx-corner)+n.x*r,yy,zz*(hz-corner)+n.z*r))
				ns.append(n.lerp(Vector3.UP if band[2]>=0. else Vector3.DOWN,absf(float(band[2]))).normalized())
		rings.append(pts);norms.append(ns)
	for j in range(rings.size()-1):
		for k in 32:
			var q:=(k+1)%32
			_legacy_tri(st,[rings[j][k],rings[j][q],rings[j+1][q]],[norms[j][k],norms[j][q],norms[j+1][q]])
			_legacy_tri(st,[rings[j][k],rings[j+1][q],rings[j+1][k]],[norms[j][k],norms[j+1][q],norms[j+1][k]])
	for k in 32:
		var q:=(k+1)%32
		_legacy_tri(st,[Vector3.UP*hy,rings[-1][k],rings[-1][q]],[Vector3.UP,Vector3.UP,Vector3.UP])
		_legacy_tri(st,[Vector3.DOWN*hy,rings[0][q],rings[0][k]],[Vector3.DOWN,Vector3.DOWN,Vector3.DOWN])
	st.index();st.generate_tangents()
	var m:=st.commit();_legacy_cache[size]=m;return m
static func _legacy_tri(st:SurfaceTool,p:Array,n:Array)->void:
	var face:Vector3=(p[2]-p[0]).cross(p[1]-p[0])
	var order:=[0,1,2] if face.dot(n[0]+n[1]+n[2])>=0. else [0,2,1]
	for i in order:
		var pos:Vector3=p[i];var no:Vector3=n[i]
		var uv:=Vector2(pos.x,pos.z) if absf(no.y)>.59 else (Vector2(pos.z,pos.y) if absf(no.x)>absf(no.z) else Vector2(pos.x,pos.y))
		st.set_uv(uv);st.set_normal(no);st.add_vertex(pos)
