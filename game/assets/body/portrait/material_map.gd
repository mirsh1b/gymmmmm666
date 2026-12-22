extends RefCounted
# Imported PCK textures and raw developer source share one data/mip path.
static func read(path: String,fallback: Color,normal: bool=false) -> Texture2D:
	var texture: Texture2D=load(path) as Texture2D if ResourceLoader.exists(path) else null
	var pixels: Image=texture.get_image() if is_instance_valid(texture) else null
	if pixels!=null and pixels.is_compressed() and pixels.decompress()!=OK:
		pixels=null
	# Source launches may start before the editor imported PNGs. Preserve
	# real material data there too. Exported PCKs normally load the remap above.
	if (pixels==null or pixels.is_empty()) and FileAccess.file_exists(path):
		pixels=Image.load_from_file(path)
	if pixels==null or pixels.is_empty():
		push_warning("Missing skin PBR texture: "+path)
		pixels=Image.create(4,4,false,Image.FORMAT_RGBA8)
		pixels.fill(fallback)
	if not pixels.has_mipmaps():
		pixels.generate_mipmaps(normal)
	return ImageTexture.create_from_image(pixels)
