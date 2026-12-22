extends SceneTree
const R=preload("res://ring_training.gd")
var checks:=0
var fails:=0
func check(ok:bool,what:String)->void:
	checks+=1
	if not ok:fails+=1;push_error(what)
func _initialize()->void:
	for ex in range(28,34):
		var novice:=R.capacity_modifier(ex,0.,0.);var bar:=R.capacity_modifier(ex,0.,100.);var own:=R.capacity_modifier(ex,100.,0.)
		check(bar>novice and own>bar and is_equal_approx(own,1.0),"Bar-only athlete does not acquire expert capacity on rings")
		check(is_equal_approx((bar-novice)/(own-novice),.2),"Exactly 20% of the coordination gap transfers; not 20% new strength")
		check(R.instability(ex,0.,0.)>R.instability(ex,0.,100.) and R.instability(ex,0.,100.)>R.instability(ex,100.,0.) and R.instability(ex,100.,0.)>0.,"Distinct sway retained")
		check(R.capacity_modifier(ex,100.,100.)==own and R.familiarity(-5.,200.)==.2,"No stacked bonus or invalid mastery")
		check(R.demand(ex,0.,60.)>R.demand(ex,0.,50.) and R.weights(ex).size()==6,"Real athlete mass and load channels apply")
		check(R.grip_load(ex,0.,60.)>R.grip_load(ex,0.,50.) and R.grip_load(ex,0.,50.,0.,false,1.)>R.grip_load(ex,0.,50.),"The unstable grip bears actual load")
	check(R.demand(29,20.,50.)>R.demand(29,0.,50.) and R.grip_load(29,20.,50.)>R.grip_load(29,0.,50.),"Added weight affects force and grip, not just label")
	check(R.demand(28,20.,50.)==R.demand(28,0.,50.) and R.grip_load(28,20.,50.)==R.grip_load(28,0.,50.),"The unweighted variant cannot silently carry old equipment mass")
	check(R.demand(30,0.,50.)>R.demand(31,0.,50.) and R.weights(30)[0]>R.weights(30,0,true)[0],"Strict and kipping differ; a real muscle-up has pull and press phases")
	check(R.weights(32)[4]==1.0 and R.weights(33)[4]>.80,"Dips and support really tax triceps")
	check(R.base_exercise(0)==-1 and R.capacity_modifier(0,0.,0.)==1. and R.instability(0,0.,0.)==0.,"A park bar never acquires the ring penalty")
	print("Ring preparation/transfer: %d checks, %d failures"%[checks,fails]);quit(1 if fails else 0)
