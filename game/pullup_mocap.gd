extends RefCounted
const Bank=preload("res://pullup_capture_bank.gd")

static func sample(p: float,descent: float) -> Array:
	var result: Array=[]
	for j in range(8):
		var a:=sample_channel(Bank.CLIP.up,p,j)
		var b:=sample_channel(Bank.CLIP.down,p,j)
		result.append(a.lerp(b,clampf(descent,0.0,1.0)).normalized())
	return result

static func sample_channel(rows: Array,p: float,j: int) -> Vector3:
	var x:=clampf(p,0.0,1.0)*float(rows.size()-1)
	var i:=mini(floori(x),rows.size()-2)
	var n:=j*3
	var a: Array=rows[i]
	var b: Array=rows[i+1]
	return Vector3(float(a[n]),float(a[n+1]),float(a[n+2])).lerp(Vector3(float(b[n]),float(b[n+1]),float(b[n+2])),x-float(i)).normalized()

# Preserve link lengths, anatomical range and the fixed apparatus contact.
# A playground recording contains body swing; restrict it for strict reps.
static func fitted_link(original: Vector3,captured: Vector3,amount: float,max_angle: float) -> Vector3:
	var length:=original.length()
	if length<0.0001 or captured.length_squared()<0.0001:
		return original
	var a:=original/length
	var b:=captured.normalized()
	var angle:=a.angle_to(b)
	if angle>max_angle:
		b=a.slerp(b,max_angle/angle).normalized()
	return a.slerp(b,clampf(amount,0.0,1.0)).normalized()*length

static func apply(out: Dictionary,p: float,descent: float,strain: float) -> Array:
	var data:=sample(p,descent)
	var w:=sin(PI*clampf(p,0.0,1.0))*lerpf(0.52,0.88,clampf(strain,0.0,1.0))
	if w<0.0001:
		return []
	var shoulder: Vector3=out.shoulder
	var old_hip: Vector3=out.hip
	var hip:=shoulder+fitted_link(old_hip-shoulder,Vector3(data[0]),w,0.14)
	var old_head: Vector3=out.head
	out.hip=hip
	out.head=shoulder+fitted_link(old_head-shoulder,Vector3(data[1]),w,0.20)
	var poles: Array=[]
	for i in range(2):
		var j:=2+i*3
		var knee: Vector3=out.knees[i]
		var ankle: Vector3=out.ankles[i]
		var side: float=-1.0 if i==0 else 1.0
		# Keep the original hip socket width; recorded swing controls
		# sagittal leg angles while IK prevents crossed knees.
		var socket:=Vector3(side*0.10,0,0)
		var thigh: Vector3=data[j]
		var shin: Vector3=data[j+1]
		thigh.x=0.0
		shin.x=0.0
		var thigh_link:=fitted_link(knee-old_hip-socket,thigh,w,lerpf(0.25,0.48,strain))
		var shin_link:=fitted_link(ankle-knee,shin,w,lerpf(0.25,0.55,strain))
		out.knees[i]=hip+socket+thigh_link
		out.ankles[i]=Vector3(out.knees[i])+shin_link
		poles.append(Vector3(data[j+2]))
	return poles
