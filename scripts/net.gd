extends Node

# One mode for everything: the PC always hosts the authoritative match. Local players are
# local inputs; phones (web build) and other copies of the game join as clients over WebSocket.

signal lobby_changed
signal joined
signal connection_lost

const WS_PORT := 8910
const HTTP_PORT := 8080
const MAX_PLAYERS := 8
const SNAPSHOT_RATE := 30.0
# Order of the button bits in client input packets.
const BUTTONS := ["fire", "jump", "switch", "interact", "drop", "melee", "zoom", "w1", "w2", "w3", "w4"]

enum Role { OFFLINE, HOST, CLIENT }

var role := Role.OFFLINE
var peer: WebSocketMultiplayerPeer
# Host: peer_id -> {name, team, character, ready}. Clients get a copy via lobby_state.
var remote_players := {}
# Host only: peer_id -> PlayerInput fed by that client's packets.
var remote_inputs := {}
# Client: my lobby choice and, during a match, my slot.
var my_choice := {"team": 0, "character": "santa", "ready": false}
var my_slot := -1
var host_address := ""
var status_text := ""
var web_server: WebServer


func is_host() -> bool:
	return role == Role.HOST


func is_client() -> bool:
	return role == Role.CLIENT


func wants_client() -> bool:
	return OS.has_feature("web") or client_address_from_cmdline() != ""


func client_address_from_cmdline() -> String:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--client")
	if i >= 0:
		return args[i + 1] if i + 1 < args.size() else "127.0.0.1"
	return ""


func host() -> void:
	if role == Role.HOST:
		return
	peer = _new_peer()
	var err := peer.create_server(WS_PORT)
	if err != OK:
		status_text = "Couldn't open port %d for phones (error %d)" % [WS_PORT, err]
		push_warning(status_text)
		return
	multiplayer.multiplayer_peer = peer
	role = Role.HOST
	if not multiplayer.peer_connected.is_connected(_on_peer_connected):
		multiplayer.peer_connected.connect(_on_peer_connected)
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	web_server = WebServer.new()
	add_child(web_server)
	web_server.start(HTTP_PORT)


func join(address: String) -> void:
	host_address = address
	peer = _new_peer()
	var url := address if address.begins_with("ws") else "ws://%s:%d" % [address, WS_PORT]
	var err := peer.create_client(url)
	if err != OK:
		status_text = "Couldn't connect to %s" % url
		return
	multiplayer.multiplayer_peer = peer
	role = Role.CLIENT
	status_text = "Connecting to %s..." % address
	if not multiplayer.connected_to_server.is_connected(_on_connected):
		multiplayer.connected_to_server.connect(_on_connected)
		multiplayer.connection_failed.connect(_on_connection_failed)
		multiplayer.server_disconnected.connect(_on_server_disconnected)


# Snapshots are frequent; roomy buffers stop a slow phone frame from dropping them.
func _new_peer() -> WebSocketMultiplayerPeer:
	var p := WebSocketMultiplayerPeer.new()
	p.inbound_buffer_size = 1 << 22
	p.outbound_buffer_size = 1 << 22
	p.max_queued_packets = 8192
	return p


func web_host_address() -> String:
	if OS.has_feature("web"):
		var h = JavaScriptBridge.eval("location.hostname", true)
		if h is String and h != "":
			return h
	return "127.0.0.1"


# Home Wi-Fi is almost always 192.168.x.x; 172.16-31 is usually a virtual adapter (WSL, Hyper-V), so it goes last.
func lan_addresses() -> Array[String]:
	var home: Array[String] = []
	var other: Array[String] = []
	var virtual: Array[String] = []
	for a in IP.get_local_addresses():
		if a.begins_with("192.168."):
			home.append(a)
		elif a.begins_with("10."):
			other.append(a)
		elif a.begins_with("172."):
			var second := a.split(".")[1].to_int()
			if second >= 16 and second <= 31:
				virtual.append(a)
	return home + other + virtual


func join_url() -> String:
	var ips := lan_addresses()
	if ips.is_empty():
		return ""
	return "http://%s:%d" % [ips[0], HTTP_PORT]


