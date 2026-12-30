extends SceneTree
# Original #771 authored records captured independently before batch upload:
# 4868 transforms/colors/flags. Exactly 26 stage-only signatures are approved.
# The same actual production _ready() runs on the subclass; no geometry
# reconstruction from stage code can disguise changes to existing assets.
const C=preload("res://tools/stage_registry_contract.gd")
const LEGACY="db64d7336fd16e738653d81d9c77fce6c76ae56d27b999176beae70980a921eb"
const ADDITIONS=[
 "05753d18245fc3efaad6c1d83927ea53c236cd3d2026c989fc6ac23ea9a6a662",
 "0694df26b7770dd3c7c6531ffbe80e9cb0f708c978f1a978143badb916872fa0",
 "16dbf56765d6109d65a4d19a3c6e5ac1bd82c85a2897ff2099878f01013b65e0",
 "30c41d64392e8bb8a5114025e5d6f43dffa2999bd41c0b099858b7c1c89594d7",
 "31c2b89c99f1c3383760b60e8d10ecde3fa42c8b4006ab36ad6dbf56e45861eb",
 "3c5e9901484a07f1556c85fd6a5c281547afeff5dcfcd36cd4eed7880b1703f4",
 "4566d248c6a89afa312f6a43cc183faa73267b428d58371d0a3bbdabfdae5bf0",
 "466369e9c344509a4613a72786e422e50df80775383fe2d357994263a7cad124",
 "6500bf1bc037d0667827eea40854cb957bdd36c04ebe946a325df7266b99dfcc",
 "6e6a4182d5867dd7b75cb108c34a7c58f7a5f4d931a405f02e2e21a283b77ecf",
 "77b2ba795ef3f9da91ca6eb0a7f656fdf6e7195b95a534e698e8ef0253c206cc",
 "89fcddd1cd832943a10d9f54b9d9e708327d356d8717302905d419a64bb4239d",
 "8a322d69e42321e2b9a39bd005ddb5967e101e63529bc3103521bbccea83cbc8",
 "9941db9c3b20aaa12f0dd12298764e67359d425c62e72633d917455cb48a049f",
 "995635036e68f4456a69e50b4110dee52d5ec1ab7f204f3c9afcc675d86b9e5e",
 "99e928bdb16c00627029f0c87fb83277d4450828b632f456a86b1f76545964a8",
 "a6e95112fe8542629cac6f613d3d646b7d99b256ddc06906345e61762d9558ca",
 "b0ee2e4cfca26b47d140462dd5e350be929d009c8ddba233736f64f5f9db6373",
 "b65a0e18339076b0b6853b9e85e273d5178240942e81c408a14a0bde2cd5e1db",
 "c7cf00bd9e92354429864d5dfd428d9696e7e0c199a32849b081cb9bc90c30b9",
 "c902073ec4c29081888a313bc1e87f3010bad48c78d35f921e147642f12d4c97",
 "d7fdd8a72f807d740d50637f852efee22d210e6128fab6f4a2efa636075ecad0",
 "e21e4f67684e374e4d12a673a353b8fed561571dec5baf8954d8d80bc7c5da4c",
 "f28514499fc94b88e4b0d2b5363900c5fc9f565b6deba63778c7df95c81b4913",
 "f482b404ae09b2db862127e76d0f56b03eac56996b4256c791baf00f35d209c9",
 "f9d36b6b932e6546f45cb7610754a5f519be224d78a66184268920e828099001",
]
class Witness:
 extends "res://workout_park.gd"
 var captured:Dictionary={}
 func flush_batches()->void:
  captured=batches.duplicate(true)
  super.flush_batches()
func _initialize()->void:call_deferred("go")
func go()->void:
 var p:=Witness.new();root.add_child(p)
 var sigs:Array[String]=[]
 for key in p.captured:
  for entry in p.captured[key]:sigs.append(C.digest([key,entry]))
 var bad:=0
 if sigs.size()!=4894 or p.instance_count!=5518 or p.render_batches.size()!=240 or not C.valid(p):bad+=1
 for extra in ADDITIONS:
  if sigs.count(extra)!=1:bad+=1
  else:sigs.erase(extra)
 sigs.sort()
 if sigs.size()!=4868 or C.digest(sigs)!=LEGACY:bad+=1
 print("POSE_GEOMETRY legacy_records=",sigs.size()," actual_approved_additions=",ADDITIONS.size()," batches=",p.render_batches.size()," instances=",p.instance_count," digest=",C.digest(sigs)," errors=",bad)
 p.free();await process_frame;quit(0 if bad==0 else 1)
