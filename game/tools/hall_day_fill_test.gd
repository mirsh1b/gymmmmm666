extends SceneTree
# Only the two actual roof banks. Shops, sun, global exposure, park light count untouched.
const Park=preload("res://workout_park.gd")
const District=preload("res://district_map.gd")
var checks:=0;var fails:=0
func ck(value:bool,msg:String)->void:
	checks+=1
	if not value:fails+=1;push_error(msg)
func _initialize()->void:call_deferred("run")
func run()->void:
	var p:=Park.new();p.rng.seed=192703;District.hall(p);District.shop(p,-1,"grocery");District.shop(p,1,"sports")
	p.set_visuals(1,0) # Preserve original low/medium fixed lighting budget.
	var halls:Array[OmniLight3D]=[];var shops:Array[OmniLight3D]=[]
	for l in p.get_children():
		if l is OmniLight3D:
			if l.omni_range>10:halls.append(l)
			else:shops.append(l)
	ck(halls.size()==2 and shops.size()==2 and p.hall_daylight_lamps.size()==2,"Exactly original two hall and two shop lights")
	var previous:=5.
	for i in 101:
		var night:=i*.01;p.set_night(night)
		for l in halls:
			ck(l.light_energy<=previous+.0001 and l.light_energy>=2.349 and l.light_energy<=4.151,"Smooth monotonic day-to-night gain")
			ck(not l.shadow_enabled and is_equal_approx(l.omni_range,12.) and is_equal_approx(l.omni_attenuation,.78),"No added shadow map, range or falloff")
		previous=halls[0].light_energy
	for l in halls:
		ck(is_equal_approx(l.light_energy,2.35) and l.light_color.is_equal_approx(Color("#ffeaca")),"Original nighttime energy and color; do not compound pooled night lamps")
	p.set_night(0.)
	for l in halls:
		var right:=absf(l.position.x-8.)<.001
		var expected:=Vector3(8. if right else -4.,4.,-12.5)
		ck(l.position.is_equal_approx(expected),"Preserve both aggregate ceiling bank positions; no reversal of front-face lighting")
		ck(is_equal_approx(l.light_energy,4.15) and l.light_color.is_equal_approx(Color("#fff1e0")),"Existing bank: day fill only")
	for l in shops:ck(not l in p.hall_daylight_lamps and is_equal_approx(l.light_energy,1.65) and l.light_color.is_equal_approx(Color("#ffeaca")),"No change to market or sports shop")
	print("HALL_DAY_FILL checks=",checks," errors=",fails," lamps=",halls.size(),"+",shops.size()," day=",halls[0].light_energy," night=2.35 low_additional_lights=0")
	p.free();quit(1 if fails else 0)