func peer_count() -> int:
	return remote_players.size()


func _on_peer_connected(id: int) -> void:
	if remote_players.size() >= MAX_PLAYERS - 1:
		peer.disconnect_peer(id)
		return
	remote_players[id] = {"name": "Phone %d" % (remote_players.size() + 1), "team": remote_players.size() % 2, "character": "santa", "ready": false}
	var inp := PlayerInput.new()
	inp.kind = PlayerInput.Kind.NET
	remote_inputs[id] = inp
	_broadcast_lobby()


func _on_peer_disconnected(id: int) -> void:
	remote_players.erase(id)
	if remote_inputs.has(id):
		remote_inputs[id].net_clear()
	_broadcast_lobby()


func _broadcast_lobby() -> void:
	lobby_changed.emit()
	if role == Role.HOST and multiplayer.get_peers().size() > 0:
		lobby_state.rpc(remote_players)


func _on_connected() -> void:
	status_text = "Connected"
	joined.emit()
	submit_lobby.rpc_id(1, my_choice.team, my_choice.character, my_choice.ready)


func _on_connection_failed() -> void:
	status_text = "Couldn't reach the host. Is the game running on the PC?"
	role = Role.OFFLINE
	connection_lost.emit()


func _on_server_disconnected() -> void:
	status_text = "Lost connection to the host"
	role = Role.OFFLINE
	multiplayer.multiplayer_peer = null
	connection_lost.emit()
	if get_tree().current_scene and get_tree().current_scene.name != "ClientLobby":
		get_tree().change_scene_to_file("res://scenes/client_lobby.tscn")


# Client leaving a match screen: go back to the lobby but stay connected.
func leave() -> void:
	my_slot = -1
	my_choice.ready = false
	send_choice()


func send_choice() -> void:
	if role == Role.CLIENT and multiplayer.multiplayer_peer and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		submit_lobby.rpc_id(1, my_choice.team, my_choice.character, my_choice.ready)


@rpc("any_peer", "reliable")
func submit_lobby(team: int, character: String, ready: bool) -> void:
	if role != Role.HOST:
		return
	var id := multiplayer.get_remote_sender_id()
	if not remote_players.has(id) or not Characters.CLASSES.has(character):
		return
	var p: Dictionary = remote_players[id]
	p.team = clampi(team, 0, 1)
	p.character = character
	p.ready = ready
	_broadcast_lobby()


@rpc("authority", "reliable")
func lobby_state(players: Dictionary) -> void:
	remote_players = players
	lobby_changed.emit()


# Host: tell every client to load the match. configs include every player, local and remote.
func start_remote_match(configs: Array) -> void:
	for c in configs:
		if c.has("peer"):
			begin_match.rpc_id(c.peer, configs, c.slot)


@rpc("authority", "reliable")
func begin_match(configs: Array, slot: int) -> void:
	my_slot = slot
	my_choice.ready = false
	Game.player_configs = configs
	get_tree().change_scene_to_file("res://scenes/match.tscn")


func end_remote_match() -> void:
	if role == Role.HOST and multiplayer.get_peers().size() > 0:
		match_finished.rpc()
	for id in remote_players:
		remote_players[id].ready = false
	_broadcast_lobby()


@rpc("authority", "reliable")
func match_finished() -> void:
	my_slot = -1
	get_tree().change_scene_to_file("res://scenes/client_lobby.tscn")


@rpc("any_peer", "unreliable_ordered")
func client_input(move: Vector2, yaw: float, pitch: float, held: int, pressed: int) -> void:
	if role != Role.HOST:
		return
	var inp: PlayerInput = remote_inputs.get(multiplayer.get_remote_sender_id())
	if inp:
		inp.net_apply(move, yaw, pitch, held, pressed)


@rpc("authority", "unreliable_ordered")
func snapshot(data: Array) -> void:
	var m := get_tree().current_scene
	if m and m.has_method("apply_snapshot"):
		m.apply_snapshot(data)


func send_snapshot(data: Array) -> void:
	if role == Role.HOST and multiplayer.get_peers().size() > 0:
		snapshot.rpc(data)
