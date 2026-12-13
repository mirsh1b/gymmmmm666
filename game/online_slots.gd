extends "res://save_slots.gd"
# Each coop participant keeps an independent, durable copy of their own role.
# The directory is keyed by a one-way hash of the private invite token.
const OnlineClient = preload("res://online_client.gd")
const SaveSlots = preload("res://save_slots.gd")
const LEGACY_MIRROR_ROOT = "user://persistent_data/coop_profiles"
var connection: OnlineClient
var mirror: SaveSlots
var sync_warning := ""
var recovery_files: Array[String] = []

func configure(client: OnlineClient, root_path: String = "") -> Error:
	if not is_instance_valid(client) or client.key.is_empty() or client.role not in ["host","guest"]:
		return ERR_INVALID_PARAMETER
	connection=client
	var context:=HashingContext.new()
	var err:=context.start(HashingContext.HASH_SHA256)
	if err!=OK:
		return err
	context.update((client.key+"\n"+client.role).to_utf8_buffer())
	var fingerprint:=context.finish().hex_encode().substr(0,24)
	var selected_root:=root_path if not root_path.is_empty() else SaveSlots.persistent_directory().get_base_dir().path_join("CoopProfiles")
	directory=selected_root.path_join(fingerprint).path_join(client.role)
	legacy=directory.path_join("legacy.json")
	mirror=SaveSlots.new(directory,legacy)
	err=mirror.ensure_directory()
	if err!=OK:
		return err
	# Preserve previous co-op journals from the old user:// location. A
	# one-time marker prevents an old deleted slot being copied back later.
	var old_directory:=LEGACY_MIRROR_ROOT.path_join(fingerprint).path_join(client.role)
	var relocation_marker:=directory.path_join("old_directory_migrated.json")
	if root_path.is_empty() and not FileAccess.file_exists(relocation_marker) and ProjectSettings.globalize_path(old_directory)!=ProjectSettings.globalize_path(directory):
		if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(old_directory)):
			var copy_error:=copy_directory(old_directory,directory)
			if copy_error!=OK:
				return copy_error
		var marker_error:=mirror.write_document(relocation_marker,{"migrated":true,"source":ProjectSettings.globalize_path(old_directory)})
		if marker_error!=OK:
			return marker_error
	if not connection.saves_confirmed.is_connected(confirm_server_saves):
		connection.saves_confirmed.connect(confirm_server_saves)
	if not connection.save_acknowledged.is_connected(on_server_save_ack):
		connection.save_acknowledged.connect(on_server_save_ack)
	return OK

func copy_directory(source: String,destination: String) -> Error:
	var absolute:=ProjectSettings.globalize_path(destination)
	var err:=DirAccess.make_dir_recursive_absolute(absolute)
	if err!=OK and not DirAccess.dir_exists_absolute(absolute):
		return err
	var dir:=DirAccess.open(source)
	if dir==null:
		return ERR_CANT_OPEN
	dir.list_dir_begin()
	var name:=dir.get_next()
	while not name.is_empty():
		if name not in [".",".."]:
			var from:=source.path_join(name)
			var to:=destination.path_join(name)
			if dir.current_is_dir():
				err=copy_directory(from,to)
			else:
				if not FileAccess.file_exists(to):
					err=DirAccess.copy_absolute(ProjectSettings.globalize_path(from),ProjectSettings.globalize_path(to))
			if err!=OK:
				dir.list_dir_end()
				return err
		name=dir.get_next()
	dir.list_dir_end()
	return OK

func local_directory() -> String:
	return ProjectSettings.globalize_path(directory)

func metadata_path(slot: int) -> String:
	return directory.path_join("slot_%d.sync.json" % (slot+1))

func default_meta() -> Dictionary:
	return {"revision":0,"deleted":false,"pending":false}

