extends RefCounted
# Each slot is isolated. Store path is injectable for headless tests.
const LEGACY_DIR = "user://workout_saves"
const LEGACY_PATH = "user://workout_save.json"
const SLOT_COUNT = 4
const Genetics = preload("res://genetics.gd")
var directory: String
var legacy: String

static func persistent_directory() -> String:
	# Keep native saves outside the install folder and Godot project cache.
	# LocalAppData survives game updates, archive replacement and reinstalls.
	if not OS.has_feature("web") and OS.get_name()=="Windows":
		var local_app_data:=OS.get_environment("LOCALAPPDATA")
		if not local_app_data.is_empty():
			return local_app_data.path_join("Dvor").path_join("Profiles")
	if OS.has_feature("web"):
		return "user://workout_saves"
	return OS.get_user_data_dir().path_join("Dvor").path_join("Profiles")

func _init(path: String = "", legacy_path: String = LEGACY_PATH) -> void:
	directory = persistent_directory() if path.is_empty() else path
	legacy = legacy_path

func valid_slot(slot: int) -> bool:
	return slot >= 0 and slot < SLOT_COUNT

static func clean_nickname(value: Variant) -> String:
	if not value is String:
		return ""
	var result := ""
	var last_space := true
	for character in value:
		var code: int = character.unicode_at(0)
		if code==32 or code==9:
			if not last_space and not result.is_empty():
				result+=" "
			last_space=true
		elif code>=32 and code!=127 and code not in [10,11,12,13,47,92]:
			result+=character
			last_space=false
	return result.strip_edges().left(18)

static func valid_nickname(value: Variant) -> bool:
	if not value is String:
		return false
	var cleaned := clean_nickname(value)
	return cleaned.length()>=2 and cleaned.length()<=18 and cleaned==value.strip_edges()

# Offline stores are durable as soon as write_slot returns. Online stores
# override this contract to wait for the server or rely on their local journal.
func wait_for_saves(_error_revision: int, _timeout_ms: int = 10000) -> bool:
	return true

func has_pending_local_backups() -> bool:
	return false

func path_for(slot: int) -> String:
	return directory.path_join("slot_%d.json" % (slot + 1))

func ensure_directory() -> Error:
	var absolute := ProjectSettings.globalize_path(directory)
	if DirAccess.dir_exists_absolute(absolute):
		return OK
	var err := DirAccess.make_dir_recursive_absolute(absolute)
	return OK if DirAccess.dir_exists_absolute(absolute) else err

