extends Node
@onready var root:Window=get_tree().root
func quit(code:int):get_tree().quit(code)
## Isolated test of the actual slot → station UI → input → exit route.
## Never calls Athlete.pose or sets an exercise's phase/outcome. Same entry and
## exit code in both modes. Headless results cannot pass the visual review.
const Game = preload("res://game.gd")
const Slots = preload("res://save_slots.gd")
const L = preload("res://station_layout.gd")
const B = preload("res://training_balance.gd")
const DT := 1.0 / 60.0
var expect_morphs:=int(OS.get_environment("CZ_EXPECT_MORPHS"))
var body
var native_driver:=""
var native_surface_sha:=""
var grip_requested:=int(OS.get_environment("DVOR_GRIP"))
var g
var cz
var skin: MeshInstance3D
var skel: Skeleton3D
var app
var control_taps:=0
var tick := 0
var keys := {}
var lastpoints := PackedVector3Array()
var lastrot: Array[Quaternion] = []
var frames := []
var held: Dictionary = {}
var trace_file:FileAccess
var metrics := {}
var out := OS.get_environment("DVOR_CASE_OUT")
var cm := int(OS.get_environment("DVOR_CM"))
var kg := int(OS.get_environment("DVOR_KG"))
var ex := int(OS.get_environment("DVOR_EX"))
var capture := OS.get_environment("DVOR_CAPTURE") == "1"
var world_step:=OS.get_environment("DVOR_WORLD_STEP")=="1"
var phase := "approach"
var surface_probe
var ring_fixture: Node3D
var ring_frames:=0
var bad_count:=0
var peak_anchor:=0.
var peak_active_len:=0.
var gear_by_phase:={}
var shot := 0
var invalid := false
var cam: Camera3D
func _ready(): call_deferred("go")
func key(k: Key, on: bool):
 if keys.get(k,false)==on: return
 keys[k]=on
 var ev:=InputEventKey.new();ev.keycode=k;ev.physical_keycode=k;ev.pressed=on
 Input.parse_input_event(ev);Input.flush_buffered_events()
func stop(reason: String):
 invalid=true;push_error(reason);quit(2)
