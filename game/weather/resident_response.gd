extends RefCounted
## Only a normal leisure decision may choose public shelter. No new NPC phase,
## network fields, teleports, despawns or interruption of an ongoing activity.
const District=preload("res://district_map.gd")
const DESTINATIONS:=[Vector3(0,0,-10.65),Vector3(-11.8,0,19),Vector3(11.8,0,19)]

static func shelter_point(point:Vector3,id:int,breaks:int,mode:int) -> Variant:
	if mode!=1 or District.sheltered_at(point) or posmod(id+breaks,3)==0: return null
	var near:Vector3=DESTINATIONS[0]
	for dest:Vector3 in DESTINATIONS:
		if point.distance_squared_to(dest)<point.distance_squared_to(near): near=dest
	# Different waiting positions keep doorways clear and avoid one pile of actors.
	return near+Vector3((posmod(id,3)-1)*0.82,0,(posmod(id/3,3)-1)*0.76)

static func try_break(crowd,i:int,duration:float) -> bool:
	var game:Node=crowd.owner_game
	if not is_instance_valid(game) or not "yard" in game or not is_instance_valid(game.yard): return false
	var a:Dictionary=crowd.agents[i]
	var dest:Variant=shelter_point(a.pos,i,int(a.life.breaks),game.yard.weather.mode)
	if dest==null: return false
	# social_route performs normal navigation and rejects blocked goals.
	return crowd.social_route(i,dest,"lookaround",clampf(duration+3.0,5.0,18.0))
