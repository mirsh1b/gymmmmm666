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

static func remove_if_present(path: String) -> Error:
	if not FileAccess.file_exists(path):
		return OK
	return DirAccess.remove_absolute(path)

static func restore_backup(target: String,backup: String) -> void:
	if FileAccess.file_exists(target) or read(backup)==null:
		return
	var restore_tmp: String=target+".restore.tmp"
	var err:=remove_if_present(restore_tmp)
	if err==OK:
		err=DirAccess.copy_absolute(backup,restore_tmp)
	if err==OK and read(restore_tmp)!=null:
		err=DirAccess.rename_absolute(restore_tmp,target)
	if err!=OK:
		remove_if_present(restore_tmp)

static func write(target: String,data: Dictionary) -> Error:
	var parent: String=target.get_base_dir()
	if not DirAccess.dir_exists_absolute(parent):
		var directory_error:=DirAccess.make_dir_recursive_absolute(parent)
		if not DirAccess.dir_exists_absolute(parent):
			return report(target,directory_error)
	var tmp: String=target+".tmp"
	var backup: String=target+".bak"
	var backup_tmp: String=target+".bak.tmp"
	var f:=FileAccess.open(tmp,FileAccess.WRITE)
	if f==null:
		return report(target,FileAccess.get_open_error())
	var payload: String=JSON.stringify(data,"",true,true)
	f.store_string(payload)
	f.flush()
	f.close()
	if FileAccess.get_file_as_string(tmp)!=payload or read(tmp)==null:
		return report(target,ERR_FILE_CORRUPT)

	# Windows cannot reliably rename over an existing destination. Build and
	# verify a replacement backup first; the current primary remains intact
	# until that backup is safely in place.
	if read(target)!=null:
		var err:=remove_if_present(backup_tmp)
		if err!=OK:
			return report(target,err)
		err=DirAccess.copy_absolute(target,backup_tmp)
		if err!=OK:
			return report(target,err)
		if read(backup_tmp)==null:
			remove_if_present(backup_tmp)
			return report(target,ERR_FILE_CORRUPT)
		err=remove_if_present(backup)
		if err!=OK:
			remove_if_present(backup_tmp)
			return report(target,err)
		err=DirAccess.rename_absolute(backup_tmp,backup)
		if err!=OK:
			return report(target,err)

	# Remove the old primary only after the backup is verified. If the final
	# rename fails, the last good checkpoint remains recoverable from .bak.
	var err:=remove_if_present(target)
	if err!=OK:
		return report(target,err)
	err=DirAccess.rename_absolute(tmp,target)
	if err!=OK:
		restore_backup(target,backup)
		return report(target,err)
	return OK
