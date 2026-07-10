extends Node
## Network
##
## Autoload singleton that owns the ENetMultiplayerPeer connection lifecycle
## for CORemake. Covers COR-9 (server/client architecture) and exposes the
## hooks that COR-10 (login/connection flow), COR-12 (spawner) and COR-13
## (synchronizer) will build on top of.
##
## Topology: client-server. The host is always peer id 1. This node never
## assumes it's peer 1 in gameplay logic -- always check is_server().

signal server_started
signal client_connected(id: int)
signal client_disconnected(id: int)
signal join_succeeded
signal join_failed(reason: String)
signal disconnected_from_network

const DEFAULT_PORT := 7000
const MAX_CLIENTS := 100

var _peer: ENetMultiplayerPeer


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


## Starts a listen server: this instance is both host and a player.
## Returns OK on success, or a Godot Error code on failure.
func host_game(port: int = DEFAULT_PORT, max_clients: int = MAX_CLIENTS) -> Error:
	print("Network.host_game() called — port=%d, max_clients=%d" % [port, max_clients])
	print("  _peer = %s" % _peer)
	print("  multiplayer.multiplayer_peer = %s" % multiplayer.multiplayer_peer)

	if is_connected_to_network():
		push_warning("Network: already connected, disconnect first")
		return ERR_ALREADY_IN_USE

	_peer = ENetMultiplayerPeer.new()
	print("  Created new ENetMultiplayerPeer: %s" % _peer)

	var err := _peer.create_server(port, max_clients)
	print("  create_server() returned: %d" % err)

	if err != OK:
		print("  _peer.get_connection_status() = %d" % _peer.get_connection_status())
		push_error("Network: failed to create server on port %d (error %d)" % [port, err])
		_peer = null
		return err

	multiplayer.multiplayer_peer = _peer
	print("Network: server listening on port %d (max %d clients)" % [port, max_clients])
	server_started.emit()
	return OK


## Connects to a remote server as a client. Success/failure arrive later via
## the join_succeeded / join_failed signals (connection is asynchronous).
func join_game(address: String, port: int = DEFAULT_PORT) -> Error:
	print("Network.join_game() called — address='%s', port=%d" % [address, port])
	print("  _peer = %s" % _peer)
	print("  multiplayer.multiplayer_peer = %s" % multiplayer.multiplayer_peer)

	if is_connected_to_network():
		push_warning("Network: already connected, disconnect first")
		return ERR_ALREADY_IN_USE

	_peer = ENetMultiplayerPeer.new()
	print("  Created new ENetMultiplayerPeer: %s" % _peer)

	var err := _peer.create_client(address, port)
	print("  create_client() returned: %d" % err)

	if err != OK:
		print("  _peer.get_connection_status() = %d" % _peer.get_connection_status())
		push_error("Network: failed to create client for %s:%d (error %d)" % [address, port, err])
		_peer = null
		return err

	multiplayer.multiplayer_peer = _peer
	print("Network: connecting to %s:%d..." % [address, port])
	return OK


## Tears down the current connection (server or client) cleanly.
func disconnect_network() -> void:
	PlayerRegistry._clear()
	if _peer:
		_peer.close()
	multiplayer.multiplayer_peer = null
	_peer = null
	disconnected_from_network.emit()


func is_server() -> bool:
	return multiplayer.multiplayer_peer != null and multiplayer.is_server()


func is_connected_to_network() -> bool:
	var peer = multiplayer.multiplayer_peer
	return peer != null and not peer is OfflineMultiplayerPeer


func get_peer_id() -> int:
	return multiplayer.get_unique_id()


# --- MultiplayerAPI signal handlers -----------------------------------
# These fire on both server and clients (peer_connected/disconnected) or
# client-only (connected_to_server/connection_failed/server_disconnected).

func _on_peer_connected(id: int) -> void:
	print("Network: peer connected -> %d" % id)
	client_connected.emit(id)
	if is_server() and id != 1:
		PlayerRegistry._on_peer_connected_server(id)


func _on_peer_disconnected(id: int) -> void:
	print("Network: peer disconnected -> %d" % id)
	PlayerRegistry._on_peer_disconnected(id)
	client_disconnected.emit(id)


func _on_connected_to_server() -> void:
	print("Network: connected. My peer id = %d" % get_peer_id())
	join_succeeded.emit()


func _on_connection_failed() -> void:
	push_error("Network: connection failed")
	multiplayer.multiplayer_peer = null
	_peer = null
	join_failed.emit("Could not reach server")


func _on_server_disconnected() -> void:
	push_warning("Network: server disconnected")
	multiplayer.multiplayer_peer = null
	_peer = null
	join_failed.emit("Server disconnected")
