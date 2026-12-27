extends RefCounted
## Lossless, verified runtime packaging of the licensed D7 derivative.
## Cache the scene, not player pose or save state; all athletes instantiate
## their own skeleton/morph state. The original source file is not included.
const PATH="res://assets/cz_d7/CZ_D7_runtime_candidate.glb.zst"
const PACKED_BYTES:=11007290
const RAW_BYTES:=20952900
const SHA256="3e53d71c070b76bcdac2a2d566ac0f40e8f4702e32f56c04f3673ebbfc4975ad"
static var cached:PackedScene

static func scene()->PackedScene:
	if cached!=null:return cached
	var packed:=FileAccess.get_file_as_bytes(PATH)
	if packed.size()!=PACKED_BYTES:
		push_error("D7 licensed resource missing or incomplete")
		return null
	var bytes:=packed.decompress(RAW_BYTES,FileAccess.COMPRESSION_ZSTD)
	var hash:=HashingContext.new();hash.start(HashingContext.HASH_SHA256);hash.update(bytes)
	if bytes.size()!=RAW_BYTES or hash.finish().hex_encode()!=SHA256:
		push_error("D7 licensed resource integrity failed")
		return null
	var doc:=GLTFDocument.new();var state:=GLTFState.new()
	if doc.append_from_buffer(bytes,"res://assets/cz_d7/",state)!=OK:
		push_error("D7 licensed model parse failed")
		return null
	var source:=doc.generate_scene(state)
	if source==null:
		push_error("D7 licensed model scene missing")
		return null
	var resource:=PackedScene.new()
	var result:=resource.pack(source)
	source.free()
	if result!=OK:
		push_error("D7 licensed model cache failed")
		return null
	cached=resource
	return cached
