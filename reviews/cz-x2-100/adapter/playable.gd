extends Node3D
## Selected CZ-03. Sole driver is the running AthleteBody's existing 44-bone rig.
## No second armature, player, or replacement animation player is kept.
const Model=preload("res://assets/cz_athlete/cz03_live.glb")
const SkinFX=preload("res://assets/cz_athlete/cz_skin.gdshader")
const Soft=preload("res://assets/cz_athlete/CZ_skin_soft_1k.png")
const Veins=preload("res://assets/cz_athlete/CZ_vascular_1k.png")
const Phys=preload("res://anatomical_physique.gd")
const Growth=preload("res://training_balance.gd")
const NAMES=["Chest","Back","Shoulders","Abdomen","Biceps","Triceps","Forearms","Legs"]
const VPalette=preload("res://assets/cz_athlete/volume_palette.gd")
const Relief=preload("res://assets/cz_athlete/CZ_region_relief_1k.png")
var tissue_adapter=preload("res://assets/cz_athlete/regional_tissue.gd").new()
var palette:VPalette
static var cached_skins:Dictionary={}
var parts:Array[MeshInstance3D]=[]
var morphs:Array[MeshInstance3D]=[]
var skin_fx:ShaderMaterial
var skin_surface:MeshInstance3D
var shorts:MeshInstance3D
var ready_for_live:=false
var last_signature:Array=[]
var region_values:Array=[]
var canonical_mass:=50.
var actual_fat:=12.
var continuous_fat:=0.
var board_skin_id:=-1
var skin_quality:=2
# Rest-profile witness for the two upper ribs and clavicular arc. Store native
# morph deltas at a reduced set of points rather than infer depth from weight.
var _thorax_idx:=PackedInt32Array()
var _thorax_uri:=0
var _thorax_base:=PackedFloat32Array()
var _thorax_deltas:Array=[]
var _thorax_key:=PackedFloat32Array()
var _thorax_front:=0.
var _thorax_shape_key:=PackedFloat32Array()
var _thorax_near:=PackedInt32Array()
var _thorax_shaped:=PackedFloat64Array()
var _thorax_dynamic:Array=[]
var _thorax_lo:=PackedFloat64Array()
var _thorax_hi:=PackedFloat64Array()
func pullup_thorax_depth()->float:
 if not is_instance_valid(skin_surface):return .14
 var m:=skin_surface.mesh as ArrayMesh
 if _thorax_uri!=m.get_instance_id():
  _thorax_uri=m.get_instance_id();_thorax_idx.clear();_thorax_base.clear();_thorax_deltas.clear();_thorax_key.clear()
  var a:=m.surface_get_arrays(0);var raw:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
  for j in raw.size():
   var v:=raw[j]
   if absf(v.x)<.22 and v.y>=1.28 and v.y<=1.47 and v.z<-.035:
    _thorax_idx.append(j);_thorax_base.append(-v.z)
  var rel:=m.blend_shape_mode==Mesh.BLEND_SHAPE_MODE_RELATIVE
  for t in m.surface_get_blend_shape_arrays(0):
   var pts:PackedVector3Array=t[Mesh.ARRAY_VERTEX];var ds:=PackedFloat32Array()
   for idx in _thorax_idx:ds.append(-pts[idx].z if rel else raw[idx].z-pts[idx].z)
   _thorax_deltas.append(ds)
  # Precompute true per-vertex bounds for the 0..1 transient channels. A
  # vertex whose upper bound is below ANY other vertex's lower bound cannot
  # be the maximum at this physique. No approximation or interval sampling.
  _thorax_shape_key.clear();_thorax_dynamic.clear();_thorax_hi.clear();_thorax_lo.clear()
  for j in _thorax_idx.size():
   var ids:=PackedInt32Array();var lo:=0.;var hi:=0.
   for k in range(9,_thorax_deltas.size()):
    var d:float=_thorax_deltas[k][j]
    if d!=0.:ids.append(k);lo+=minf(0.,d);hi+=maxf(0.,d)
   _thorax_dynamic.append(ids);_thorax_hi.append(hi);_thorax_lo.append(lo)
 var key:=PackedFloat32Array();var legal:=true
 for k in _thorax_deltas.size():
  var value:=skin_surface.get_blend_shape_value(k);key.append(value)
  if k>=9 and (value<0. or value>1.):legal=false
 if key==_thorax_key:return _thorax_front
 _thorax_key=key;var fixed:=key.slice(0,9)
 if fixed!=_thorax_shape_key:
  _thorax_shape_key=fixed;_thorax_shaped.resize(_thorax_idx.size());_thorax_near.clear();var floor_bound:=-INF
  for j in _thorax_idx.size():
   var depth:=float(_thorax_base[j])
   for k in fixed.size():depth+=float(_thorax_deltas[k][j])*float(key[k])
   _thorax_shaped[j]=depth;floor_bound=maxf(floor_bound,depth+_thorax_lo[j])
  for j in _thorax_idx.size():
   if _thorax_shaped[j]+_thorax_hi[j]>=floor_bound-.00000001:_thorax_near.append(j)
 _thorax_front=0.
 if legal:
  for j in _thorax_near:
   var depth:=_thorax_shaped[j]
   for k in _thorax_dynamic[j]:depth+=float(_thorax_deltas[k][j])*float(key[k])
   _thorax_front=maxf(_thorax_front,depth)
 else:
  # Defensive fallback for unbounded transient authoring input.
  for j in _thorax_idx.size():
   var depth:=_thorax_shaped[j]
   for k in range(9,key.size()):depth+=float(_thorax_deltas[k][j])*float(key[k])
   _thorax_front=maxf(_thorax_front,depth)
 return _thorax_front

