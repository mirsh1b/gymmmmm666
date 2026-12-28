extends RefCounted
## Presentation-only handover for the standing dumbbell area (25/26/27).
## The overhead exercise releases around the outside of the shoulder, not
## through the ribs. This path never changes apparatus or gameplay state.

static func eligible(src:Dictionary,dst:Dictionary)->bool:
 var a:Dictionary=src.get("gait",{});var b:Dictionary=dst.get("gait",{})
 var first:int=int(a.get("tool_kind",-1));var last:int=int(b.get("tool_kind",-1))
 return first in [25,26,27] and last in [25,26,27] and (first==27 or last==27 or bool(a.get("standing_db_handover",false))) and a.has("tool_axes") and b.has("tool_axes")

static func torso(t:Dictionary)->Basis:
 var up:Vector3=(Vector3(t.shoulder)-Vector3(t.hip)).normalized()
 var back:Vector3=Vector3.RIGHT.rotated(up,float(t.twist)).cross(up).normalized()
 return Basis(up.cross(back),up,back)

static func endpoint(t:Dictionary,b:Basis,i:int,links:Vector2,width:float,palm_length:float)->Dictionary:
 # The settled two-bone target supplies an actual reachable upper and
 # forearm direction; interpolate these rather than two crossing wrists.
 var side:float=-1. if i==0 else 1.
 var g:Dictionary=t.gait
 var hand:Vector3=Vector3(g.tool_axes[i]).normalized()
 var palm:Vector3=Vector3(g.tool_palms[i]);palm=(palm-hand*palm.dot(hand)).normalized()
 var socket:Vector3=Vector3(t.shoulder)+b.x*side*width
 var wrist:Vector3=Vector3(t.hands[i])-hand*palm_length*.52-palm*float(g.tool_radii[i])
 var delta:Vector3=wrist-socket;var axis:Vector3=delta.normalized()
 var d:float=clampf(delta.length(),absf(links.x-links.y)+.001,links.x+links.y-.001)
 var a:float=(links.x*links.x-links.y*links.y+d*d)/(2.*d)
 var pole:Vector3=Vector3(g.tool_poles[i]);pole=(pole-axis*pole.dot(axis)).normalized()
 var u:Vector3=(axis*a+pole*sqrt(maxf(0.,links.x*links.x-a*a))).normalized()
 var v:Vector3=(axis*d-u*links.x).normalized()
 return {"upper":b.transposed()*u,"fore":b.transposed()*v,"hand":b.transposed()*hand,"palm":b.transposed()*palm,"radius":float(g.tool_radii[i])}

static func palm_reference(dir:Vector3)->Vector3:
 # These standing hand paths are never parallel to the back axis. A single
 # torso-local reference gives every frame the same anatomical roll gauge.
 return (Vector3.BACK-dir*dir.dot(Vector3.BACK)).normalized()

static func transport_palm(a:Dictionary,b:Dictionary,dir:Vector3,t:float)->Vector3:
 # Unwrap once in a common torso-local gauge. Comparing two independently
 # transported palms at each frame allowed the shortest arc to switch sign
 # at PI, a 130-degree single-tick roll on the heaviest body.
 var u:Vector3=a.hand;var v:Vector3=b.hand
 var pa:Vector3=a.palm;var pb:Vector3=b.palm
 var ra:=palm_reference(u);var rb:=palm_reference(v)
 var roll_a:=atan2(u.dot(ra.cross(pa)),ra.dot(pa))
 var roll_b:=atan2(v.dot(rb.cross(pb)),rb.dot(pb))
 return palm_reference(dir).rotated(dir,lerp_angle(roll_a,roll_b,t)).normalized()

static func between(src:Dictionary,dst:Dictionary,t:float,links:Vector2,width:float,palm_length:float)->Dictionary:
 if not eligible(src,dst) or t>=1.:return {}
 var out:Dictionary=preload("res://athlete_modules/mount_targets.gd").blend_targets(src,dst,t)
 var g:Dictionary=dst.gait.duplicate(true);g.standing_db_handover=true
 g.tool_axes=[];g.tool_palms=[];g.tool_poles=[];g.tool_radii=[]
 var first:=torso(src);var last:=torso(dst);var now:=torso(out)
 for i in 2:
  var side:float=-1. if i==0 else 1.
  var a:=endpoint(src,first,i,links,width,palm_length);var b:=endpoint(dst,last,i,links,width,palm_length)
  # A spherical quadratic follows the lateral shoulder rather than
  # crossing the chest when the directions are nearly opposite.
  var outside:=Vector3(side,-.03,.12).normalized()
  var upper:Vector3=Vector3(a.upper).slerp(outside,t).slerp(outside.slerp(Vector3(b.upper),t),t).normalized()
  var fore:Vector3=(Vector3(a.fore).slerp(Vector3(b.fore),t)+Vector3(side*.40,0.,0.)*sin(PI*t)).normalized()
  var hand:Vector3=(fore+Vector3(a.hand-a.fore).lerp(Vector3(b.hand-b.fore),t)).normalized()
  var palm:=transport_palm(a,b,hand,t)
  var radius:float=lerpf(float(a.radius),float(b.radius),t)
  var shoulder:Vector3=Vector3(out.shoulder)+now.x*side*width
  var wrist:Vector3=shoulder+now*(upper*links.x+fore*links.y)
  out.hands[i]=wrist+now*(hand*palm_length*.52+palm*radius)
  g.tool_axes.append(now*hand);g.tool_palms.append(now*palm);g.tool_poles.append(now*upper);g.tool_radii.append(radius)
 out.gait=g
 return out
