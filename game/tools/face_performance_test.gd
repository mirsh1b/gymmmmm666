extends SceneTree
const FacialMotion=preload("res://face_performance.gd")
const Faces=preload("res://npc_faces.gd")
const Results=preload("res://core/residents.gd")
const Game=preload("res://game.gd")
const Athlete=preload("res://athlete.gd")
const Model=preload("res://body_model.gd")
const Crowd=preload("res://npc_crowd.gd")
class MatchFixture extends Game:
	var checkpoints:=0
	func save_game() -> bool:
		checkpoints+=1
		return true

var failures:=0
func check(ok: bool, why: String) -> void:
	if not ok:
		failures+=1
		push_error(why)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var a:=FacialMotion.new()
	var b:=FacialMotion.new()
	# At least two full closures separated by open eyes, not a forever-squint.
	var closes:=0
	var last_close:=false
	var unique:={}
	for i in 2000:
		var obj:=FacialMotion.blink(float(i)*0.01,2)
		if obj>0.96 and not last_close: closes+=1
		last_close=obj>0.96
		var vals:=[]
		for id in 5: vals.append(FacialMotion.blink(float(i)*0.01,id))
		unique[hash(vals)]=true
	check(closes>=3 and unique.size()>40,"Distinct identities blink independently")
	var fixations:={}
	for i in 180:
		a.advance(1.0/30.0,0.0,0.0)
		var eye:=a.eyes(3)
		check(absf(eye.x)<0.22 and absf(eye.y)<0.13,"Gaze escaped socket")
		fixations[Vector2(eye.x,eye.y).snapped(Vector2(0.01,0.01))]=true
	check(fixations.size()>3,"Saccades change fixation")
	a.react(true)
	b.react(false)
	for i in 24:
		a.advance(1.0/30.0,0.9,0.7)
		b.advance(1.0/30.0,0.2,0.8)
	check(a.weights.x>0.85 and a.weights.y>0.65 and a.weights.z>0.95 and a.weights.w==0.0,"Effort, fatigue and actual win coexist")
	check(b.weights.w>0.95 and b.weights.z==0.0,"Loss is a distinct expression")
	for i in 200: a.advance(1.0/30.0,0.0,0.0)
	check(a.weights.length()<0.001,"Face returns to neutral")
	var visual_actor:=Athlete.new();root.add_child(visual_actor)
	var visible_model=visual_actor.anatomical_model
	visible_model.set_face_identity(7);visible_model.react_to_result(true);visible_model.face_performance.advance(.5,.75,.85)
	var pose:Vector4=visible_model.face_performance.weights
	check(pose.z>.9 and pose.x>.7 and visible_model.d7_ready(),"Actual D7 actor receives logical result, effort and fatigue state")
	var eyes:=0;var brows:=0
	for mesh in visible_model.cz_d7_visual.render_meshes:
		if String(mesh.name).begins_with("Eye"):eyes+=1
		if String(mesh.name).begins_with("Brows"):brows+=1
	check(eyes==4 and brows==1 and not is_instance_valid(visible_model.head_accessories),"Actual licensed D7 eyes and brows, no retired face renderer; expression morphs pending")
	check(Faces.facial_planes(Vector3(0,1.634,-0.177)).z < -0.001,"Nasal tip geometry")
	check(Faces.facial_planes(Vector3(0.084,1.65,-0.046)).x < 0.0,"Ear concha geometry")
	check(Faces.facial_planes(Vector3(0,1.608,0.12))==Vector3.ZERO,"No deformation on back of head")
	# Drive the actual post-match code on an unmounted session: no scene boot,
	# player files or persistence. Only the existing checkpoint hook is stubbed.
	var g:=MatchFixture.new()
	g.npc_crowd=Crowd.new()
	g.athlete=Athlete.new()
	g.athlete.anatomical_model=Model.new()
	var actual_face=g.athlete.anatomical_model.face_performance
	for scores in [[3,5],[6,2],[4,4]]:
		actual_face.outcome=0.0
		g.npc_crowd.guest_duel={"phase":"done","player_score":scores[0],"npc_score":scores[1]}
		g.duel_reward_pending=true
		Results.process_sport_match_reward(g)
		check(is_equal_approx(actual_face.outcome,signf(float(scores[0]-scores[1]))),"Real match result reaches face; ties stay neutral")
	check(g.checkpoints==3 and not g.duel_reward_pending,"Preserve settlement/checkpoint behavior")
	g.athlete.anatomical_model.free()
	g.athlete.free()
	g.npc_crowd.free()
	g.free()
	visual_actor.queue_free()
	await process_frame
	print("Face performance: logical blink/gaze/expression, actual D7 source eyes/brows, settlement; failures=",failures)
	quit(0 if failures==0 else 1)
