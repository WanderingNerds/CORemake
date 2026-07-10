extends Control
## Main
##
## Test harness for networking: host/join with login flow.

@onready var _name_edit: LineEdit = %NameEdit
@onready var _ip_edit: LineEdit = %IPEdit
@onready var _port_edit: LineEdit = %PortEdit
@onready var _host_button: Button = %HostButton
@onready var _join_button: Button = %JoinButton
@onready var _disconnect_button: Button = %DisconnectButton
@onready var _status_label: Label = %StatusLabel
@onready var _peer_list: ItemList = %PeerList


func _ready() -> void:
	_host_button.pressed.connect(_on_host_pressed)
	_join_button.pressed.connect(_on_join_pressed)
	_disconnect_button.pressed.connect(_on_disconnect_pressed)

	Network.server_started.connect(_on_server_started)
	Network.join_succeeded.connect(_on_join_succeeded)
	Network.join_failed.connect(_on_join_failed)
	Network.disconnected_from_network.connect(_on_disconnected)

	PlayerRegistry.player_logged_in.connect(_on_player_logged_in)
	PlayerRegistry.player_logged_out.connect(_on_player_logged_out)
	PlayerRegistry.players_updated.connect(_on_players_updated)
	PlayerRegistry.login_rejected.connect(_on_login_rejected)


func _on_host_pressed() -> void:
	var player_name := _name_edit.text.strip_edges()
	if player_name == "":
		_set_status("Enter a player name first")
		return

	var port := _parse_port()
	var err := Network.host_game(port)
	if err == OK:
		var login_err := PlayerRegistry.register_host_player(player_name)
		if login_err != "":
			_set_status("Login failed: %s" % login_err)
			Network.disconnect_network()
			return
		_set_status("Hosting on port %d as '%s'" % [port, player_name])
		_set_controls_disabled(true)
	else:
		_set_status("Failed to host (error %d)" % err)


func _on_join_pressed() -> void:
	var player_name := _name_edit.text.strip_edges()
	if player_name == "":
		_set_status("Enter a player name first")
		return

	var address := _ip_edit.text if _ip_edit.text != "" else "127.0.0.1"
	var port := _parse_port()
	var err := Network.join_game(address, port)
	if err == OK:
		_set_status("Connecting to %s:%d..." % [address, port])
		_set_controls_disabled(true)
	else:
		_set_status("Failed to start connection (error %d)" % err)


func _on_disconnect_pressed() -> void:
	Network.disconnect_network()


func _on_disconnected() -> void:
	_set_status("Disconnected")
	_set_controls_disabled(false)
	_peer_list.clear()


func _on_server_started() -> void:
	pass


func _on_join_succeeded() -> void:
	var player_name := _name_edit.text.strip_edges()
	_set_status("Connected, logging in as '%s'..." % player_name)
	PlayerRegistry.submit_login.rpc_id(1, player_name)


func _on_join_failed(reason: String) -> void:
	_set_status("Join failed: %s" % reason)
	_set_controls_disabled(false)


func _on_player_logged_in(info: PlayerInfo) -> void:
	if info.peer_id == Network.get_peer_id():
		_set_status("Logged in as '%s' (peer %d)" % [info.player_name, info.peer_id])


func _on_player_logged_out(peer_id: int, info: PlayerInfo) -> void:
	_set_status("'%s' disconnected" % info.player_name)


func _on_players_updated() -> void:
	_rebuild_peer_list()


func _on_login_rejected(reason: String) -> void:
	_set_status("Login rejected: %s" % reason)
	Network.disconnect_network()


func _parse_port() -> int:
	return int(_port_edit.text) if _port_edit.text.is_valid_int() else Network.DEFAULT_PORT


func _set_status(text: String) -> void:
	_status_label.text = text
	print(text)


func _set_controls_disabled(connected: bool) -> void:
	_host_button.disabled = connected
	_join_button.disabled = connected
	_disconnect_button.disabled = not connected
	_name_edit.editable = not connected
	_ip_edit.editable = not connected
	_port_edit.editable = not connected


func _rebuild_peer_list() -> void:
	_peer_list.clear()
	for info in PlayerRegistry.get_all_players():
		var label: String
		if info.peer_id == 1 and Network.is_server():
			label = "%s (You, Host)" % info.player_name
		elif info.peer_id == Network.get_peer_id():
			label = "%s (You)" % info.player_name
		else:
			label = info.player_name
		_peer_list.add_item("%s (id %d)" % [label, info.peer_id])
