extends RefCounted
# Each slot is isolated. Store path is injectable for headless tests.
const DEFAULT_DIR = "user://workout_saves"
const LEGACY_PATH = "user://workout_save.json"
const SLOT_COUNT = 3
var directory: String
var legacy: String

func _init(path: String = DEFAULT_DIR, legacy_path: String = LEGACY_PATH) -> void:
	directory = path
	legacy = legacy_path

func valid_slot(slot: int) -> bool:
	return slot >= 0 and slot < SLOT_COUNT

func path_for(slot: int) -> String:
	return directory.path_join("slot_%d.json" % (slot + 1))

func ensure_directory() -> Error:
	return DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))

func read_document(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var data = JSON.parse_string(file.get_as_text())
	if not data is Dictionary:
		return {}
	# Reject a truncated or unrelated document, while accepting old saves.
	for key in ["strength", "endurance"]:
		var values = data.get(key, [])
		if not values is Array or values.size() != 6:
			return {}
		for value in values:
			if not (value is float or value is int) or not is_finite(float(value)) or float(value) <= 0.0:
				return {}
	return data

func read_slot(slot: int) -> Dictionary:
	if not valid_slot(slot):
		return {}
	var path := path_for(slot)
	var data := read_document(path)
	if not data.is_empty():
		return data
	return read_document(path + ".bak")

func occupied(slot: int) -> bool:
	if not valid_slot(slot):
		return false
	var path := path_for(slot)
	return FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak")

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
	file.store_string(JSON.stringify(data))
	file.flush()
	var err := file.get_error()
	file.close()
	return err

func write_slot(slot: int, data: Dictionary) -> Error:
	if not valid_slot(slot):
		return ERR_INVALID_PARAMETER
	var err := ensure_directory()
	if err != OK:
		return err
	var path := path_for(slot)
	var tmp := path + ".tmp"
	var backup := path + ".bak"
	var snapshot := data.duplicate(true)
	snapshot["saved_at"] = Time.get_datetime_string_from_system(false, true)
	err = write_document(tmp, snapshot)
	if err != OK:
		return err
	if read_document(tmp).is_empty():
		return ERR_FILE_CORRUPT
	# Keep the last known-good save. Never replace a valid backup with
	# a corrupt primary file; recover from backup after interrupted writes.
	if not read_document(path).is_empty():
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
	for suffix in [".tmp", ".bak", ""]:
		var err := remove_file(path + suffix)
		if err != OK:
			return err
	return OK

func migrate_legacy() -> Error:
	var err := ensure_directory()
	if err != OK:
		return err
	var marker := directory.path_join("legacy_migrated.json")
	if FileAccess.file_exists(marker) or not FileAccess.file_exists(legacy):
		return OK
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