func go():
 if not OS.get_user_data_dir().contains("dvor-motion-qa") or out.is_empty() or not ex in range(34) or not cm in range(167,196) or not kg in [50,100,130,160]:stop("unsafe test arguments or real profile");return
 if OS.get_environment("DVOR_REV").length()!=40:stop("missing verified checkout revision");return
 native_driver=RenderingServer.get_current_rendering_driver_name()
 if capture and (OS.get_name()!="Windows" or DisplayServer.get_name()=="headless" or RenderingServer.get_rendering_device()==null or RenderingServer.get_current_rendering_method()!="forward_plus" or native_driver!="d3d12"):stop("Genuine Windows D3D12 Forward+ native device required");return
 DirAccess.make_dir_recursive_absolute(out);seed(42872)
 app=Node.new();var folder:="user://case_%d_%d"%[OS.get_process_id(),Time.get_ticks_usec()];var slots=Slots.new(folder,folder+"/unused.json")
 var growth:=[];growth.resize(6);growth.fill((kg-50.)/50.)
 var fixture:={"nickname":"Кинематика","height_cm":cm,"growth":growth,"physique":{"fat":12.,"tone":2},"version":11,"yard_population":1,"strength":[160,160,160,160,160,160],"endurance":[120,120,120,120,120,120],"explosive_power":140.,"grip_strength":290.,"grip_endurance":180.}
 if slots.write_slot(0,fixture)!=OK:stop("fixture slot write failed");return
 root.add_child(app);g=Game.new();g.save_store=slots;g.slot_index=0;app.add_child(g);await get_tree().process_frame
 if not is_instance_valid(g) or not g.session_ready:stop("slot failed to load");return
 g.set_process(false);g.set_physics_process(false)
 body=g.athlete.anatomical_model;cz=body.cz_playable
 # No second actor graft: inspect the actual retained model that the game loaded and posed.
 if not cz or not cz.ready_for_live or body.body.layers!=0:stop("Integrated player skin absent or superseded");return
 if not cz or not cz.ready_for_live or g.athlete.anatomical_model.rig.get_bone_count()!=44:stop("chosen CZ is not the active player");return
 skin=cz.skin_surface;skel=skin.get_node(skin.skeleton)
 var packed_surface:Array=skin.mesh.get("_surfaces");var hs:=HashingContext.new();hs.start(HashingContext.HASH_SHA256)
 for nm in ["vertex_data","attribute_data","skin_data","index_data","blend_shapes"]:hs.update(packed_surface[0][nm])
 native_surface_sha=hs.finish().hex_encode()
 if OS.get_environment("DVOR_SURFACE")!="" and ex>=28:
  var script=load(OS.get_environment("DVOR_SURFACE"))
  if not script or not script.can_instantiate():stop("probe failed to load");return
  surface_probe=script.new()
  if not surface_probe.setup(skin):stop("surface readback: "+surface_probe.err);return
 if not skin.is_visible_in_tree() or skel.get_bone_count()!=int(OS.get_environment("CZ_EXPECT_BONES")) or skin.skin.get_bind_count()!=int(OS.get_environment("CZ_EXPECT_BONES")) or skin.get_blend_shape_count()!=expect_morphs:stop("wrong skin or active palette");return
 if cz.tissue_adapter.enabled!=(expect_morphs==41):stop("Wrong signed native tissue mode");return
 setup_landmarks()
 if g.height_cm!=cm or g.athlete.height_cm!=cm or absf(g.body_mass()-kg)>.001:stop("actual slot does not support requested body; no relabeling");return
 if capture:
  root.mode=Window.MODE_WINDOWED;root.borderless=true;root.unresizable=false
  # The shipping viewport is fixed at 16:9 + keep. This review camera instead
  # requests an 832x560 native client with no letterbox, not a resampled image.
  root.content_scale_mode=Window.CONTENT_SCALE_MODE_DISABLED
  root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_EXPAND
  root.content_scale_factor=1.;root.content_scale_size=Vector2i(832,560)
  root.size=Vector2i(832,560)
  for attempt in 8:
   await get_tree().process_frame;await RenderingServer.frame_post_draw
   var raster:=root.get_texture().get_size()
   var measured:=Vector2i(raster)
   print("CZ_CLIENT_PROBE ",attempt," client=",root.size," native=",measured)
   if measured==Vector2i(832,560):break
   if attempt==7:stop("Could not establish real 832x560 capture: "+str(measured));return
   if measured.x>0 and measured.y>0:root.size+=Vector2i(832,560)-measured
  cam=Camera3D.new();g.add_child(cam);cam.projection=Camera3D.PROJECTION_ORTHOGONAL
 var family:=0
 if ex in [1,14,15,16]:family=1
 elif ex in [5,6,22,23]:family=ex
 elif ex in [24,25,26,27]:family=24
 elif ex>=28:family=28
 var at:=L.FLOOR_POINTS[1] as Vector3
 if family!=1:
  var sid:=-1
  for i in L.TYPES.size():
   if L.TYPES[i]==family and i not in g.all_occupied_stations() and not g.npc_crowd.meet_lane_reserved(i):sid=i;break
  if sid==-1:stop("no accessible station");return
  at=L.center(sid)
  if family==28:ring_fixture=g.yard.specialty.free_bars.get(sid)
 var pos:=at if family==1 else at+Vector3(0,0,.93)
 # Only placement and initial physical stats are fixtures. Movement and scores are not set.
 g.walk_pos=pos;g.athlete.position=pos
 for i in 4:g._physics_process(DT)
 if absf(float(cz.canonical_mass)-kg)>.001:stop("visible CZ does not match loaded mass");return
 if capture:
  var credit:=Label.new();credit.text="Harshit Prajapati / CharacterZone · CC BY 4.0 · adapted · diagnostic";credit.add_theme_font_size_override("font_size",12);credit.position=Vector2(7,6);g.add_child(credit)
  var focal:=at+Vector3(0,1.5,0)
  if family==1:focal=at+Vector3(0,.82,.62)
  if family in [6,23,24]:focal.y=at.y+1.00
  if ex in [2,17,18,19,30,31]:focal.y=at.y+2.25
  # Diagnostic camera only: flag uses the actual left upright at x=-1.22, not the station origin.
  # Keep the lens close, on the yard side; retain real scene occlusion so the footage can fail review.
  var side := OS.get_environment("DVOR_FLAG_REVIEW_CAMERA")
  if ex!=20 or not side in ["1","2"]:stop("Only the two explicit ID20 review angles are supported");return
  focal=at+Vector3(-1.0,1.52,.47)
  cam.size=2.90
  cam.position=focal+Vector3(-2.20 if side=="1" else 2.10,.42,1.04 if side=="1" else .70)
  cam.look_at(focal);cam.make_current()
  g.hud_root.hide()
 var enter:=KEY_F if family==1 else KEY_E
 key(enter,true);phase="mount";await step();key(enter,false)
 for i in 110:await step()
 if not g.mounted or g.station!=family:stop("mount failed: "+str(g.message));return
 if g.exercise!=ex:
  g.refresh_hud()
  if ex in B.FRONT_VARIANTS:g.front_select.item_selected.emit(g.front_select.get_item_index(ex))
  elif ex in B.MUSCLE_UPS:g.muscle_up_select.item_selected.emit(g.muscle_up_select.get_item_index(ex))
  else:
   var button:Button=g.exercise_buttons[ex]
   if not button.visible or button.disabled:stop("no enabled UI control for requested exercise");return
   button.pressed.emit()
  phase="select";for i in 35:await step()
 if g.exercise!=ex:stop("exercise was not selected by the real UI");return
 if ex==0 and grip_requested in [1,2]:
  g.refresh_hud()
  if not g.grip_button.visible or g.grip_button.disabled:stop("no real grip control");return
  for i in 3:
   if g.grip==grip_requested:break
   g.grip_button.pressed.emit();await step()
  if g.grip!=grip_requested:stop("requested grip not selected");return
  phase="settling actual grip"
  for i in 125:await step()
 phase="effort";key(KEY_SPACE,true);await step()
 var lowered:=false;var achieved:=false;var reason:="";var best_hold:=0.;var best_reps:=0;var best_height:=0.
 for i in 480:
  var shift:=false
  if ex in [5,22,32]:
   if g.dip_lowered:lowered=true
   key(KEY_SPACE,lowered)
  elif ex in [7,8]:shift=(g.trick_phase==0 and g.trick_power>=.82) or (g.trick_phase==1 and g.trick_time/g.trick_duration()>=.84)
  elif ex in B.STATICS and ex!=9 and g.height>=.98 and g.form<=.945 and g.control_cooldown<=0. and not bool(keys.get(KEY_SHIFT,false)):shift=true
  elif B.has_transfer(ex) and not g.transitioned and g.transfer_blocker(true).is_empty():shift=true
  elif g.reached_top:key(KEY_SPACE,false)
  if shift and not bool(keys.get(KEY_SHIFT,false)):control_taps+=1
  key(KEY_SHIFT,shift);await step()
  best_hold=maxf(best_hold,g.hold_time);best_reps=maxi(best_reps,g.reps);best_height=maxf(best_height,g.height)
  if best_reps>=1 or best_hold>=2.0:achieved=true;reason=g.message;break
  if g.failed or g.death_time>0.0 or g.slip_time>0.0 or not g.mounted:reason=g.message;break
 var refused:bool=g.failed or g.death_time>0 or g.slip_time>0 or not g.mounted
 if reason.is_empty():reason="timeout: "+str(g.message)
 # Test E on an active hold. Space intentionally remains down until release begins.
 phase="dismount";key(KEY_SHIFT,false);key(KEY_E,true);await step();key(KEY_E,false);key(KEY_SPACE,false)
 for i in 110:await step()
 var report:={"review_camera":OS.get_environment("DVOR_FLAG_REVIEW_CAMERA"),"camera_world":str(cam.global_position) if cam else "", "station_world":str(at),"source_revision":OS.get_environment("DVOR_REV"),"native_morph_count":skin.get_blend_shape_count(),"tissue_enabled":cz.tissue_adapter.enabled,"peak_flex_weight":max_flex,"peak_pump_weight":max_pump,"integrated_model":true,"surface_landmarks":landmark_log,"mode":OS.get_environment("DVOR_LABEL"),"engine":Engine.get_version_info().string,"display":DisplayServer.get_name(),"native_driver":native_driver,"native_surface_sha":native_surface_sha,"actual_grip":g.grip,"gpu":RenderingServer.get_video_adapter_name(),"resource_sha":str(ProjectSettings.get_setting("cz_review/geometry_sha","")),"scope":"actual integrated 100-bind CZ athlete, production #664 solo rules; phase/shape inputs not injected; no final aesthetic approval","method":RenderingServer.get_current_rendering_method(),"cpu_pose_only":not capture,"camera_pngs":shot,"visual_accepted":false,"height_cm":cm,"mass_kg":kg,"exercise":ex,"tick_hz":60,"also_stepped_game_process":world_step,"measured_ticks":tick,"best_height":best_height,"actual_reps":best_reps,"hold_seconds":best_hold,"goal_reached":achieved,"actual_shift_taps":control_taps,"actual_failure":refused,"outcome":reason,"walk_control_restored":not g.mounted and not g.dismounting,"driver_bones":44,"skin_bones":skin.skin.get_bind_count(),"hand_surface":surface_probe.result() if surface_probe else {},"ring_phase_stats":gear_by_phase,"ring_observed_ticks":ring_frames,"ring_bad_visible_counts":bad_count,"ring_anchor_error_peak_m":peak_anchor,"ring_strap_length_error_peak_m":peak_active_len,"physics_trace":frames,"joint_delta_peak_by_phase":metrics}
 var f:=FileAccess.open(out.path_join("case.json"),FileAccess.WRITE)
 if not f:stop("cannot save receipt");return
 f.store_string(JSON.stringify(report));f.close();print("LIVE CASE ",ex," ",cm,"/",kg," ",tick," ticks; reached=",achieved," refused=",refused," exit=",report.walk_control_restored)
 var code:=0 if (achieved or refused) and report.walk_control_restored and not invalid else 2
 app.queue_free();await get_tree().process_frame;quit(code)