func read_meta(slot: int) -> Dictionary:
	if mirror==null or not valid_slot(slot):
		return default_meta()
	var candidates: Array[Dictionary]=[]
	for path in [metadata_path(slot),metadata_path(slot)+".bak"]:
		if not FileAccess.file_exists(path):
			continue
		var parser:=JSON.new()
		if parser.parse(FileAccess.get_file_as_string(path))!=OK or not parser.data is Dictionary:
			continue
		var data: Dictionary=parser.data
		var revision: Variant=data.get("revision",0)
		if not (revision is int or revision is float) or not is_finite(float(revision)) or float(revision)<0.0 or float(revision)!=floorf(float(revision)):
			continue
		if not (data.get("deleted",false) is bool) or not (data.get("pending",false) is bool):
			continue
		candidates.append({"revision":int(revision),"deleted":bool(data.get("deleted",false)),"pending":bool(data.get("pending",false))})
	if candidates.is_empty():
		return default_meta()
	# A crash after writing the new backup but before replacing the old
	# primary leaves TWO valid manifests. The highest revision is authoritative;
	# a deletion tombstone wins ties so a deleted slot cannot reappear.
	candidates.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
		if int(a.revision)!=int(b.revision):
			return int(a.revision)<int(b.revision)
		return not bool(a.deleted) and bool(b.deleted)
	)
	var state: Dictionary=candidates.back()
	if bool(state.deleted):
		# Creating a replacement athlete commits its primary before the new
		# journal. An older tombstone must not delete that newer write on
		# reconnect. Never revive on a tie, or from a stray backup/temp.
		var primary:=mirror.read_document(mirror.path_for(slot))
		var committed_revision:=profile_revision(primary)
		if committed_revision>int(state.revision):
			return {"revision":committed_revision,"deleted":false,"pending":true}
	return state

func write_meta(slot: int, data: Dictionary) -> Error:
	if mirror==null or not valid_slot(slot):
		return ERR_INVALID_PARAMETER
	var path:=metadata_path(slot)
	var tmp:=path+".tmp"
	var err:=mirror.write_document(tmp,data)
	if err!=OK:
		return err
	# Keep the latest journal state in the recovery copy. In particular, a
	# pending deletion tombstone must survive a damaged primary metadata file.
	err=mirror.write_document(path+".bak",data)
	if err!=OK:
		return err
	err=mirror.remove_file(path)
	if err!=OK:
		return err
	return mirror.rename_file(tmp,path)

func profile_revision(data: Dictionary) -> int:
	var value: Variant=data.get("_coop_revision",0)
	return int(value) if (value is int or value is float) and is_finite(float(value)) and float(value)>=0.0 else 0

func same_profile(a: Dictionary,b: Dictionary) -> bool:
	var left:=a.duplicate(true)
	var right:=b.duplicate(true)
	left.erase("saved_at")
	right.erase("saved_at")
	return left==right

func preserve_conflict(slot: int, data: Dictionary) -> bool:
	if mirror==null or data.is_empty():
		return false
	var recovery_dir:=directory.path_join("recovery")
	var absolute:=ProjectSettings.globalize_path(recovery_dir)
	if DirAccess.make_dir_recursive_absolute(absolute)!=OK and not DirAccess.dir_exists_absolute(absolute):
		sync_warning="Локальная копия отличается от сервера, но папку восстановления создать не удалось."
		return false
	# An unresolved case may survive many reconnects. Keep one verified copy
	# per distinct payload, not a new file every time the menu is opened.
	var digest:=JSON.stringify(data,"",true,true).sha256_text().substr(0,24)
	var path:=recovery_dir.path_join("slot_%d_conflict_%s.json" % [slot+1,digest])
	if mirror.read_document(path)!=data and mirror.write_document(path,data)!=OK:
		sync_warning="Обнаружена дополнительная локальная версия, но не удалось записать её в recovery."
		return false
	var full_path:=ProjectSettings.globalize_path(path)
	if full_path not in recovery_files:
		recovery_files.append(full_path)
	sync_warning="Обнаружена дополнительная локальная версия. Она сохранена в папке recovery."
	return true

func read_slot(slot: int) -> Dictionary:
	if not valid_slot(slot):
		return {}
	var meta:=read_meta(slot)
	if meta.deleted:
		return {}
	if mirror!=null and mirror.occupied(slot):
		var local:=mirror.read_slot(slot)
		if not local.is_empty():
			return local
	if is_instance_valid(connection) and slot<connection.saves.size() and connection.saves[slot] is Dictionary:
		return connection.saves[slot].duplicate(true)
	return {}

func occupied(slot: int) -> bool:
	if not valid_slot(slot):
		return false
	if read_meta(slot).deleted:
		return false
	if mirror!=null and mirror.occupied(slot):
		return true
	return is_instance_valid(connection) and slot<connection.saves.size() and connection.saves[slot] is Dictionary

