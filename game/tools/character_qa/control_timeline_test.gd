extends SceneTree
# Preflight the inputs driving the rendered films. This is not a GPU assertion.
const Timeline=preload("res://tools/character_qa/control_timeline.gd")
var bad:=0
func _initialize()->void:call_deferred("run")
func run()->void:
	for growth in [.0,1.6]:
		var g:Array=[growth,growth,growth,growth,growth,growth]
		for row in [[0,0,0,0,0],[0,0,1,0,0],[0,1,0,0,0],[0,0,2,0,0],[0,0,0,15,0],[0,0,0,15,89],[0,0,0,35,99],[1,0,0,0,0],[1,3,0,0,0],[1,0,0,0,88],[2,0,0,0,0],[4,0,0,0,0],[4,1,0,0,0],[5,0,0,0,0],[5,1,0,0,0],[5,2,0,15,0],[5,3,0,0,0],[5,4,0,0,0],[9,0,0,0,0]]:
			var data:=Timeline.record(row[0],row[1],row[2],row[3],g,row[4])
			var is_hold:bool=row[0] in [4,9] or (row[0]==5 and row[1] in [3,4])
			var ok:bool=data.frames.size()>=20 and (bool(data.failed) if row[4]>=95 else (data.frames.size()>138 and (int(data.rep)==1 or int(data.rep)==0 and data.frames.size()==330) if row[4]>85 else (float(data.best)>.5 if is_hold else int(data.rep)==1)))
			if row[0]==1 and row[1]==0:
				var ratio:float=data.frames[0][3]
				if row[4]>=85:ok=ok and ratio<1.6
				else:ok=ok and ratio>1.65
				print("PUSH_RIG_FORCE fatigue=",row[4]," ratio=",ratio," growth=",growth)
			print("TIMELINE ",row," growth=",growth," n=",data.frames.size()," rep=",data.rep," hold=",data.best," failed=",data.failed)
			if not ok:bad+=1;push_error("Unexpected controller outcome: "+str(row)+" growth "+str(growth))
	quit(0 if bad==0 else 1)
