extends Control
## Main
##
## Minimal test harness for COR-9: lets a tester host a listen server or
## join one by IP, and visualizes peer connect/disconnect events coming
## out of the Network autoload. Not final UI -- COR-40 (HUD) and COR-43
## (login/character-select) will replace this later.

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
	Network.client_connected.connect(_on_client_connected)
	Network.client_disconnected.connect(_on_client_disconnected)
	Network.join_succeeded.connect(_on_join_succeeded)
	Network.join_failed.connect(_on_join_failed)
	Network.disconnected_from_network.connect(_on_disconnected)


func _on_host_pressed() -> void:
	var port := _parse_port()
	var err := Network.host_game(port)
	if err == OK:
		_set_status("Hosting on port %d (you are peer 1)" % port)
		_set_controls_disabled(true)
	else:
		_set_status("Failed to host (error %d)" % err)


func _on_join_pressed() -> void:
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
	_add_peer_entry(1)


func _on_client_connected(id: int) -> void:
	_add_peer_entry(id)
	_set_status("Peer %d connected" % id)


func _on_client_disconnected(id: int) -> void:
	_remove_peer_entry(id)
	_set_status("Peer %d disconnected" % id)


func _on_join_succeeded() -> void:
	_set_status("Connected as peer %d" % Network.get_peer_id())


func _on_join_failed(reason: String) -> void:
	_set_status("Join failed: %s" % reason)
	_set_controls_disabled(false)


func _parse_port() -> int:
	return int(_port_edit.text) if _port_edit.text.is_valid_int() else Network.DEFAULT_PORT


func _set_status(text: String) -> void:
	_status_label.text = text
	print(text)


func _set_controls_disabled(connected: bool) -> void:
	_host_button.disabled = connected
	_join_button.disabled = connected
	_disconnect_button.disabled = not connected
	_ip_edit.editable = not connected
	_port_edit.editable = not connected


func _add_peer_entry(id: int) -> void:
	var label := "You (server)" if id == 1 and Network.is_server() else "Peer %d" % id
	_peer_list.add_item("%s (id %d)" % [label, id])


func _remove_peer_entry(id: int) -> void:
	var suffix := "(id %d)" % id
	for i in range(_peer_list.item_count):
		if _peer_list.get_item_text(i).ends_with(suffix):
			_peer_list.remove_item(i)
			return