func write_slot(slot: int, data: Dictionary) -> Error:
	if not valid_slot(slot) or mirror==null:
		return ERR_INVALID_PARAMETER
	var meta:=read_meta(slot)
	var local:=mirror.read_slot(slot)
	var server_revision:=0
	if is_instance_valid(connection) and slot<connection.save_states.size():
		server_revision=int(connection.save_states[slot].get("revision",0))
	var revision:=maxi(maxi(profile_revision(local),int(meta.revision)),server_revision)+1
	var snapshot:=data.duplicate(true)
	snapshot["_coop_revision"]=revision
	var err:=mirror.write_slot(slot,snapshot)
	if err!=OK:
		return err
	err=write_meta(slot,{"revision":revision,"deleted":false,"pending":true})
	if err!=OK:
		return err
	if is_instance_valid(connection) and connection.ready_online:
		var send_error:=connection.write_slot(slot,snapshot)
		if send_error!=OK:
			sync_warning="Локальная копия сохранена. Отправка на сервер повторится при восстановлении связи."
	return OK

func delete_slot(slot: int) -> Error:
	if not valid_slot(slot) or mirror==null:
		return ERR_INVALID_PARAMETER
	var meta:=read_meta(slot)
	var local:=mirror.read_slot(slot)
	var server_revision:=0
	if is_instance_valid(connection) and slot<connection.save_states.size():
		server_revision=int(connection.save_states[slot].get("revision",0))
	var revision:=maxi(maxi(profile_revision(local),int(meta.revision)),server_revision)+1
	var err:=write_meta(slot,{"revision":revision,"deleted":true,"pending":true})
	if err!=OK:
		return err
	err=mirror.delete_slot(slot)
	if err!=OK:
		return err
	if is_instance_valid(connection) and connection.ready_online:
		var send_error:=connection.delete_slot(slot,revision)
		if send_error!=OK:
			sync_warning="Удаление записано локально и будет отправлено серверу при следующем подключении."
	return OK

func migrate_legacy() -> Error:
	return OK

func has_pending_local_backups() -> bool:
	if mirror==null:
		return false
	for slot in range(SLOT_COUNT):
		var meta:=read_meta(slot)
		if not meta.pending:
			continue
		if meta.deleted or not mirror.read_slot(slot).is_empty():
			return true
	return false

func on_server_save_ack(slot: int, revision: int, deleted: bool) -> void:
	if mirror==null or not valid_slot(slot):
		return
	var meta:=read_meta(slot)
	if not meta.pending or revision<int(meta.revision) or deleted!=bool(meta.deleted):
		return
	write_meta(slot,{"revision":revision,"deleted":deleted,"pending":false})

func confirm_server_saves() -> void:
	if mirror==null or not is_instance_valid(connection):
		return
	for slot in range(SLOT_COUNT):
		var meta:=read_meta(slot)
		if not meta.pending or slot>=connection.save_states.size():
			continue
		var state: Dictionary=connection.save_states[slot]
		var revision:=int(state.get("revision",0))
		var deleted:=bool(state.get("deleted",false))
		if revision<meta.revision or deleted!=meta.deleted:
			continue
		if deleted:
			if meta.deleted:
				write_meta(slot,{"revision":revision,"deleted":true,"pending":false})
		elif slot<connection.saves.size() and connection.saves[slot] is Dictionary:
			var local:=mirror.read_slot(slot)
			if not local.is_empty() and same_profile(local,connection.saves[slot]):
				write_meta(slot,{"revision":revision,"deleted":false,"pending":false})

