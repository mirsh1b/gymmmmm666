extends "res://tools/editorial_workbench_input_witness.gd"
## Actual E mount, real picker/chip inputs and renderer. One identical proof
## harness against first-patch main and candidate; no fake mockup or mass.
const Scott=preload("res://world/scott_implement.gd")
const Plates=preload("res://plate_load.gd")
func show_held(ex:int,label:String,offset:Vector3,aim:Vector3,phase:=.55):
 tap(KEY_ESCAPE);step(3);await spin();ck(not w.visible and g.mounted,"actual Escape leaves exercise mounted")
 # Matched controlled phase of the real animation, not a substitute mesh.
 for i in 64:g.athlete.pose(ex,phase,0.,1.,g.mass,g.growth,0,false,1.,1./60.,ex,1.65);g.athlete.anatomical_model.finish_pose_frame()
 var a=g.athlete;var props:Array=[];var focus:Vector3
 if ex==23:
  ck(a.hand_equipment.scott.is_visible_in_tree() and a.hand_equipment.displayed==g.scott_stack,"exact live EZ stack");props=a.hand_equipment.discs;focus=a.hand_equipment.scott.global_position
 elif ex in [6,22]:
  ck(a.bar.is_visible_in_tree(),"actual carried Olympic bar");props=a.plates;focus=a.bar.global_position
 elif ex in [24,25,26,27]:
  ck(a.hand_equipment.active_ex==ex,"actual held dumbbells");props=a.hand_equipment.heads;focus=a.hand_equipment.db[0].global_position
 else:
  ck(a.hanging.is_visible_in_tree(),"actual hanging weight");props=a.hang_plates;focus=a.hanging.global_position
 var discs:Array=[];var mass:float=0.
 for n:MeshInstance3D in props:
  if not n.is_visible_in_tree():continue
  var kg:float=n.get_meta("casting_kg",-1.);ck(kg>0.,"actual stamped nominal")
  mass+=kg
  var bbox:=n.mesh.get_aabb();discs.append([kg,bbox.size.x,bbox.size.y,bbox.size.z,n.global_basis.get_scale().length()])
 if ex==23:ck(is_equal_approx(mass+8.,g.mass) and discs.size()==g.scott_stack.size()*2,"actual all EZ plates add to real displayed mass")
 elif ex in [6,22]:ck(is_equal_approx(mass+20.,g.mass),"actual all Olympic plates add to real displayed mass")
 elif ex in [24,25,26,27]:ck(discs.size()==(2 if ex==27 else 4) and is_equal_approx(mass,g.mass*discs.size()),"actual dumbbell heads carry proper bell denomination")
 else:ck(is_equal_approx(mass,g.mass),"actual belt plates add to chosen total")
 states.append({"state":label,"exercise":ex,"kg":g.mass,"discs":discs,"phase":phase,"eye":offset,"aim":aim})
 print("WEIGHT VISUAL LIVE ",states[-1])
 var camera:Camera3D=g.yard.camera;camera.fov=42.;camera.global_position=focus+offset;camera.look_at(focus+aim);camera.current=true
 g.hud_root.hide();await capture(label);g.hud_root.show();await spin()
func empty_stack(stack:Array):
 for i in stack.size():await click(w.previous)
func go():
 if side not in ["before","after"] or output.is_empty() or not OS.get_user_data_dir().contains("dvor-editorial-workbench-qa"):quit(2);return
 if native and (OS.get_name()!="Windows" or OS.get_environment("GITHUB_ACTIONS")!="true" or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus" or RenderingServer.get_current_rendering_driver_name()!="d3d12"):quit(3);return
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(1024,600)
 if native:
  root.mode=Window.MODE_WINDOWED;root.borderless=true;await spin(3);root.size=Vector2i(1024,600);root.position=DisplayServer.screen_get_position(DisplayServer.window_get_current_screen());root.grab_focus();await spin()
 g=Game.new();var d:="user://weights-witness-%d"%Time.get_ticks_usec();g.save_store=Slots.new(d,d+"/legacy.json");g.slot_index=1;root.add_child(g);await spin()
 g.set_process(false);g.set_physics_process(false);g.npc_crowd.set_process(false);w=g.load_workbench;g.hud_text_index=2;g.apply_hud_text_scale()
 var records:Dictionary=g.records.duplicate();var strength:Array=g.strength.duplicate();var cash:int=g.economy.balance
 await mount(23,23);await empty_stack(g.scott_stack);await click(w.chips[0]);ck(g.mass==10.5,"light EZ through actual chip")
 await show_held(23,"scott-light",Vector3(.58,.42,2.1),Vector3(0,.14,0))
 await click(w.trigger);await empty_stack(g.scott_stack)
 for kg:float in [15.,15.,15.,15.,10.]:await click(w.chips[g.FreeWeights.SCOTT_VALUES.find(kg)])
 ck(g.mass==148. and g.FreeWeights.scott_used_mm(g.scott_stack)==224,"same real 148 kg stack in both revisions")
 await show_held(23,"scott-heavy",Vector3(.58,.42,2.1),Vector3(0,.14,0))
 await mount(6,6);await empty_stack(g.bench_stack);await click(w.chips[Plates.VALUES.find(20.)]);ck(g.mass==60.,"20 kg pair actual bench")
 await show_held(6,"bench-60",Vector3(1.40,.75,2.75),Vector3(0,-.12,0))
 await click(w.trigger);await empty_stack(g.bench_stack)
 for kg:float in Plates.for_weight(525.):await click(w.chips[Plates.VALUES.find(kg)])
 ck(g.mass==525.,"same 525 kg loading in both revisions")
 await show_held(6,"bench-525",Vector3(1.40,.75,2.75),Vector3(0,-.12,0))
 await mount(22,22);await empty_stack(g.squat_stack);await click(w.chips[Plates.VALUES.find(20.)]);ck(g.mass==60.,"same 60 kg squat in both")
 await show_held(22,"squat-60",Vector3(1.52,.40,2.8),Vector3(0,-.45,0))
 await mount(24,25)
 for i in 20:
  if not w.down.disabled:await click(w.down)
 ck(g.mass==2.,"real lowest dumbbell")
 await show_held(25,"dumbbell-2",Vector3(.95,.60,1.35),Vector3(.08,.30,0))
 await click(w.trigger)
 for i in 20:
  if not w.up.disabled:await click(w.up)
 ck(g.mass==40.,"real biggest dumbbell")
 await show_held(25,"dumbbell-40",Vector3(.95,.60,1.35),Vector3(.08,.30,0))
 await mount(5,5)
 for i in 32:
  if not w.up.disabled:await click(w.up)
 ck(g.mass==80.,"real 80 kg dip added load")
 await show_held(5,"dip-80",Vector3(-1.36,.42,-2.16),Vector3(0,.44,0))
 ck(g.records==records and g.strength==strength and g.economy.balance==cash,"only equipment preparation, no free training gains")
 var f:=FileAccess.open(output.path_join(side+"-input.json"),FileAccess.WRITE);f.store_string(JSON.stringify({"side":side,"checks":checks,"bad":bad,"images":captures,"states":states},"\t"));f.close();g.queue_free();await spin();print("WEIGHT VISUAL NATIVE ",side," ",checks," checks, ",bad," failures");quit(1 if bad else 0)
