extends RefCounted
# Only detached snapshot data and absolute paths are passed to this worker.
# Keep the last readable snapshot if a replacement is interrupted.
static func read(target: String) -> Variant:
	if not FileAccess.file_exists(target):
		return null
	var parser:=JSON.new()
	if parser.parse(FileAccess.get_file_as_string(target))!=OK:
		return null
	var value: Variant=parser.data
	if value is Array and not value.is_empty():
		return value
	if value is Dictionary and value.get("profiles") is Array and value.get("checkpoint") is Array and not value.profiles.is_empty():
		return value
	return null

static func report(target: String,err: Error) -> Error:
	if err!=OK:
		push_warning("NPC checkpoint write failed: "+target+" · "+error_string(err))
	return err

static func write(target: String,data: Dictionary) -> Error:
	var tmp: String=target+".tmp"
	var f:=FileAccess.open(tmp,FileAccess.WRITE)
	if f==null:
		return report(target,FileAccess.get_open_error())
	var payload: String=JSON.stringify(data)
	f.store_string(payload)
	f.flush()
	f.close()
	if FileAccess.get_file_as_string(tmp)!=payload or read(tmp)==null:
		return report(target,ERR_FILE_CORRUPT)
	# Copy (do not move) the readable primary before replacing it.
	if read(target)!=null:
		var backup_tmp: String=target+".bak.tmp"
		var err: Error=DirAccess.copy_absolute(target,backup_tmp)
		if err!=OK:
			return report(target,err)
		err=DirAccess.rename_absolute(backup_tmp,target+".bak")
		if err!=OK:
			return report(target,err)
	return report(target,DirAccess.rename_absolute(tmp,target))
