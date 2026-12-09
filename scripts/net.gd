extends Node

# One mode for everything: the PC always hosts the authoritative match. Local players are
# local inputs; phones (web build) and other copies of the game join as clients over WebSocket.

signal lobby_changed
signal joined
signal connection_lost

const WS_PORT := 8910
const HTTP_PORT := 8080
const SNAPSHOT_RATE := 30.0
const RECONNECT_INTERVAL := 2.0
const RECONNECT_GIVE_UP := 180.0
# A locked phone can leave a socket that looks open but is dead; no snapshots this long means reconnect.
const STALE_SECONDS := 4.0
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
var ws_port := WS_PORT
# Client: identifies this phone across reconnects, so the host can hand back its player.
var token := ""
var _ever_connected := false
var _reconnect_left := 0.0
var _reconnect_t := 0.0
var _last_packet := 0.0
# Host: peer_id -> token, and token -> {slot, info, input} for phones in the running match.
var peer_tokens := {}
var match_seats := {}
var match_configs: Array = []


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
	var err := peer.create_server(ws_port)
	if err != OK:
		status_text = "Couldn't open port %d for phones (error %d)" % [ws_port, err]
		push_warning(status_text)
		return
	multiplayer.multiplayer_peer = peer
	role = Role.HOST
	if not multiplayer.peer_connected.is_connected(_on_peer_connected):
		multiplayer.peer_connected.connect(_on_peer_connected)
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	web_server = WebServer.new()
	add_child(web_server)
	if ws_port == WS_PORT:
		web_server.start(HTTP_PORT)


func join(address: String) -> void:
	if token == "":
		token = _make_token()
	host_address = address
	peer = _new_peer()
	var url := address if address.begins_with("ws") else "ws://%s:%d" % [address, ws_port]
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


func _make_token() -> String:
	if OS.has_feature("web"):
		# sessionStorage survives a reload of the same tab, so a reloaded phone gets its player back too.
		var t = JavaScriptBridge.eval("(function(){try{var t=sessionStorage.getItem('santaToken');if(!t){t=Math.random().toString(36).slice(2)+Date.now().toString(36);sessionStorage.setItem('santaToken',t);}return t;}catch(e){return '';}})()", true)
		if t is String and t != "":
			return t
	var c := Crypto.new()
	return c.generate_random_bytes(12).hex_encode()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Tests pass --ws-port so they can run beside a real game on the default port.
	var args := OS.get_cmdline_user_args()
	var i := args.find("--ws-port")
	if i >= 0 and i + 1 < args.size():
		ws_port = args[i + 1].to_int()


func reconnecting() -> bool:
	return _reconnect_left > 0.0


