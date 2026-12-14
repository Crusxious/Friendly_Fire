extends Node

signal status_changed(message: String)
signal peer_ready(peer_id: int)
signal state_received(snapshot: Dictionary)

const PORT := 7777
const MAX_CLIENTS := 2
var peer: ENetMultiplayerPeer
var is_host := false

func _ready() -> void:
	multiplayer.peer_connected.connect(_peer_connected)
	multiplayer.peer_disconnected.connect(_peer_disconnected)
	multiplayer.connected_to_server.connect(func(): status_changed.emit("Connected to host."))
	multiplayer.connection_failed.connect(func(): status_changed.emit("Connection failed."))
	multiplayer.server_disconnected.connect(func(): status_changed.emit("Disconnected from host."))

func host(port: int = PORT) -> Error:
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_server(port, MAX_CLIENTS)
	if err == OK:
		is_host = true
		multiplayer.multiplayer_peer = peer
		status_changed.emit("Hosting on port %d — waiting for opponent…" % port)
	return err

func join(address: String, port: int = PORT) -> Error:
	peer = ENetMultiplayerPeer.new()
	var err := peer.create_client(address, port)
	if err == OK:
		is_host = false
		multiplayer.multiplayer_peer = peer
		status_changed.emit("Connecting to %s:%d…" % [address, port])
	return err

func close() -> void:
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	peer = null
	is_host = false
	status_changed.emit("Offline")

func connected() -> bool:
	return multiplayer.has_multiplayer_peer() and multiplayer.get_peers().size() > 0

func send_snapshot(snapshot: Dictionary) -> void:
	if not connected():
		return
	_receive_snapshot.rpc(snapshot)

@rpc("any_peer", "reliable")
func _receive_snapshot(snapshot: Dictionary) -> void:
	state_received.emit(snapshot)

@rpc("any_peer", "reliable")
func announce_ready() -> void:
	peer_ready.emit(multiplayer.get_remote_sender_id())

func _peer_connected(id: int) -> void:
	status_changed.emit("Opponent connected: %d" % id)
	peer_ready.emit(id)

func _peer_disconnected(id: int) -> void:
	status_changed.emit("Opponent disconnected: %d" % id)