func step():
 g._physics_process(DT)
 if world_step:g._process(DT)
 body.finish_pose_frame();body.wait_tissue()
 tick+=1
 if capture and tick%6==0:
  if not trace_file:trace_file=FileAccess.open(out.path_join("cz-live-transforms.jsonl"),FileAccess.WRITE)
  var transforms:=[]
  for i in skin.skin.get_bind_count():
   var si:int=skin.skin.get_bind_bone(i)
   var tr:=skel.get_bone_global_pose(si)*skin.skin.get_bind_pose(i)
   var b:=tr.basis
   transforms.append([si,b.x.x,b.y.x,b.z.x,tr.origin.x,b.x.y,b.y.y,b.z.y,tr.origin.y,b.x.z,b.y.z,b.z.z,tr.origin.z])
  var ms:=[]
  for i in skin.get_blend_shape_count():ms.append(skin.get_blend_shape_value(i))
  trace_file.store_line(JSON.stringify([tick,phase,float(g.height),ms,transforms]));trace_file.flush()
 if is_instance_valid(ring_fixture):sample_rings()
 var pts:=PackedVector3Array();var rots:Array[Quaternion]=[];var peak:=0.;var ang:=0.;var joint:=-1;var aj:=-1
 # These are actual visible palette joints in world coordinates, not skin-surface collision claims.
 for i in 44:
  var tr:Transform3D=skel.global_transform*skel.get_bone_global_pose(i)
  var q:=tr.basis.orthonormalized().get_rotation_quaternion();pts.append(tr.origin);rots.append(q)
  if not tr.is_finite():stop("Non-finite control "+str(i)+" tick="+str(tick));return
  if lastpoints.size()==44:
   var d:=tr.origin.distance_to(lastpoints[i]);var a:=rad_to_deg(q.angle_to(lastrot[i]))
   if d>peak:peak=d;joint=i
   if a>ang:ang=a;aj=i
 if not metrics.has(phase):metrics[phase]={"peak_m":0.,"peak_deg":0.}
 if peak>float(metrics[phase].peak_m):metrics[phase].peak_m=peak;metrics[phase].distance_tick=tick;metrics[phase].distance_joint=joint
 if ang>float(metrics[phase].peak_deg):metrics[phase].peak_deg=ang;metrics[phase].rotation_tick=tick;metrics[phase].rotation_joint=aj
 lastpoints=pts;lastrot=rots
 frames.append([tick,phase,float(g.mount_blend),float(g.height),int(g.reps),float(g.hold_time),peak,joint,ang,aj])
 if capture and tick%3==0:
  await get_tree().process_frame;await RenderingServer.frame_post_draw
  track_native_landmarks()
  var im:=root.get_texture().get_image()
  if im==null:stop("Null native raster tick "+str(tick));return
  if im.get_size()!=Vector2i(832,560) or im.get_used_rect().size.x<32:stop("Wrong native raster tick=%s size=%s used=%s"%[tick,im.get_size(),im.get_used_rect()]);return
  var write_error:=im.save_png(out.path_join("frame-%05d.png"%shot))
  if write_error!=OK:stop("Cannot save native PNG tick=%s error=%s"%[tick,error_string(write_error)]);return
  shot+=1

