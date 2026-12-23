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

## At high bulk the old authored targets moved an inner pectoral vertex
## farther OUT than its humeral neighbour. That collapsed a 20 mm neutral
## edge to 5 mm before any animation; perspective made the insertion look
## pinched in profile. Use one continuous bridge at the shared attachment,
## not a separate displaced shell for each side's largest bone influence.
static func bridge(p:Vector3,current:Vector3,amount:float)->Vector3:
	var x:=absf(p.x)
	if amount<0.24 or x<.105 or x>.239 or p.y<1.278 or p.y>1.454 or p.z<-.105 or p.z>.032:return current
	var region:=smoothstep(.105,.142,x)*(1.-smoothstep(.183,.239,x))
	region*=smoothstep(1.278,1.331,p.y)*(1.-smoothstep(1.402,1.454,p.y))
	region*=smoothstep(-.105,-.067,p.z)*(1.-smoothstep(-.012,.032,p.z))
	var lateral:=smoothstep(.119,.214,x)
	var growth:=clampf(amount/1.6,0,1)
	var span:=Vector3(signf(p.x)*(.046+.025*lateral),-.021-.012*lateral,.005-.006*lateral)
	return current.lerp(p+span*growth,0.82*region*smoothstep(.24,1.35,amount))