func read_document(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var raw := file.get_as_text()
	file.close()
	# Invalid primary files are an expected recovery case. Use the parser's
	# return code so a valid backup can load without spurious engine errors.
	var parser := JSON.new()
	if parser.parse(raw) != OK:
		return {}
	var data: Variant=parser.data
	if not data is Dictionary:
		return {}
	if data.has("nickname") and not valid_nickname(data.get("nickname")):
		return {}
	# Reject a truncated or unrelated document, while accepting old saves.
	for key in ["strength", "endurance"]:
		var values = data.get(key, [])
		if not values is Array or values.size() != 6:
			return {}
		for value in values:
			if not (value is float or value is int) or not is_finite(float(value)) or float(value) <= 0.0:
				return {}
	if data.has("height_cm") and not Genetics.valid(data.height_cm):
		return {}
	# Optional arrays from a damaged save must not crash the game on load.
	for key in ["fatigue", "growth", "recent_dose"]:
		if data.has(key):
			var values = data[key]
			if not values is Array or values.size() != 6:
				return {}
			for value in values:
				if not (value is float or value is int) or not is_finite(float(value)):
					return {}
				if float(value) < 0.0:
					return {}
	for key in ["training", "deaths", "bench_weight", "squat_weight", "grip_strength", "grip_endurance", "grip_fatigue", "explosive_power", "power_fatigue", "recent_grip", "recent_power"]:
		if data.has(key):
			var value = data[key]
			if not (value is int or value is float) or not is_finite(float(value)):
				return {}
	if data.has("records"):
		if not data["records"] is Dictionary:
			return {}
		for key in data["records"]:
			var value = data["records"][key]
			if not (value is int or value is float) or not is_finite(float(value)):
				return {}
	return data

func read_slot(slot: int) -> Dictionary:
	if not valid_slot(slot):
		return {}
	var path := path_for(slot)
	var data := read_document(path)
	if not data.is_empty():
		return data
	var backup:=read_document(path + ".bak")
	if not backup.is_empty():
		return backup
	# First save can be interrupted before its final atomic rename.
	return read_document(path + ".tmp")

func occupied(slot: int) -> bool:
	if not valid_slot(slot):
		return false
	var path := path_for(slot)
	return FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak") or not read_document(path+".tmp").is_empty()

func remove_file(path: String) -> Error:
	if not FileAccess.file_exists(path):
		return OK
	return DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

func rename_file(from: String, to: String) -> Error:
	return DirAccess.rename_absolute(ProjectSettings.globalize_path(from), ProjectSettings.globalize_path(to))

func write_document(path: String, data: Dictionary) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var payload := JSON.stringify(data,"",true,true)
	file.store_string(payload)
	file.flush()
	var err := file.get_error()
	file.close()
	# Verify the persisted bytes instead of rejecting an otherwise valid
	# write because of platform-dependent end-of-file status.
	var written := FileAccess.get_file_as_string(path)
	if written == payload:
		return OK
	return err if err != OK else ERR_FILE_CANT_WRITE

func write_slot(slot: int, data: Dictionary) -> Error:
	if not valid_slot(slot):
		return ERR_INVALID_PARAMETER
	var err := ensure_directory()
	if err != OK:
		return err
	var path := path_for(slot)
	var tmp := path + ".tmp"
	var backup := path + ".bak"
	var primary:=read_document(path)
	var prior: Dictionary=primary if not primary.is_empty() else read_document(backup)
	if prior.is_empty():
		# Do not truncate the only valid temporary profile while recovering.
		prior=read_document(tmp)
		if not prior.is_empty():
			err=remove_file(path)
			if err!=OK:
				return err
			err=rename_file(tmp,path)
			if err!=OK:
				return err
			primary=prior
	var snapshot := data.duplicate(true)
	if bool(prior.get("legacy_import", false)):
		snapshot["legacy_import"] = true
	snapshot["saved_at"] = Time.get_datetime_string_from_system(false, true)
	err = write_document(tmp, snapshot)
	if err != OK:
		return err
	if read_document(tmp).is_empty():
		return ERR_FILE_CORRUPT
	# Keep the last known-good save. Never replace a valid backup with
	# a corrupt primary file; recover from backup after interrupted writes.
	if not primary.is_empty():
		err = remove_file(backup)
		if err != OK:
			return err
		err = rename_file(path, backup)
		if err != OK:
			return err
	else:
		err = remove_file(path)
		if err != OK:
			return err
	err = rename_file(tmp, path)
	# If the final rename fails, the backup remains loadable.
	return err

func delete_slot(slot: int) -> Error:
	if not valid_slot(slot):
		return ERR_INVALID_PARAMETER
	var path := path_for(slot)
	# Never let a deleted imported athlete reappear if migration marking
	# was interrupted. The original legacy file is intentionally retained.
	var marker := directory.path_join("legacy_migrated.json")
	if bool(read_slot(slot).get("legacy_import", false)) and not FileAccess.file_exists(marker):
		var marked := write_document(marker, {"migrated": true})
		if marked != OK:
			return marked
	for suffix in [".tmp", ".bak", ""]:
		var err := remove_file(path + suffix)
		if err != OK:
			return err
	return OK

# Leave the previous installation untouched. Only publish complete copies:
# an interrupted relocation must not create a truncated, occupied profile.
func _copy_for_relocation(source: String, destination: String) -> Error:
	var stage:=destination+".relocating"
	var err:=DirAccess.copy_absolute(ProjectSettings.globalize_path(source), ProjectSettings.globalize_path(stage))
	if err!=OK:
		return err
	var digest:=FileAccess.get_sha256(source)
	if digest.is_empty() or FileAccess.get_sha256(stage)!=digest:
		return ERR_FILE_CORRUPT
	if FileAccess.file_exists(destination):
		return ERR_ALREADY_IN_USE
	return rename_file(stage,destination)

func _relocate_slot(slot: int, old_path: String) -> Error:
	# A primary, backup and recoverable temporary file belong to one athlete.
	# Never fill gaps in an existing family with a different installation's data.
	if occupied(slot):
		return OK
	var destination:=path_for(slot)
	var source:=old_path
	if read_document(source).is_empty():
		# Use the same priority as read_slot. Publish the good generation first
		# so a crash cannot leave a corrupt primary hiding its recovery file.
		if not read_document(old_path+".bak").is_empty():
			source=old_path+".bak"
		elif not read_document(old_path+".tmp").is_empty():
			source=old_path+".tmp"
		elif not FileAccess.file_exists(old_path):
			source=old_path+".bak" # A damaged existing save must still look occupied.
	if not FileAccess.file_exists(source):
		return OK
	var err:=_copy_for_relocation(source,destination)
	if err==OK and source==old_path and FileAccess.file_exists(old_path+".bak"):
		err=_copy_for_relocation(old_path+".bak",destination+".bak")
	return err

func migrate_legacy() -> Error:
	var err := ensure_directory()
	if err != OK:
		return err
	# One-time, non-destructive migration from the old Godot user:// folder.
	# A separate marker prevents deleted profiles from being copied back on
	# every launch (the old directory is intentionally retained as recovery).
	var old_dir: String=LEGACY_DIR
	var relocation_marker: String=directory.path_join("old_directory_migrated.json")
	if not FileAccess.file_exists(relocation_marker) and ProjectSettings.globalize_path(old_dir)!=ProjectSettings.globalize_path(directory):
		for slot in range(SLOT_COUNT):
			err=_relocate_slot(slot,old_dir.path_join("slot_%d.json" % (slot+1)))
			if err!=OK:
				return err
		# The pre-slot save is intentionally retained after import and deletion.
		# Its one-time marker must move too, or a deleted athlete can reappear.
		var old_marker:=old_dir.path_join("legacy_migrated.json")
		var new_marker:=directory.path_join("legacy_migrated.json")
		if legacy==LEGACY_PATH and FileAccess.file_exists(old_marker) and not FileAccess.file_exists(new_marker):
			err=_copy_for_relocation(old_marker,new_marker)
			if err!=OK:
				return err
		var relocation_error:=write_document(relocation_marker,{"migrated":true,"source":ProjectSettings.globalize_path(old_dir)})
		if relocation_error!=OK:
			return relocation_error
	var marker := directory.path_join("legacy_migrated.json")
	if FileAccess.file_exists(marker):
		return OK
	if not FileAccess.file_exists(legacy):
		return write_document(marker, {"migrated": false})
	var data := read_document(legacy)
	if data.is_empty():
		return ERR_FILE_CORRUPT
	# If marker creation failed on a previous run, recognize the copied
	# slot rather than duplicating it or overwriting another character.
	for slot in range(SLOT_COUNT):
		if bool(read_slot(slot).get("legacy_import", false)):
			return write_document(marker, {"migrated": true})
	for slot in range(SLOT_COUNT):
		if not occupied(slot):
			data["legacy_import"] = true
			err = write_slot(slot, data)
			if err != OK:
				return err
			# Keep original as a recovery copy; marker prevents resurrection
			# after an imported slot is intentionally deleted.
			return write_document(marker, {"migrated": true})
	return ERR_ALREADY_IN_USE