func _process(delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if role == Role.HOST and now - _last_packet >= 1.0:
		_last_packet = now
		if multiplayer.get_peers().size() > 0:
			ping.rpc()
	if role == Role.CLIENT and _connected_now():
		# A long frame means the page was frozen (screen locked); give queued packets a moment to land.
		if delta > 1.0:
			_last_packet = now
		elif now - _last_packet > STALE_SECONDS:
			_drop_and_reconnect("Connection stalled, reconnecting...")
	if _reconnect_left > 0.0 and role == Role.OFFLINE:
		_reconnect_left -= delta
		_reconnect_t -= delta
		if _reconnect_t <= 0.0:
			_reconnect_t = RECONNECT_INTERVAL
			join(host_address)
		elif _reconnect_left <= 0.0:
			status_text = "Lost connection to the host. Tap Retry to try again."
			connection_lost.emit()


func _connected_now() -> bool:
	return multiplayer.multiplayer_peer != null and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func _drop_and_reconnect(text: String) -> void:
	if peer:
		peer.close()
	multiplayer.multiplayer_peer = null
	role = Role.OFFLINE
	status_text = text
	_reconnect_left = RECONNECT_GIVE_UP
	_reconnect_t = 0.5
	connection_lost.emit()
	if get_tree().current_scene and get_tree().current_scene.name != "ClientLobby":
		get_tree().change_scene_to_file("res://scenes/client_lobby.tscn")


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
	remote_players[id] = {"name": "Phone %d" % (remote_players.size() + 1), "team": remote_players.size() % 2, "character": "santa", "ready": false}
	var inp := PlayerInput.new()
	inp.kind = PlayerInput.Kind.NET
	remote_inputs[id] = inp
	_broadcast_lobby()


func _on_peer_disconnected(id: int) -> void:
	remote_players.erase(id)
	if remote_inputs.has(id):
		remote_inputs[id].net_clear()
		remote_inputs.erase(id)
	peer_tokens.erase(id)
	_broadcast_lobby()


func _broadcast_lobby() -> void:
	lobby_changed.emit()
	if role == Role.HOST and multiplayer.get_peers().size() > 0:
		map_state.rpc(Game.map_id)
		lobby_state.rpc(remote_players)


func _on_connected() -> void:
	status_text = "Connected"
	_ever_connected = true
	_reconnect_left = 0.0
	_last_packet = Time.get_ticks_msec() / 1000.0
	joined.emit()
	hello.rpc_id(1, token, my_choice.team, my_choice.character, my_choice.ready)


func _on_connection_failed() -> void:
	role = Role.OFFLINE
	multiplayer.multiplayer_peer = null
	if _ever_connected and _reconnect_left > 0.0:
		status_text = "Reconnecting to the host..."
	else:
		status_text = "Couldn't reach the host. Is the game running on the PC?"
	connection_lost.emit()


func _on_server_disconnected() -> void:
	_drop_and_reconnect("Lost connection, reconnecting...")


# Retry button: start over, keeping the token so a running match still recognises this phone.
func retry() -> void:
	_reconnect_left = 0.0
	join(host_address if host_address != "" else web_host_address())


@rpc("any_peer", "reliable")
func hello(client_token: String, team: int, character: String, ready: bool) -> void:
	if role != Role.HOST:
		return
	var id := multiplayer.get_remote_sender_id()
	if not remote_players.has(id):
		return
	for other in peer_tokens.keys():
		if peer_tokens[other] == client_token and other != id:
			_on_peer_disconnected(other)
			peer.disconnect_peer(other)
	peer_tokens[id] = client_token
	var seat: Dictionary = match_seats.get(client_token, {})
	if seat.is_empty():
		_apply_choice(id, team, character, ready)
		return
	remote_players[id] = seat.info.duplicate()
	remote_players[id].ready = false
	remote_inputs[id] = seat.input
	seat.input.net_clear()
	for c in match_configs:
		if c.slot == seat.slot:
			c.peer = id
	_broadcast_lobby()
	begin_match.rpc_id(id, match_configs, seat.slot)


# Client leaving a match screen: go back to the lobby but stay connected.
func leave() -> void:
	my_slot = -1
	my_choice.ready = false
	if role == Role.CLIENT and _connected_now():
		left_match.rpc_id(1)
	send_choice()


@rpc("any_peer", "reliable")
func left_match() -> void:
	if role == Role.HOST:
		match_seats.erase(peer_tokens.get(multiplayer.get_remote_sender_id(), ""))


func send_choice() -> void:
	if role == Role.CLIENT and multiplayer.multiplayer_peer and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
		submit_lobby.rpc_id(1, my_choice.team, my_choice.character, my_choice.ready)


@rpc("any_peer", "reliable")
func submit_lobby(team: int, character: String, ready: bool) -> void:
	if role != Role.HOST:
		return
	_apply_choice(multiplayer.get_remote_sender_id(), team, character, ready)


func _apply_choice(id: int, team: int, character: String, ready: bool) -> void:
	if not remote_players.has(id) or not Characters.CLASSES.has(character):
		return
	var p: Dictionary = remote_players[id]
	p.team = clampi(team, 0, 1)
	p.character = character
	p.ready = ready
	_broadcast_lobby()


@rpc("authority", "unreliable")
func ping() -> void:
	_last_packet = Time.get_ticks_msec() / 1000.0


@rpc("authority", "reliable")
func lobby_state(players: Dictionary) -> void:
	_last_packet = Time.get_ticks_msec() / 1000.0
	remote_players = players
	lobby_changed.emit()


# Host: tell every client to load the match. configs include every player, local and remote.
func start_remote_match(configs: Array) -> void:
	match_configs = configs.duplicate(true)
	match_seats.clear()
	for c in configs:
		if c.has("peer") and peer_tokens.has(c.peer):
			match_seats[peer_tokens[c.peer]] = {"slot": c.slot, "info": remote_players[c.peer].duplicate(), "input": remote_inputs[c.peer]}
	for c in configs:
		if c.has("peer"):
			begin_match.rpc_id(c.peer, configs, c.slot)


@rpc("authority", "reliable")
func begin_match(configs: Array, slot: int) -> void:
	my_slot = slot
	_last_packet = Time.get_ticks_msec() / 1000.0
	my_choice.ready = false
	if not configs.is_empty() and Game.MAPS.has(configs[0].get("map", "")):
		Game.map_id = configs[0].map
	Game.player_configs = configs
	get_tree().change_scene_to_file("res://scenes/match.tscn")


func end_remote_match() -> void:
	match_seats.clear()
	match_configs = []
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
	_last_packet = Time.get_ticks_msec() / 1000.0
	var m := get_tree().current_scene
	if m and m.has_method("apply_snapshot"):
		m.apply_snapshot(data)


func send_snapshot(data: Array) -> void:
	if role == Role.HOST and multiplayer.get_peers().size() > 0:
		snapshot.rpc(data)


# Host: switch map from character select and tell every phone.
func set_map(id: String) -> void:
	if Game.MAPS.has(id):
		Game.map_id = id
		_broadcast_lobby()


# Lobby display only: the match itself takes its map from the "map" key in the begin_match configs.
@rpc("authority", "reliable")
func map_state(id: String) -> void:
	if Game.MAPS.has(id):
		Game.map_id = id
