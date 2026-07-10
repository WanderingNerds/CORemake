extends Node
## PlayerRegistry
##
## Autoload singleton managing the registry of connected players.
## Server maintains the authoritative list; clients receive a replicated copy.

signal player_logged_in(info: PlayerInfo)
signal player_logged_out(peer_id: int, info: PlayerInfo)
signal players_updated
signal login_rejected(reason: String)

const LOGIN_TIMEOUT_SEC := 10.0
const MIN_NAME_LENGTH := 1
const MAX_NAME_LENGTH := 24

# peer_id -> PlayerInfo
var _players: Dictionary = {}

# Server-only: peers that connected but haven't logged in yet
var _pending_logins: Dictionary = {}  # peer_id -> Timer


func get_all_players() -> Array[PlayerInfo]:
	var result: Array[PlayerInfo] = []
	for info in _players.values():
		result.append(info)
	return result


func get_player(peer_id: int) -> PlayerInfo:
	return _players.get(peer_id)


func is_logged_in(peer_id: int) -> bool:
	return peer_id in _players


func get_pending_count() -> int:
	return _pending_logins.size()


## Server-only: Register the host player directly (no RPC needed)
func register_host_player(player_name: String) -> String:
	if not Network.is_server():
		push_error("PlayerRegistry: register_host_player called on non-server")
		return "Not server"

	var error := _validate_login(1, player_name)
	if error != "":
		return error

	var info := PlayerInfo.new()
	info.peer_id = 1
	info.player_name = player_name.strip_edges()
	info.login_time = int(Time.get_unix_time_from_system())

	_players[1] = info
	print("PlayerRegistry: host player '%s' registered" % info.player_name)
	player_logged_in.emit(info)
	players_updated.emit()
	return ""


## Called by Network when a peer connects (server-side)
func _on_peer_connected_server(peer_id: int) -> void:
	if not Network.is_server():
		return

	print("PlayerRegistry: peer %d connected, waiting for login" % peer_id)
	_start_login_timer(peer_id)


## Called by Network when a peer disconnects
func _on_peer_disconnected(peer_id: int) -> void:
	_cancel_login_timer(peer_id)

	if peer_id in _players:
		var info: PlayerInfo = _players[peer_id]
		_players.erase(peer_id)
		print("PlayerRegistry: player '%s' (peer %d) logged out" % [info.player_name, peer_id])
		player_logged_out.emit(peer_id, info)
		players_updated.emit()

		if Network.is_server():
			_broadcast_player_left.rpc(peer_id, info.to_dict())


## Client submits their login info to server
@rpc("any_peer", "call_remote", "reliable")
func submit_login(player_name: String) -> void:
	if not Network.is_server():
		push_error("PlayerRegistry: submit_login called on non-server")
		return

	var sender_id := multiplayer.get_remote_sender_id()
	print("PlayerRegistry: received login from peer %d, name='%s'" % [sender_id, player_name])

	var error := _validate_login(sender_id, player_name)
	if error != "":
		print("PlayerRegistry: login rejected for peer %d: %s" % [sender_id, error])
		_login_rejected.rpc_id(sender_id, error)
		return

	_cancel_login_timer(sender_id)

	var info := PlayerInfo.new()
	info.peer_id = sender_id
	info.player_name = player_name.strip_edges()
	info.login_time = int(Time.get_unix_time_from_system())

	_players[sender_id] = info
	print("PlayerRegistry: player '%s' (peer %d) logged in" % [info.player_name, sender_id])

	_login_accepted.rpc_id(sender_id, info.to_dict())

	var all_players_data: Array = []
	for p in _players.values():
		all_players_data.append(p.to_dict())
	_sync_player_list.rpc_id(sender_id, all_players_data)

	_broadcast_player_joined.rpc(info.to_dict())

	player_logged_in.emit(info)
	players_updated.emit()


func _validate_login(peer_id: int, player_name: String) -> String:
	var name_trimmed := player_name.strip_edges()

	if name_trimmed.length() < MIN_NAME_LENGTH:
		return "Name too short (minimum %d characters)" % MIN_NAME_LENGTH

	if name_trimmed.length() > MAX_NAME_LENGTH:
		return "Name too long (maximum %d characters)" % MAX_NAME_LENGTH

	for info in _players.values():
		if info.player_name.to_lower() == name_trimmed.to_lower():
			return "Name '%s' is already taken" % name_trimmed

	if peer_id in _players:
		return "Already logged in"

	return ""


@rpc("authority", "call_remote", "reliable")
func _login_accepted(info_dict: Dictionary) -> void:
	var info := PlayerInfo.from_dict(info_dict)
	print("PlayerRegistry: login accepted as '%s'" % info.player_name)
	_players[info.peer_id] = info
	player_logged_in.emit(info)


@rpc("authority", "call_remote", "reliable")
func _login_rejected(reason: String) -> void:
	print("PlayerRegistry: login rejected: %s" % reason)
	login_rejected.emit(reason)


@rpc("authority", "call_remote", "reliable")
func _sync_player_list(players_data: Array) -> void:
	_players.clear()
	for data in players_data:
		var info := PlayerInfo.from_dict(data)
		_players[info.peer_id] = info
	print("PlayerRegistry: synced %d players" % _players.size())
	players_updated.emit()


@rpc("authority", "call_remote", "reliable")
func _broadcast_player_joined(info_dict: Dictionary) -> void:
	var info := PlayerInfo.from_dict(info_dict)
	if info.peer_id not in _players:
		_players[info.peer_id] = info
		print("PlayerRegistry: player '%s' joined" % info.player_name)
		player_logged_in.emit(info)
		players_updated.emit()


@rpc("authority", "call_remote", "reliable")
func _broadcast_player_left(peer_id: int, info_dict: Dictionary) -> void:
	if peer_id in _players:
		var info: PlayerInfo = _players[peer_id]
		_players.erase(peer_id)
		player_logged_out.emit(peer_id, info)
		players_updated.emit()


func _start_login_timer(peer_id: int) -> void:
	var timer := Timer.new()
	timer.one_shot = true
	timer.wait_time = LOGIN_TIMEOUT_SEC
	timer.timeout.connect(_on_login_timeout.bind(peer_id))
	add_child(timer)
	timer.start()
	_pending_logins[peer_id] = timer


func _cancel_login_timer(peer_id: int) -> void:
	if peer_id in _pending_logins:
		var timer: Timer = _pending_logins[peer_id]
		timer.stop()
		timer.queue_free()
		_pending_logins.erase(peer_id)


func _on_login_timeout(peer_id: int) -> void:
	if peer_id in _pending_logins:
		print("PlayerRegistry: login timeout for peer %d, disconnecting" % peer_id)
		_pending_logins.erase(peer_id)
		var peer := multiplayer.multiplayer_peer as ENetMultiplayerPeer
		if peer:
			peer.disconnect_peer(peer_id)


func _clear() -> void:
	for timer in _pending_logins.values():
		timer.queue_free()
	_pending_logins.clear()
	_players.clear()
	players_updated.emit()
