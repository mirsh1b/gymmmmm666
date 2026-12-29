extends RefCounted
# The existing 2.42 m bar has 510 mm of exposed stock per side, starting at
# |x|=.700. Reserve the final 30 mm for the retaining collar. Nominals and
# physical disk widths are unchanged; capacity follows occupied length.
const BAR=20.0
const BAR_LENGTH=2.42
const SLEEVE_START_MM=700
const COLLAR_MM=30
const SLEEVE_MM=480
const GAP_MM=4
const VALUES=[1.25,2.5,5.0,10.0,15.0,20.0,25.0,30.0,35.0,40.0,50.0]
const RADII=[0.065,0.085,0.115,0.15,0.18,0.225,0.225,0.245,0.26,0.275,0.29]
const WIDTHS=[0.014,0.018,0.024,0.033,0.042,0.052,0.060,0.068,0.075,0.081,0.088]
const COLORS=["#9a9ea3","#414951","#deded7","#367c58","#d3ae3a","#365caa","#c34338","#774d9f","#99643c","#4d787e","#282d34"]
# Derived maxima independently recomputed by sleeve_capacity_test.gd.
const MAX_PAIRS=26 # 26 × 14 + 25 × 4 = 464 mm; 27 require 482 mm.
const MAX_TOTAL=525.0 # 5 × 50 + 2.5 per side; 478 mm.
const INITIAL_PAIRS=5 # lazy visual allocation: do not multiply all resident nodes.
# These are the only holes in the 2.5 kg sequence under the measured widths.
# The independent test enumerates every possible total and catches any stale values.
const IMPOSSIBLE_WEIGHTS=[497.5,507.5,512.5,515.0,517.5]

static func total(stack:Array)->float:
	var result:=BAR
	for value in stack:result+=float(value)*2.0
	return result

static func used_mm(stack:Array)->int:
	var length:=0
	for value in stack:
		if not (value is int or value is float) or not is_finite(float(value)):return SLEEVE_MM+1
		var id:=VALUES.find(float(value))
		if id<0:return SLEEVE_MM+1
		if length>0:length+=GAP_MM
		length+=roundi(float(WIDTHS[id])*1000.)
	return length

static func valid(stack:Variant)->bool:
	return stack is Array and stack.size()<=MAX_PAIRS and used_mm(stack)<=SLEEVE_MM

static func matches(stack:Variant,weight:float)->bool:
	return valid(stack) and is_equal_approx(total(stack),weight)

static func representable(weight:float)->bool:
	return is_finite(weight) and weight>=BAR and weight<=MAX_TOTAL and is_equal_approx(weight/2.5,roundf(weight/2.5)) and not IMPOSSIBLE_WEIGHTS.has(weight)

static func next_weight(weight:float,direction:int)->float:
	if direction not in [-1,1]:return weight
	var target:=clampf(snappedf(weight,2.5)+float(direction)*2.5,BAR,MAX_TOTAL)
	while not representable(target):target+=2.5*direction
	return target

# Preserve the legacy minimum-count decomposition whenever it fits; a second
# exact minimum-width decomposition resolves heavier totals. Never silently
# produce a stack for an impossible weight: legacy/damaged saves may clamp
# downward; every valid new selection has already passed representable().
static func for_weight(weight:float)->Array:
	var target:=clampi(roundi((weight-BAR)/2.5) if is_finite(weight) else 0,0,roundi((MAX_TOTAL-BAR)/2.5))
	while not representable(BAR+2.5*float(target)):target-=1
	var by_count:Array=[[]]
	var by_length:Array=[[]]
	var lengths:Array=[0]
	for n in range(1,target+1):
		var count_choice:Array=[]
		var width_choice:Array=[]
		var count:=1000
		var width:=100000
		for i in range(VALUES.size()-1,-1,-1):
			var units:=roundi(float(VALUES[i])/1.25)
			if units>n:continue
			if n==units or not by_count[n-units].is_empty():
				var previous:Array=by_count[n-units]
				if previous.size()+1<count:
					count_choice=previous.duplicate();count_choice.append(float(VALUES[i]));count=count_choice.size()
			var length:=int(lengths[n-units])+roundi(float(WIDTHS[i])*1000.)+(GAP_MM if n>units else 0)
			if length<width:
				width_choice=by_length[n-units].duplicate();width_choice.append(float(VALUES[i]));width=length
		by_count.append(count_choice);by_length.append(width_choice);lengths.append(width)
	var result:Array=by_count[target] if valid(by_count[target]) else by_length[target]
	result.sort();result.reverse()
	return result

static func restore(saved:Variant,weight:float)->Array:
	return saved.duplicate() if matches(saved,weight) else for_weight(weight)

static func can_add(stack:Array,value:float)->bool:
	if not valid(stack) or not VALUES.has(value):return false
	var id:=VALUES.find(value)
	return used_mm(stack)+(GAP_MM if not stack.is_empty() else 0)+roundi(float(WIDTHS[id])*1000.)<=SLEEVE_MM

static func format_stack(stack:Array)->String:
	if stack.is_empty():return "Пустой гриф"
	# Compact repeated nominals so 26 small pairs do not overflow the HUD.
	var names:=PackedStringArray()
	if stack.size()>8:
		var counts:Dictionary={}
		for value in stack:counts[value]=int(counts.get(value,0))+1
		for value in counts:names.append((str(counts[value])+"×" if int(counts[value])>1 else "")+str(value))
		return " + ".join(names)+" кг / сторона"
	var i:=0
	while i<stack.size():
		var j:=i+1
		while j<stack.size() and stack[j]==stack[i]:j+=1
		names.append((str(j-i)+"×" if j-i>1 else "")+str(stack[i]))
		i=j
	return " + ".join(names)+" кг / сторона"

static func layout(nodes:Array,stack:Array)->void:
	if nodes.is_empty() or not valid(stack):return
	# Create extra symmetric pairs only when the selected physical load needs
	# them. Hidden initial meshes stay at the original 10 per athlete.
	var per_side:=floori(float(nodes.size())/2.0)
	var root_node:Node=nodes[0].get_parent()
	while per_side<stack.size():
		for side in range(2):
			var extra:=MeshInstance3D.new()
			root_node.add_child(extra);extra.rotation_degrees.z=90
			if side==0:nodes.insert(per_side,extra)
			else:nodes.append(extra)
		per_side+=1
	for side in range(2):
		var cursor:=float(SLEEVE_START_MM)/1000.
		for i in range(per_side):
			var node:MeshInstance3D=nodes[side*per_side+i]
			node.visible=i<stack.size()
			if node.visible:
				var id:=VALUES.find(float(stack[i]))
				var width:=float(WIDTHS[id])
				preload("res://stock_iron_mesh.gd").plate(node,float(RADII[id]),width,float(stack[i]),Color(COLORS[id]))
				node.position.x=(-1.0 if side==0 else 1.0)*(cursor+width*0.5)
				cursor+=width+float(GAP_MM)/1000.
