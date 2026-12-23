extends RefCounted
## Transfer a small amount of dual-weight anterior axilla back to the ribs
## during arm raises. Never add a fifth influence, exchange left/right bones
## or move a joint. The crease follows the actual vertex strip, not a decal.
static func adjust(p:Vector3,row:Array)->Array:
	var x:=absf(p.x)
	if x<0.094 or x>0.253 or p.y<1.272 or p.y>1.458 or p.z>0.012:return row
	var trunk_i:=-1;var arm_i:=-1
	var upper:=2 if p.x<0 else 8
	for j in 4:
		if row[4+j]<=0:continue
		if row[j]==0:trunk_i=j
		elif row[j]==upper:arm_i=j
	if trunk_i<0 or arm_i<0:return row
	var gate:=smoothstep(1.272,1.317,p.y)*(1.-smoothstep(1.41,1.458,p.y))*(1.-smoothstep(-.068,.012,p.z))
	var line_x:=.159-.29*(p.y-1.33)
	var near:=exp(-pow((x-line_x)/.043,2))
	var amount:=float(row[4+arm_i])*.24*gate*near
	if amount<0.005:return row
	var next:=row.duplicate()
	next[4+trunk_i]=float(next[4+trunk_i])+amount;next[4+arm_i]=float(next[4+arm_i])-amount
	return next
