extends SceneTree
## Same actually credited unit, both production payout entry points. This is
## a payout fixture, not a purported real performed exercise/score; actual
## resident/mastery and player station routes are separately tested.
const Game=preload("res://game.gd")
const N=preload("res://npc_training.gd")
const P=preload("res://anatomical_physique.gd")
const B=preload("res://training_balance.gd")
var checks:=0
var failures:=0
func ck(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL "+msg)
func _initialize()->void:call_deferred("run")
func run()->void:
	for kg in [50.,80.,125.,130.]:
		for ex in range(B.EXERCISE_COUNT):
			for grip in (range(3) if ex==0 else [0]):
				var g:=Game.new();g.exercise=ex;g.mass=20. if ex==6 or ex==22 else 0.;g.grip=grip;g.growth.fill((kg-50.)/50.);g.physique=P.clean({},g.growth);g.nutrition.kcal=2800. # Neutral reserve: compare workout payout without player-specific cut/bulk.
				var p:Dictionary=N.create_roster()[0];p.growth=g.growth.duplicate();p.physique=g.physique.duplicate(true);p.strength=g.strength.duplicate();p.endurance=g.endurance.duplicate();p.grip=g.grip_strength;p.grip_endurance=g.grip_endurance;p.power=g.explosive_power
				var a:Dictionary={"ex":ex,"grip":grip,"kg":g.mass,"height":0.,"reps":0,"hold":0.,"air":-1.,"target":5,"intensity":1}
				N.reset_set(a);g.reset_set();g.active=true
				# Equivalent controller ledger at the clean-unit boundary, with
				# non-grip exercises correctly supplying zero grip work.
				var w:Array=B.exercise_weights(ex,grip,false)
				for k in range(6):
					var source:=float(w[k])*1.5
					g.pending_work[k]=source;g.pending_endurance[k]=source*.7;g.pending_growth[k]=source*.85
					a.pending_s[k]=source;a.pending_e[k]=source*.7;a.pending_g[k]=source*.85
				g.pending_grip=1.2 if B.exercise_uses_grip(ex) else 0.;a.pending_grip=g.pending_grip
				g.pending_power=.4 if not N.is_hold(ex) else 0.;a.pending_power=g.pending_power
				g.credit_work(3.2);N.credit(p,a,3.2,1.)
				ck(g.earned_growth==a.earned_g and g.earned_visual_grip==a.earned_grip and g.earned_grip==a.earned_grip,"equivalent nourished ledger ex=%d"%ex)
				g.finish_set();N.apply_earned(p,a)
				ck(g.growth==p.growth and g.physique.groups==p.physique.groups,"same bounded six mass channels and eight-region appearance payout")
				ck(g.strength==p.strength and g.endurance==p.endurance and g.grip_strength==p.grip and g.grip_endurance==p.grip_endurance and g.explosive_power==p.power,"same real strength, endurance and earned grip/power payout")
				ck(g.body_mass()<=130. and g.body_mass()>=kg-1.e-7,"bounded physical mass")
				var prior:Array=p.physique.groups.duplicate();var oldg:Array=p.growth.duplicate();var old_grip:=float(p.grip)
				N.apply_earned(p,a);g.finish_set()
				ck(p.physique.groups==prior and p.growth==oldg and p.grip==old_grip and g.physique.groups==prior and g.growth==oldg and g.grip_strength==old_grip,"no duplicate reward on either payout")
				g.free()
	# Existing high NPC grip from older careers is never truncated by migration
	# or no earned unit. Identity asymmetry remains legitimate within a region.
	var p:Dictionary=N.create_roster()[0];p.grip=1001.;p.grip_endurance=1002.;p.physique_id=3;p.physique=P.clean({},p.growth,3)
	var a:Dictionary={"ex":9,"kg":0.,"grip":0};N.reset_set(a);N.apply_earned(p,a)
	ck(p.grip==1001. and p.grip_endurance==1002.,"old extraordinary NPC grip remains unchanged without dose")
	print("Paid player/NPC parity: %d checks, %d failures"%[checks,failures]);quit(1 if failures else 0)
