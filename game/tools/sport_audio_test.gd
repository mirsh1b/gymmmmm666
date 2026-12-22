extends SceneTree
# Original PCM, game-state edges, native AudioServer routing and persistence.
const Audio=preload("res://yard_audio.gd")
const Mixer=preload("res://audio/sport_mixer.gd")
const Cues=preload("res://audio/sport_cues.gd")
const Dial=preload("res://audio/sport_performance.gd")
const Deck=preload("res://audio/variation_deck.gd")
const PC=preload("res://pc_desktop.gd")
const MeetController=preload("res://sport_meet_controller.gd")
class PoseBody extends Node3D:
	var last_pose={"head":Vector3(0,1.52,0),"hands":[Vector3(-.2,1.8,0),Vector3(.2,1.9,0)],"ankles":[Vector3(-0.15,.42,0),Vector3(.15,.43,0)]}
class Audience extends Node:
	var agents:Array=[]
class Classified extends Audio:
	var events:Array=[]
	func play_at(kind:String,point:Vector3,vol:float=-12,pitch:float=1.0,_resident:bool=false)->void:
		events.append([kind,point,vol,pitch])
var failures:=0
var checks:=0
func ck(value:bool,label:String)->void:
	checks+=1
	if not value:failures+=1;push_error(label)
func _initialize()->void:call_deferred("_run")
func _run()->void:
	var rng:=RandomNumberGenerator.new();rng.seed=37
	var deck:=Deck.new();var prev:=-1
	for cycle in 9:
		var bag:Dictionary={}
		for j in 3:
			var id:=deck.next("step",3,rng)
			ck(id!=prev and not bag.has(id),"No adjacent/in-bag duplicate");bag[id]=true;prev=id
	for name_ in ["effort","crowd_start","crowd_finish","ui_tap","record","victory"]:
		var bank:=Cues.samples(name_)
		ck(bank.size()>=3 and bank[0]==Cues.samples(name_)[0],"Cached performances")
		for c in bank:
			var data:PackedByteArray=c.data;var peak:=0;var energy:=0.0
			for i in range(0,data.size(),8):
				var v:=data.decode_s16(i);peak=maxi(peak,absi(v));energy+=float(v)*v
			ck(peak<32000 and peak>700 and energy>500000 and absi(data.decode_s16(data.size()-2))<16,"Finite audible PCM, no hard clip or DC tail: "+name_)
		ck(bank[0].data!=bank[1].data and bank[1].data!=bank[2].data,"Distinct takes "+name_)
	var perf:=Dial.new()
	ck(perf.effort(0,0.0,true,false,0.88,75,0)==0,"No exertion before effort")
	ck(perf.effort(0,0.4,true,false,0.88,75,0)>0.5,"High real fatigue triggers a loaded breath")
	ck(perf.effort(0,0.54,true,false,0.88,75,0)==0,"No continuous grunt each frame")
	perf.effort(0,0.25,false,false,0.88,75,1)
	ck(perf.effort(0,0.5,true,false,0.88,75,1)>0.5,"Next actual rep re-arms, including partial reset")
	ck(perf.effort(0,0.55,true,true,0.88,75,2)==0,"No ghost effort after failure")
	var sim:=Classified.new();root.add_child(sim)
	var a:=PoseBody.new();root.add_child(a);a.position=Vector3(2,0,1);a.scale=Vector3.ONE*1.1
	ck(Audio.Anchors.pair(a,"hands",Vector3.ZERO).is_equal_approx(a.to_global(Vector3(0,1.85,0))),"Real rotating/scaled palm contact")
	sim.arm_landing(-6);sim.ground_contact(a,true,false)
	ck(sim.events.is_empty(),"Losing grip is not the ground impact")
	a.last_pose.ankles=[Vector3(-0.15,.06,0),Vector3(.15,.07,0)]
	sim.ground_contact(a,true,false);sim.ground_contact(a,true,true)
	ck(sim.events.size()==1 and sim.events[0][0]=="landing" and is_equal_approx(sim.events[0][1].y,.055),"Single real first low contact")
	var crowd:=Audience.new();root.add_child(crowd);sim.sport.audience_node=crowd
	sim.sport_event("crowd_start",Vector3.ZERO)
	ck(sim.events.size()==1,"An empty yard does not applaud")
	crowd.agents=[{"pos":Vector3(3,0,4)},{"pos":Vector3(-2,0,2)},{"pos":Vector3(0,0,18)},{"pos":Vector3(1,0,2),"away":true}]
	sim.sport_event("victory",Vector3.ZERO)
	ck(sim.events.size()==2 and sim.events.back()[1].is_equal_approx(Vector3(.5,1.35,3)),"Applause placed among actual nearby present residents")
	var win=sim.sport.notice.stream;sim.sport_event("record",Vector3.ZERO);sim.sport_event("victory",Vector3.ZERO)
	ck(sim.events.size()==2 and sim.sport.notice.stream==win,"Coincident PB and repeated finish do not stack over the win")
	var real:=Audio.new();root.add_child(real);real.play_at("grip",Vector3(1.7,1.5,-2),-12)
	ck(real.emitters[0].bus==&"Equipment" and real.emitters[0].global_position.is_equal_approx(Vector3(1.7,1.5,-2)),"Real native 3D source with routed bus")
	for n in ["wind","step_grass","breath","crowd_start","record"]:
		var k:=AudioServer.get_bus_index(Mixer.route(n));ck(k>0 and AudioServer.get_bus_send(k)==&"Master","Bus sends to master "+n)
	var prior:=PC.DEFAULTS.duplicate();var v:=prior.duplicate();v.mix_crowd=0;v.mix_world=39;v.mix_ui=71
	Mixer.set_mix(v)
	ck(AudioServer.is_bus_mute(AudioServer.get_bus_index("Crowd")) and not AudioServer.is_bus_mute(AudioServer.get_bus_index("Equipment")),"Isolated category mute")
	ck(absf(db_to_linear(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("World")))-0.39)<.001,"World fader maps to native gain")
	var path:="user://sport-audio-qa-%d.cfg"%OS.get_process_id()
	ck(PC.save_values(v,path)==OK and PC.load_values(path).mix_ui==71 and PC.load_values(path).mix_world==39,"Round-trip separate gains without touching desktop settings")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path));Mixer.set_mix(prior)
	sim.set_muted(true);ck(not sim.sport.notice.playing,"Master sound disable stops current win")
	print("SPORT AUDIO ",checks," checks, ",failures," failures");quit(0 if failures==0 else 1)