func reconcile() -> bool:
	if mirror==null or not is_instance_valid(connection) or not connection.ready_online:
		return false
	sync_warning=""
	var sent:=false
	var uncertain_slots:=PackedStringArray()
	var recovery_ok:=true
	for slot in range(SLOT_COUNT):
		var meta:=read_meta(slot)
		var local:=mirror.read_slot(slot)
		var local_exists:=not local.is_empty()
		var local_deleted:=bool(meta.deleted)
		# A fallback .bak can be older than the local sync journal. Never
		# promote that payload to the journal's revision and overwrite a
		# newer server save. Only a healthy legacy primary may use its ledger.
		var local_revision:=int(meta.revision)
		if local_exists and not local_deleted:
			if local.has("_coop_revision"):
				local_revision=profile_revision(local)
			elif mirror.read_document(mirror.path_for(slot)).is_empty():
				local_revision=0
		var remote: Variant=connection.saves[slot] if slot<connection.saves.size() else null
		var remote_exists:=remote is Dictionary
		var state: Dictionary=connection.save_states[slot] if slot<connection.save_states.size() else {"revision":profile_revision(remote) if remote_exists else 0,"deleted":false}
		var server_revision:=int(state.get("revision",profile_revision(remote) if remote_exists else 0))
		var server_deleted:=bool(state.get("deleted",false))
		if local_revision>server_revision:
			var send_error:=OK
			if local_deleted:
				send_error=connection.delete_slot(slot,local_revision)
			elif local_exists:
				send_error=connection.write_slot(slot,local)
			else:
				continue
			if send_error==OK:
				write_meta(slot,{"revision":local_revision,"deleted":local_deleted,"pending":true})
				sent=true
			else:
				sync_warning="Локальный сейв сохранён, но сервер пока недоступен."
			continue
		# An older server backup is not the newer version promised by the
		# server ledger. Keep the intermediate local profile available, but
		# do not silently publish it over a revision we have never seen.
		if (server_revision>local_revision and not server_deleted and not local_deleted
			and local.has("_coop_revision") and remote_exists and remote.has("_coop_revision")
			and profile_revision(remote)<local_revision):
			if not preserve_conflict(slot,local):
				recovery_ok=false
			uncertain_slots.append("%02d" % (slot+1))
			continue
		if server_revision>local_revision:
			if server_deleted:
				if local_exists and meta.pending:
					preserve_conflict(slot,local)
				mirror.delete_slot(slot)
				write_meta(slot,{"revision":server_revision,"deleted":true,"pending":false})
			elif remote_exists:
				if local_exists and not same_profile(local,remote):
					preserve_conflict(slot,local)
				mirror.write_slot(slot,remote)
				write_meta(slot,{"revision":server_revision,"deleted":false,"pending":false})
			elif local_exists:
				# Server metadata says a newer profile exists, but both server
				# copies are unreadable. Keep this machine's copy untouched.
				sync_warning="Серверный профиль повреждён. Локальная копия оставлена для восстановления."
			else:
				sync_warning="Серверный профиль повреждён; автоматическое восстановление невозможно."
			continue
		if server_deleted:
			if local_exists:
				preserve_conflict(slot,local)
				mirror.delete_slot(slot)
			write_meta(slot,{"revision":server_revision,"deleted":true,"pending":false})
			continue
		# A corrupt server primary may be served as its previous backup,
		# alongside the current server ledger. Only an acknowledged local
		# copy at that exact revision may repair a clearly older tagged backup.
		var confirmed_copy: bool=(
			local_exists and not local_deleted and not bool(meta.pending)
			and int(meta.revision)==server_revision and profile_revision(local)==server_revision
		)
		var stale_backup: bool=(
			remote_exists and confirmed_copy and remote.has("_coop_revision")
			and profile_revision(remote)<server_revision
		)
		if remote_exists and not stale_backup:
			if not local_exists:
				mirror.write_slot(slot,remote)
			elif not same_profile(local,remote):
				preserve_conflict(slot,local)
				mirror.write_slot(slot,remote)
			write_meta(slot,{"revision":server_revision,"deleted":false,"pending":false})
			continue
		if local_exists:
			# Restore the missing or stale server copy with a fresh revision.
			# The server deletion case has already returned above.
			var recovery_revision:=server_revision+1
			local["_coop_revision"]=recovery_revision
			var local_error:=mirror.write_slot(slot,local)
			if local_error==OK and connection.write_slot(slot,local)==OK:
				write_meta(slot,{"revision":recovery_revision,"deleted":false,"pending":true})
				sent=true
			else:
				sync_warning="Локальная копия сохранена, но восстановить серверный файл пока не удалось."
		else:
			write_meta(slot,{"revision":server_revision,"deleted":false,"pending":false})
	if sent or not connection.pending_operations.is_empty():
		var revision_before:=connection.save_error_revision
		if await connection.wait_for_saves(revision_before,10000):
			confirm_server_saves()
		elif has_pending_local_backups():
			sync_warning="Есть локальные копии, ожидающие синхронизации с сервером."
	if not uncertain_slots.is_empty():
		var backup:="Копия в recovery." if recovery_ok else "Не удалось записать копию в recovery!"
		sync_warning="%s: резерв сервера старее. %s Вход в слот может обновить сервер локальной версией." % [", ".join(uncertain_slots),backup]
	return true

func wait_for_saves(error_revision: int, timeout_ms: int = 10000) -> bool:
	if is_instance_valid(connection) and connection.ready_online:
		if await connection.wait_for_saves(error_revision,timeout_ms):
			confirm_server_saves()
			return true
	return has_pending_local_backups()
