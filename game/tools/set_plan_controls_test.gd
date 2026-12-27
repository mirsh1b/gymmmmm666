extends SceneTree
# Real widgets and movement functions, without opening the player's save or generating the district.
const Plan=preload("res://core/set_plan.gd")
const PlanPanel=preload("res://core/set_plan_panel.gd")
const Game=preload("res://game.gd")
var bad:=0
var count:=0
class TestGame extends Game:
	func modal_ui_open()->bool:return false
func check(ok:bool,what:String)->void:
	count+=1
	if not ok:
		bad+=1
		push_error(what)
func _initialize()->void:
	call_deferred("run")
func run()->void:
	var g:=TestGame.new()
	var p:Plan=g.set_plan
	check(is_equal_approx(p.limit_speed(2.0,0),2.0) and is_equal_approx(p.limit_speed(-0.75,0),-0.75),"untouched manual cadence by default")
	p.tempo=1
	check(is_equal_approx(p.limit_speed(2.0,0),.5) and is_equal_approx(p.limit_speed(-1.0,0),-.5),"both phases bounded")
	check(is_equal_approx(p.limit_speed(.18,0),.18) and is_equal_approx(p.limit_speed(-.2,0),-.2),"an athlete below the target is never helped")
	check(p.limit_speed(1.7,2)==1.7 and p.limit_speed(1.7,7)==1.7,"timed turnover and trick windows untouched")
	p.tempo=2
	check(p.limit_speed(2.0,0)==2.0 and is_equal_approx(p.limit_speed(-1.0,0),-1.0/3.0),"eccentric-only option")
	var panel:=PlanPanel.new();var controls:=HBoxContainer.new()
	root.add_child(panel);root.add_child(controls)
	g.session_ready=true;g.mounted=true;g.mount_blend=1;g.exercise=9
	panel.setup(g,controls)
	panel.latch.pressed.emit()
	check(p.effort(false) and g.reps==0 and g.hold_time==0.0,"start toggle supplies input, never a repetition")
	panel.latch.pressed.emit()
	check(not p.effort(false) and p.effort(true),"manual Space and release still work")
	panel.duration.value=10;panel.automatic.button_pressed=true;g.active=true;g.hold_time=9.9
	check(not p.should_stop(g),"target does not use wall clock")
	g.hold_time=10.0
	check(p.should_stop(g),"real counted hold reaches selected target")
	g.sport_meet.meet.entered=true
	check(not p.should_stop(g),"personal goal cannot end a scored competition")
	panel.refresh()
	check(panel.automatic.disabled,"UI explains that the auto-stop is unavailable during competition")
	g.sport_meet.meet.entered=false
	panel.toggle_settings()
	panel.duration.get_line_edit().grab_focus();await process_frame
	check(panel.editing_options(),"typing the duration owns keyboard input (Space or numpad must not start/adjust)")
	panel.duration.get_line_edit().release_focus()
	check(not panel.editing_options(),"manual controls return when leaving the editor")
	panel.extend_hold.pressed.emit()
	check(p.hold_goal==15 and not p.should_stop(g),"player explicitly continues for five more seconds")
	g.hold_time=15;g.failed=true
	check(not p.should_stop(g),"failure cannot turn into a completed plan")
	g.failed=false;g.hold_broken=true
	check(not p.should_stop(g),"broken form is not an earned hold")
	g.hold_broken=false;g.exercise=0
	check(not p.should_stop(g),"dynamic repetitions are not a timer")
	p.latched=true;g.effort_touch=true;g.reset_set()
	check(not p.latched and not p.effort(true) and not p.effort(false) and p.effort(true),"ending a set requires a fresh input")
	g.effort_touch=false;g.reset_set();g.exercise=0;g.active=true
	g.strength.fill(195.0);g.growth.fill(.5)
	g.set_plan.tempo=1
	for tick in range(60):g.dynamic_step(1.0/120.0,true,false)
	var paced:=g.height
	g.reset_set();g.active=true;g.set_plan.tempo=0;g.fatigue.fill(0.0)
	for tick in range(60):g.dynamic_step(1.0/120.0,true,false)
	check(paced>0.0 and paced<g.height and g.reps==0,"actual manual movement obeys chosen pace without free reps")
	# The real prep slider controls the model, with the old cadence separate.
	g.reset_set();g.exercise=0;g.active=false;panel.refresh()
	if not panel.options.visible:panel.toggle_settings()
	panel.explosive_slider.value=100.;panel.refresh()
	check(p.explosive_percent==100 and panel.explosive_label.text.contains("100%"),"visible 100% slider drives actual next set")
	panel.explosive_slider.grab_focus();await process_frame
	check(panel.explosive_editing() and panel.editing_options(),"slider focus owns effort keys")
	panel.finish_explosive_edit();check(not panel.explosive_editing(),"finish edit releases keyboard")
	p.begin_explosive();g.active=true;panel.refresh()
	panel.explosive_slider.value=0.;panel.refresh()
	check(p.active_explosive_percent==100 and p.explosive_percent==100 and not panel.explosive_slider.editable,"active slider cannot change frozen effort")
	g.reset_set();g.active=false;g.exercise=9;panel.refresh()
	check(not panel.explosive_slider.visible and panel.explosive_label.text.contains("не применяется"),"passive hang has no fake intensity")
	g.exercise=3;panel.refresh()
	check(panel.explosive_slider.visible and panel.explosive_label.text.contains("вход") and panel.explosive_note.text.contains("время удержания"),"static UI honest about entry only")
	g.sport_meet.meet.entered=true;panel.refresh();p.begin_explosive(true)
	check(not panel.explosive_slider.editable and p.active_explosive_percent==50,"scored attempts retain neutral mechanics")
	g.sport_meet.meet.entered=false
	panel.free();controls.free();g.free()
	print("SET PLAN: %d checks, %d failures"%[count,bad])
	quit(1 if bad else 0)
