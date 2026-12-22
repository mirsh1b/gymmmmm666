extends RefCounted
const Cues=preload("res://audio/sport_cues.gd")
const Mixer=preload("res://audio/sport_mixer.gd")
const EffortModel=preload("res://audio/sport_performance.gd")
const Deck=preload("res://audio/variation_deck.gd")
var presentation:=EffortModel.new()
var takes:=Deck.new()
var rng:=RandomNumberGenerator.new()
var notice:AudioStreamPlayer
var audience_node:Node
var victory_until:=-1.0

func setup(parent:Node)->void:
	rng.randomize()
	Mixer.ensure()
	notice=AudioStreamPlayer.new();notice.name="SportResult";notice.bus=&"Interface"
	notice.volume_db=-15.0;parent.add_child(notice)
	# Prepare all short, immutable one-shots before the first live repetition.
	for key in ["effort","crowd_start","crowd_finish","victory","record"]:Cues.samples(key)

func event(parent:Node,kind:String,point:Vector3,intensity:float)->void:
	if parent.muted or not point.is_finite() or not kind in ["crowd_start","crowd_finish","victory","record"]:return
	var now:=Time.get_ticks_msec()*0.001
	if not presentation.accept(kind,now,1.3 if kind=="record" else 2.4):return
	var strength:=clampf(intensity,0,1.0)
	if kind in ["record","victory"] and is_instance_valid(notice):
		# A personal best must not cut off the already-playing meet win.
		if kind=="victory" or now>=victory_until:
			var sounds:=Cues.samples(kind)
			notice.stream=sounds[takes.next(kind,sounds.size(),rng)]
			notice.volume_db=-15.0 if kind=="record" else -14.0
			notice.play()
			if kind=="victory":victory_until=now+0.9
	if kind=="record" or not is_instance_valid(audience_node):return
	var people:Variant=audience_node.get("agents")
	if not people is Array:return
	var crowd:=EffortModel.audience(point,people)
	if crowd.count>0:
		parent.play_at("crowd_start" if kind=="crowd_start" else "crowd_finish",crowd.point,-18.0+minf(4.0,0.65*crowd.count)+strength*2.0)

func exert(parent:Node,point:Vector3,ex:int,height:float,holding:bool,failed:bool,ratio:float,tired:float,reps:int=-1)->void:
	var level:=presentation.effort(ex,height,holding,failed,ratio,tired,reps)
	if level>0.0:
		parent.play_at("effort",point,lerpf(-20.0,-11.0,level),lerpf(1.02,0.89,level))
