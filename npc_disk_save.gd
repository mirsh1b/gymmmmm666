extends RefCounted
# Only detached snapshot data and absolute paths are passed to this worker.
static func write(target: String,data: Dictionary) -> void:
	var f:=FileAccess.open(target+".tmp",FileAccess.WRITE)
	if f==null:
		return
	f.store_string(JSON.stringify(data))
	f.close()
	DirAccess.rename_absolute(target+".tmp",target)