func select_groom(style:int,covered:bool,other:MeshInstance3D)->void:
 var own:=style==2 and not covered
 for n in ["CZHair","CZHairCap"]:
  var groom:=get_node_or_null(NodePath(n)) as MeshInstance3D
  if is_instance_valid(groom):groom.visible=own
 if is_instance_valid(other):other.visible=style!=0 and not own and not covered and other.mesh!=null

func attach_to(host:Node)->bool:
 name="CZ03Playable"
 host.add_child(self)
 var instance:Node=Model.instantiate()
 # Asset transforms are unit in the game rest frame; glTF bind names CZBnn
 # explicitly identify the production index even when importer reorders slots.
 for value in instance.find_children("*","MeshInstance3D",true,false):
  var source:=value as MeshInstance3D
  if not source.mesh or not source.skin:continue
  var key:=source.skin.get_instance_id()
  var bound:Skin=cached_skins.get(key)
  var known:=is_instance_valid(bound)
  if not known:bound=Skin.new()
  if not is_instance_valid(palette):
   palette=VPalette.new();add_child(palette);palette.configure(host.rig,source.skin)
  for i in source.skin.get_bind_count():
   var label:=String(source.skin.get_bind_name(i))
   if not label.begins_with("CZB"):push_error("Unexpected CZ bind "+label);instance.free();return false
   var dest:=int(label.substr(3))
   if dest<0 or dest>=VPalette.COUNT:push_error("Missing CZ bone "+label);instance.free();return false
   if not known:bound.add_bind(dest,source.skin.get_bind_pose(i))
  if not known:cached_skins[key]=bound
  var live:=MeshInstance3D.new();live.name=source.name;live.mesh=source.mesh;add_child(live)
  live.skin=bound;live.skeleton=live.get_path_to(palette)
  live.custom_aabb=AABB(Vector3(-2,-1,-2),Vector3(4,5,4));parts.append(live)
  if live.get_blend_shape_count()==9:morphs.append(live)
  if live.name=="CZSkin":
   skin_surface=live
   tissue_adapter.attach(live)
   var mat:=live.get_active_material(0) as BaseMaterial3D
   if mat and mat.albedo_texture:
    skin_fx=ShaderMaterial.new();skin_fx.shader=SkinFX
    skin_fx.set_shader_parameter("skin_colour",mat.albedo_texture)
    skin_fx.set_shader_parameter("soft_colour",Soft)
    skin_fx.set_shader_parameter("norm_map",mat.normal_texture)
    skin_fx.set_shader_parameter("orm_map",mat.roughness_texture if mat.roughness_texture else mat.ao_texture)
    skin_fx.set_shader_parameter("veins",Veins)
    skin_fx.set_shader_parameter("region_relief",Relief)
    live.set_surface_override_material(0,skin_fx)
  elif live.name=="CZBriefs":shorts=live
 instance.free()
 ready_for_live=parts.size()==9 and morphs.size()==2 and is_instance_valid(skin_surface) and is_instance_valid(skin_fx)
 if not ready_for_live:push_error("Incomplete CZ character: %s %s %s"%[parts.size(),morphs.size(),skin_surface]);return false
 # Leave the actual gear and tracks on the authoritative rig, don't draw two bodies.
 host.body.layers=0;host.body.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 for child in host.head_accessories.get_children():
  if child!=host.cosmetic_head and child is Node3D:child.visible=false
 return true
