extends "res://tools/editorial_workbench_input_witness.gd"
# Same ordinary E, same real chips, same 1024x600 camera on both revisions.
# The additional close-up is explicitly a QA camera on the actual held iron.
func go():
 if side not in ["before","after"] or output.is_empty() or not OS.get_user_data_dir().contains("dvor-editorial-workbench-qa"):quit(2);return
 if native and (OS.get_name()!="Windows" or OS.get_environment("GITHUB_ACTIONS")!="true" or DisplayServer.get_name()=="headless" or RenderingServer.get_current_rendering_method()!="forward_plus" or RenderingServer.get_current_rendering_driver_name()!="d3d12"):quit(3);return
 root.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS;root.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_KEEP;root.content_scale_size=Vector2i(1920,1080);root.content_scale_factor=.85;root.size=Vector2i(1024,600)
 if native:
  root.mode=Window.MODE_WINDOWED;root.borderless=true;await spin(3);root.size=Vector2i(1024,600);root.position=DisplayServer.screen_get_position(DisplayServer.window_get_current_screen());root.grab_focus();await spin()
 g=Game.new();var d:="user://ez-witness-%d"%Time.get_ticks_usec();g.save_store=Slots.new(d,d+"/legacy.json");g.slot_index=1;root.add_child(g);await spin()
 g.set_process(false);g.set_physics_process(false);g.npc_crowd.set_process(false);w=g.load_workbench;g.hud_text_index=2;g.apply_hud_text_scale()
 await mount(23,23)
 var base_records:Dictionary=g.records.duplicate();var strength:Array=g.strength.duplicate();var cash:int=g.economy.balance
 for v in [10.,10.,5.,5.]:await click(w.chips[g.FreeWeights.SCOTT_VALUES.find(v)])
 ck(g.mass==68. and w.chips[0].disabled==(side=="before"),"legacy 68 kg still; only old bar refuses smallest pair")
 await record_view("legacy68")
 for i in 4:await click(w.previous)
 for i in 9:
  if not w.chips[0].disabled:await click(w.chips[0])
 ck(g.mass==(30.5 if side=="after" else 18.) and w.chips[0].disabled,"same intention fills exactly the working length")
 await record_view("thin")
 for i in g.scott_stack.size():await click(w.previous)
 for v in [15.,15.,15.,15.,10.]:
  var b:Button=w.chips[g.FreeWeights.SCOTT_VALUES.find(v)]
  if not b.disabled:await click(b)
 ck(g.mass==(148. if side=="after" else 68.) and w.chips[0].disabled,"same heavy progression stops at real endpoint")
 await record_view("heavy")
 tap(KEY_ESCAPE);step(3);await spin()
 var gear:Node3D=g.athlete.hand_equipment;var bar:Node3D=gear.scott
 ck(gear.is_visible_in_tree() and bar.is_visible_in_tree() and gear.displayed==g.scott_stack,"actual held bar equals physical inputs")
 var camera:Camera3D=g.yard.camera;var focus:Vector3=bar.global_position
 camera.fov=38.;camera.global_position=focus+Vector3(.34,.30,1.30);camera.look_at(focus);camera.current=true
 g.hud_root.hide()
 await record_view("held")
 ck(g.records==base_records and g.strength==strength and g.economy.balance==cash,"no purchase or unseen gain")
 var f:=FileAccess.open(output.path_join(side+"-input.json"),FileAccess.WRITE);f.store_string(JSON.stringify({"side":side,"checks":checks,"bad":bad,"images":captures,"states":states}, "\t"));f.close()
 g.queue_free();await spin();print("EZ PHYSICAL NATIVE ",side," ",checks," checks, ",bad," failures");quit(1 if bad else 0)

func record_view(page:String):
 states.append({"state":page,"kg":g.mass,"stack":g.scott_stack.duplicate(),"label":w.capacity_label.text,"visible":w.visible})
 await capture(page)
