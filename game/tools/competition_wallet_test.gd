extends SceneTree
const Wallet=preload("res://economy.gd")
func _initialize()->void:
	var e:=Wallet.new()
	assert(e.balance==200)
	assert(e.award_training(500,20,false)==0 and e.award_sport_match("a","win",900)==0 and e.award_achievements({"0:0:0":50})==0 and e.balance==200)
	for rank in range(3):
		for pos in range(1,5):
			var id:=rank*4+pos
			var prize:=e.award_competition(id,rank,pos,1.0)
			assert(prize==(int(Wallet.PURSES[rank][pos-1]) if pos<=3 else 12))
			assert(e.award_competition(id,rank,pos,1.0)==0)
	assert(e.award_competition(13,0,1,0)==0 and e.award_competition(13,0,1,NAN)==0)
	var other:=Wallet.new();other.restore(e.snapshot(),{},[0,0,0,0],0)
	assert(other.balance==e.balance and other.award_competition(1,2,1,20.0)==0)
	print("Competition-only wallet: start, 12 tier/finish amounts, replay and save OK");quit()