# Calibrated against the final retargeted physical mesh, not the donor before rebinding.
static func litres(w:float,u:float)->float:
 return 43.1871299707097+u*(10.1795797526801+u*(1.9750513029058+-0.0005328371752*u))+w*(51.0859481072551+u*(6.3876646377870+-0.0690044005835*u)+w*(20.2551326947791+-0.2240223332341*u+-0.4276539559716*w))
static func mass_key(kg:float,fp:float,stature:float)->float:
 var u:=(fp-12.)/14.;var fraction:=fp*.01
 var liters:=kg*(fraction/.9+(1.-fraction)/1.1)/pow(stature,3.)
 var lo:=-.8;var hi:=1.7
 for i in 28:
  var mid:=(lo+hi)*.5
  if litres(mid,u)<liters:lo=mid
  else:hi=mid
 return (hi+lo)*.5
const Volume=preload("res://assets/cz_athlete/volume.gd")
static func regional_mass_key(kg:float,fp:float,stature:float,offsets:Array)->float:
 var u:=(fp-12.)/14.;var fraction:=fp*.01
 var liters:=kg*(fraction/.9+(1.-fraction)/1.1)/pow(stature,3.)
 var v0:=Volume.liters(0.,u,offsets);var vp:=Volume.liters(1.,u,offsets);var vm:=Volume.liters(-1.,u,offsets);var v2:=Volume.liters(2.,u,offsets)
 var q2:=(vp+vm)*.5-v0;var even:=(vp-vm)*.5
 var q3:=(v2-v0-4.*q2-2.*even)/6.;var q1:=even-q3
 var lo:=-1.25;var hi:=2.5
 for i in 28:
  var m:=(hi+lo)*.5
  if v0+m*(q1+m*(q2+m*q3))<liters:lo=m
  else:hi=m
 return .5*(lo+hi)
func appearance(p:Dictionary,g:Array,stature:float,identity:int,allow_veins:bool=true)->void:
 if not ready_for_live or g.size()!=6 or p.is_empty():return
 var fp:=float(p.get("fat",14.));var reg:=Phys.region_values(p);var mass:=Growth.body_mass(g)
 var signature:Array=[mass,fp,reg,stature,identity,p.get("tone",0),allow_veins,skin_quality]
 if signature==last_signature:return
 last_signature=signature.duplicate(true);canonical_mass=mass;actual_fat=fp
 # This rendering function accepts true 5–26 from the authoritative appearance;
 # it does not report simulated fat to UI or rewrite an older save.
 var u:=(clampf(fp,5.,26.)-12.)/14.;continuous_fat=u
 var mean:=0.
 for r in reg:mean+=float(r)/8.
 var offsets:Array=[]
 for i in 8:offsets.append((float(reg[i])-mean)*.48)
 var fit:=regional_mass_key(mass,clampf(fp,5.,26.),stature,offsets)
 region_values.clear()
 for i in 8:region_values.append(fit+float(offsets[i]))
 for mi in morphs:
  for i in mi.get_blend_shape_count():
   var nm:=String(mi.mesh.get_blend_shape_name(i));var n:=NAMES.find(nm)
   if n>=0:mi.set_blend_shape_value(i,region_values[n])
   elif nm=="Adipose":mi.set_blend_shape_value(i,u)
 if skin_fx:
  var build:=clampf(mass_key(mass,12.,1.),0.,1.15)
  skin_fx.set_shader_parameter("abdominal_detail",clampf(.09+.70*clampf(float(reg[3]),0.,1.4)+.20*build-.36*u,.06,.98))
  skin_fx.set_shader_parameter("local_detail",clampf(.13+.72*build-.23*u,.06,.94))
  skin_fx.set_shader_parameter("vascularity",clampf(.94*build-.25-.64*u,0.,.82) if allow_veins else 0.)
  var tint:Vector3=Phys.TONES[clampi(int(p.get("tone",2)),0,7)];skin_fx.set_shader_parameter("tone",tint)
  skin_fx.set_shader_parameter("detail_level",skin_quality)
