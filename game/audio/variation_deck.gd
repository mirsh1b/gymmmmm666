extends RefCounted
## Per-family shuffle deck. Never repeat the last take across a shuffle
## boundary; all available takes are played before any is reused.
var bags:Dictionary={}
var previous:Dictionary={}
func next(key:String,size:int,rng:RandomNumberGenerator)->int:
	if size<=1:return 0
	var bag:Array=bags.get(key,[])
	if bag.is_empty():
		for i in size:bag.append(i)
		for j in range(size-1,0,-1):
			var k:=rng.randi_range(0,j)
			var tmp:int=bag[j];bag[j]=bag[k];bag[k]=tmp
		if bag[-1]==previous.get(key,-1):
			var tmp:int=bag[0];bag[0]=bag[-1];bag[-1]=tmp
	var choice:int=bag.pop_back()
	bags[key]=bag;previous[key]=choice
	return choice
