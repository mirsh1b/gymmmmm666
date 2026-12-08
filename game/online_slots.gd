extends "res://save_slots.gd"
# Browser profiles are loaded from the host, not from local browser storage.
const OnlineClient = preload("res://online_client.gd")
var connection: OnlineClient

func read_slot(slot: int) -> Dictionary:
	if not valid_slot(slot) or not is_instance_valid(connection) or slot>=connection.saves.size():
		return {}
	var data = connection.saves[slot]
	return data.duplicate(true) if data is Dictionary else {}

func occupied(slot: int) -> bool:
	return not read_slot(slot).is_empty()

func write_slot(slot: int, data: Dictionary) -> Error:
	if not valid_slot(slot):
		return ERR_INVALID_PARAMETER
	if not is_instance_valid(connection):
		return ERR_CONNECTION_ERROR
	return connection.write_slot(slot, data)

func delete_slot(slot: int) -> Error:
	if not valid_slot(slot):
		return ERR_INVALID_PARAMETER
	if not is_instance_valid(connection):
		return ERR_CONNECTION_ERROR
	return connection.delete_slot(slot)

func migrate_legacy() -> Error:
	return OK
