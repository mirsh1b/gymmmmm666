extends RefCounted
## Original short procedural one-shots. No recordings, third-party samples or
## network assets. Finite, seeded PCM is cached once; never synthesized per hit.
const RATE=22050
static var cache:Dictionary={}

static func samples(kind:String)->Array:
	if cache.has(kind):return cache[kind]
	var sounds:Array=[]
	for i in 3:sounds.append(render(kind,i))
	cache[kind]=sounds
	return sounds

static func render(kind:String,variant:int)->AudioStreamWAV:
	var dur:float=0.048 if kind=="ui_tap" else (0.32 if kind=="effort" else (0.92 if kind.begins_with("crowd_") else 0.63))
	dur*=1.0+variant*0.045
	var count:=ceili(RATE*dur)
	var data:=PackedByteArray();data.resize(2*count)
	var rng:=RandomNumberGenerator.new()
	rng.seed=(kind.hash()&0x7fffffff)+variant*1171
	var low:=0.0;var high:=0.0;var phase:=0.0
	for i in count:
		var t:=float(i)/RATE;var u:=t/dur
		var white:=rng.randf_range(-1,1)
		low=lerpf(low,white,0.07);high=lerpf(high,white,0.41)
		var y:=0.0
		match kind:
			"ui_tap":
				y=(sin(TAU*(620+variant*63)*t)*0.43+sin(TAU*(1060+variant*81)*t)*0.14+high*0.11)*exp(-t*79)*smoothstep(0.0,0.003,t)
			"effort":
				# Pressurized exhale, not spoken words or a fixed grunt.
				var air:=smoothstep(0.0,0.16,u)*(1-smoothstep(0.38,1.0,u))
				phase+=TAU*(115.0+10*variant-35*u)/RATE
				var voicing:=sin(phase)+0.23*sin(2*phase)
				y=air*(0.39*(high-low)+0.22*low+0.12*voicing*(1-smoothstep(0.15,0.62,u)))
			"crowd_start","crowd_finish":
				# Two spatially perceived clap rhythms in one bounded voice.
				# Uneven onsets and paired contacts avoid looping a stadium chant.
				var pace:=6.35+0.43*variant
				var a:=fposmod(t*pace+0.11,1.0)/pace
				var b:=fposmod(t*(pace*0.76)+0.39,1.0)/(pace*0.76)
				var hand:float=exp(-a*86)+0.51*exp(-absf(a-0.017)*130)+0.62*exp(-b*68)
				var envelope:=smoothstep(0.0,0.09,u)*(1-smoothstep(0.53,1.0,u))
				y=(high-low*0.7)*hand*envelope*(0.85 if kind=="crowd_finish" else 0.55)
			"record","victory":
				var notes:Array=[523.25,659.25,783.99] if kind=="record" else [392.0,493.88,587.33,783.99]
				for n in notes.size():
					var age:=t-float(n)*(0.079+0.008*variant)
					if age<0:continue
					var pitch:float=notes[n]*(1.0+0.004*variant)
					y+=(sin(TAU*pitch*age)+0.20*sin(TAU*2.0*pitch*age))*smoothstep(0.0,0.006,age)*exp(-age*12.8)*0.18
		y*=1-smoothstep(0.96,1.0,u)
		data.encode_s16(i*2,roundi(clampf(y,-0.88,0.88)*32767.0))
	var stream:=AudioStreamWAV.new()
	stream.format=AudioStreamWAV.FORMAT_16_BITS;stream.mix_rate=RATE;stream.data=data
	return stream