func sample_rings():
 var ring_count:=0;var strap_count:=0;var error:=0.;var length_error:=0.
 # Count actual visible meshes, including the idle pair and live hands; never infer visibility from mounted.
 for n in ring_fixture.get_children():
  if n is MeshInstance3D and n.is_visible_in_tree():
   if n.mesh is TorusMesh:ring_count+=1
   elif n.mesh is CylinderMesh:strap_count+=1
 var held_gear=g.athlete.hand_equipment
 if is_instance_valid(held_gear):
  if surface_probe and phase=="effort" and tick%6==0:surface_probe.sample(held_gear.ring,tick)
  for n in held_gear.ring:
   if n.is_visible_in_tree():ring_count+=1
  for i in held_gear.straps.size():
   var strap:MeshInstance3D=held_gear.straps[i]
   if not strap.is_visible_in_tree():continue
   strap_count+=1
   var top:=strap.to_global(Vector3.UP*.5);var bottom:=strap.to_global(Vector3.DOWN*.5)
   var expected:=ring_fixture.to_global(Vector3(-.39 if i==0 else .39,3.54,0))
   error=maxf(error,expected.distance_to(top))
   length_error=maxf(length_error,absf(top.distance_to(bottom)-Vector2(.39-.265,3.54-2.50-.1075).length()))
 var bad:=int(ring_count!=2 or strap_count!=2)
 if not gear_by_phase.has(phase):gear_by_phase[phase]={"ticks":0,"bad":0,"peak_anchor_m":0.,"peak_length_m":0.}
 var rec:Dictionary=gear_by_phase[phase];rec.ticks+=1;rec.bad+=bad;rec.peak_anchor_m=maxf(rec.peak_anchor_m,error);rec.peak_length_m=maxf(rec.peak_length_m,length_error)
 ring_frames+=1;bad_count+=bad;peak_anchor=maxf(error,peak_anchor);peak_active_len=maxf(length_error,peak_active_len)

var landmark_data:Array=[]
var landmark_log:Array=[]
var max_flex:=0.
var max_pump:=0.
func setup_landmarks()->void:
 var arr=skin.mesh.surface_get_arrays(0)
 var vs:PackedVector3Array=arr[Mesh.ARRAY_VERTEX];var js:PackedInt32Array=arr[Mesh.ARRAY_BONES];var ws:PackedFloat32Array=arr[Mesh.ARRAY_WEIGHTS]
 var shapes:Array=skin.mesh.surface_get_blend_shape_arrays(0)
 for target in [Vector3(0,1.59,-.085),Vector3(0,1.33,-.105),Vector3(-.32,1.28,-.09),Vector3(.32,1.28,-.09),Vector3(-.51,1.0,-.29),Vector3(.51,1.0,-.29),Vector3(0,.92,-.10)]:
  var id:=0;var best:=INF
  for i in vs.size():
   var dist:=vs[i].distance_squared_to(target)
   if dist<best:best=dist;id=i
  var delta:=PackedVector3Array()
  for a in shapes:delta.append(a[Mesh.ARRAY_VERTEX][id]-vs[id])
  landmark_data.append([id,vs[id],delta,js.slice(id*4,id*4+4),ws.slice(id*4,id*4+4)])
func track_native_landmarks()->void:
 var weights:=PackedFloat32Array()
 for j in skin.get_blend_shape_count():
  var v:float=skin.get_blend_shape_value(j);weights.append(v)
  if j>=9 and j<25:max_flex=maxf(max_flex,v)
  if j>=25:max_pump=maxf(max_pump,v)
 var row:Array=[tick,phase]
 for item in landmark_data:
  var pos:Vector3=item[1];var d:PackedVector3Array=item[2]
  for i in weights.size():pos+=weights[i]*d[i]
  var po:=Vector3.ZERO
  for i in 4:
   var bind:int=item[3][i];var wt:float=item[4][i]
   if wt>0.:po+=wt*(skel.get_bone_global_pose(skin.skin.get_bind_bone(bind))*skin.skin.get_bind_pose(bind)*pos)
  var world:=skin.global_transform*po;var uv:=cam.unproject_position(world)
  row.append([uv.x,uv.y,cam.is_position_behind(world)])
 landmark_log.append(row)
