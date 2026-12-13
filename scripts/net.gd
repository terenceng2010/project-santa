extends Node

# One authoritative match for everything. Either the PC hosts (local split-screen players plus
# phones on home Wi-Fi), or a headless dedicated server hosts (started with `-- --server`) and
# every player joins over WebSocket, from a browser or from a desktop copy run with --client.

signal lobby_changed
signal joined
signal connection_lost
signal force_start_requested

const WS_PORT := 8910
const HTTP_PORT := 8080
const SNAPSHOT_RATE := 30.0
const RECONNECT_INTERVAL := 2.0
const RECONNECT_GIVE_UP := 180.0
# A locked phone can leave a socket that looks open but is dead; no snapshots this long means reconnect.
const STALE_SECONDS := 4.0
# Clients show other players this far in the past, so there are always two snapshots to blend between.
const INTERP_MS := 100
# Hitscan shots from remote players are checked against where targets were this long ago at most.
const MAX_REWIND_MS := 300
const NAME_MAX := 16
# Order of the button bits in client input packets.
const BUTTONS := ["fire", "jump", "switch", "interact", "drop", "melee", "zoom", "w1", "w2", "w3", "w4"]

enum Role { OFFLINE, HOST, CLIENT }

var role := Role.OFFLINE
var peer: WebSocketMultiplayerPeer
# Host: peer_id -> {name, team, character, ready, ping, leader}. Clients get a copy via lobby_state.
var remote_players := {}
# Lobby-wide facts the host shares with clients: countdown, in_match, dedicated.
var lobby_info := {}
# Host only: peer_id -> PlayerInput fed by that client's packets.
var remote_inputs := {}
# Client: my lobby choice and, during a match, my slot.
var my_choice := {"team": 0, "character": "penguin", "ready": false}
var my_name := ""
var join_code := ""
var my_slot := -1
var host_address := ""
var status_text := ""
var web_server: WebServer
var ws_port := WS_PORT
# Dedicated server settings, from the command line.
var dedicated := false
var bind_address := "*"
var server_code := ""
# Host: check remote players' hitscan shots against where they saw their targets (off: --no-lag-comp).
var lag_comp := true
# The address friends use from the internet, shown on the TV when the PC hosts through a tunnel.
var public_url := ""
# Client: identifies this device across reconnects, so the host can hand back its player.
var token := ""
var refused := false
# Why the host turned us away: "code" (wrong or missing join code) or "version" (old page).
var refused_kind := ""
# Fingerprint of this build's network messages. Godot matches remote calls by their position in
# this list, so a page exported from older code would silently call the wrong functions. The host
# and each client swap fingerprints before anything else and refuse a mismatch with a clear message.
var protocol := ""
const HANDSHAKE := "SANTA-PROTOCOL:"
# Host: peers whose fingerprint matched; nothing else they send is acted on until then.
var _verified := {}
# Host: last time a device with an out-of-date page tried to join (msec), for the lobby warning.
var stale_page_at := -100000
# Client: when we connected, and whether the host's fingerprint has arrived.
var _connected_at := 0
var _handshake_done := false
var _host_matches := false
var _session_up := false
# Client: the host's fingerprint, to show next to ours when they differ.
var host_protocol := ""
var _ever_connected := false
var _first_tries := 0
var _reconnect_left := 0.0
var _reconnect_t := 0.0
var _last_packet := 0.0
var _ping_t := 0.0
# Host: peer_id -> token, and token -> {slot, info, input} for clients in the running match.
var peer_tokens := {}
var match_seats := {}
var match_configs: Array = []
var _join_order := 0
# Host: tokens of clients in the match that haven't finished loading it yet. Nobody moves until
# this is empty (or the match's load timeout passes), so a slow phone doesn't start behind.
var _loading_tokens := {}
var _pending_kicks := {}
# Client: round trip and the offset that turns local msec into host msec.
var rtt_ms := -1.0
var clock_offset := 0.0
var _clock_samples: Array = []
var input_seq := 0
# Client: simulated network lag for testing (ms, round trip), from --fake-lag or ?lag= in the page URL.
var fake_lag_ms := 0
var _delayed: Array = []
var _last_due := 0
# Client stats for the network overlay (F3).
var show_stats := false
var snapshot_bytes := 0.0
var snapshots_per_sec := 0.0
var _snap_count := 0
var _snap_bytes_acc := 0
var _stats_t := 0.0


func is_host() -> bool:
	return role == Role.HOST


func is_client() -> bool:
	return role == Role.CLIENT


func wants_client() -> bool:
	return not dedicated and (OS.has_feature("web") or client_address_from_cmdline() != "")


func client_address_from_cmdline() -> String:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--client")
	if i >= 0:
		return args[i + 1] if i + 1 < args.size() and not args[i + 1].begins_with("--") else "127.0.0.1"
	return ""


func _arg(flag: String, fallback: String) -> String:
	var args := OS.get_cmdline_user_args()
	var i := args.find(flag)
	if i >= 0 and i + 1 < args.size():
		return args[i + 1]
	return fallback


# Web only: a value from the page URL, like ?code=ABCD.
func url_param(key: String) -> String:
	if not OS.has_feature("web"):
		return ""
	var v = JavaScriptBridge.eval("(function(){try{return new URLSearchParams(location.search).get(%s)||'';}catch(e){return '';}})()" % JSON.stringify(key), true)
	return v if v is String else ""


func host() -> void:
	if role == Role.HOST:
		return
	peer = _new_peer()
	var err := peer.create_server(ws_port, bind_address)
	if err != OK:
		status_text = "Couldn't open port %d for phones (error %d)" % [ws_port, err]
		push_warning(status_text)
		return
	multiplayer.multiplayer_peer = peer
	# Clients only ever talk to the host; nobody relays packets to another client.
	(multiplayer as SceneMultiplayer).server_relay = false
	role = Role.HOST
	if not multiplayer.peer_connected.is_connected(_on_peer_connected):
		multiplayer.peer_connected.connect(_on_peer_connected)
		multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	_listen_for_handshake()
	web_server = WebServer.new()
	web_server.ws_port = ws_port
	add_child(web_server)
	var http_port := _arg("--http-port", str(HTTP_PORT) if ws_port == WS_PORT else "0").to_int()
	if http_port > 0:
		web_server.start(http_port, bind_address)
	log_line("%s" % BuildInfo.label())
	log_line("Hosting on port %d%s%s" % [ws_port, " (bound to %s)" % bind_address if bind_address != "*" else "", ", join code required" if server_code != "" else ""])


func join(address: String) -> void:
	if token == "":
		token = _make_token()
	refused = false
	refused_kind = ""
	_handshake_done = false
	_host_matches = false
	_session_up = false
	host_address = address
	peer = _new_peer()
	var url := address if address.begins_with("ws") else "ws://%s:%d" % [address, ws_port]
	var err := peer.create_client(url)
	if err != OK:
		status_text = "Couldn't connect to %s" % url
		return
	multiplayer.multiplayer_peer = peer
	role = Role.CLIENT
	status_text = "Connecting..."
	if not multiplayer.connected_to_server.is_connected(_on_connected):
		multiplayer.connected_to_server.connect(_on_connected)
		multiplayer.connection_failed.connect(_on_connection_failed)
		multiplayer.server_disconnected.connect(_on_server_disconnected)
	_listen_for_handshake()


# Where a client connects when nobody said: the page's own server. An https page goes through
# the web server's /ws path (Caddy, or a Cloudflare tunnel); a plain http page is home Wi-Fi.
func default_server_url() -> String:
	var cmd := client_address_from_cmdline()
	if cmd != "":
		return cmd
	var override := url_param("ws")
	if override != "":
		return override
	if OS.has_feature("web"):
		var loc = JavaScriptBridge.eval("location.protocol + '//' + location.host", true)
		if loc is String and loc.begins_with("https://"):
			return "wss://%s/ws" % loc.trim_prefix("https://")
	return web_host_address()


func _make_token() -> String:
	if OS.has_feature("web"):
		# sessionStorage survives a reload of the same tab, so a reloaded page gets its player back too.
		var t = JavaScriptBridge.eval("(function(){try{var t=sessionStorage.getItem('santaToken');if(!t){t=Math.random().toString(36).slice(2)+Date.now().toString(36);sessionStorage.setItem('santaToken',t);}return t;}catch(e){return '';}})()", true)
		if t is String and t != "":
			return t
	var c := Crypto.new()
	return c.generate_random_bytes(12).hex_encode()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# "<code hash>|<network functions hash>". The code hash is the strict check; the second part
	# covers a build made without the stamp plugin.
	protocol = "%s|%s" % [BuildInfo.code_hash(), _protocol_fingerprint()]
	var args := OS.get_cmdline_user_args()
	# Tests pass --ws-port so they can run beside a real game on the default port.
	ws_port = _arg("--ws-port", str(WS_PORT)).to_int()
	dedicated = args.has("--server") or OS.has_feature("dedicated_server")
	bind_address = _arg("--bind", "*")
	lag_comp = not args.has("--no-lag-comp")
	server_code = _arg("--code", OS.get_environment("SANTA_JOIN_CODE")).strip_edges().to_upper()
	public_url = _arg("--public-url", OS.get_environment("SANTA_PUBLIC_URL")).strip_edges()
	fake_lag_ms = _arg("--fake-lag", url_param("lag")).to_int()
	my_name = _arg("--name", load_setting("name", ""))
	join_code = _arg("--join-code", url_param("code")).strip_edges().to_upper()
	if join_code == "":
		join_code = load_setting("code", "")


func log_line(text: String) -> void:
	if dedicated or OS.has_feature("dedicated_server"):
		print("[%s] %s" % [Time.get_datetime_string_from_system(false, true), text])


func reconnecting() -> bool:
	return _reconnect_left > 0.0


func _process(delta: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if role == Role.HOST and now - _last_packet >= 1.0:
		_last_packet = now
		if multiplayer.get_peers().size() > 0:
			ping.rpc()
		_kick_stragglers()
		# Hand the room on once the leader's grace runs out.
		if dedicated:
			var lead := leader_id()
			for id in remote_players:
				if bool(remote_players[id].get("leader", false)) != (id == lead):
					_broadcast_lobby()
					break
	if role == Role.CLIENT and _connected_now():
		# A long frame means the page was frozen (screen locked); give queued packets a moment to land.
		if delta > 1.0:
			_last_packet = now
		elif now - _last_packet > STALE_SECONDS + fake_lag_ms / 1000.0:
			_drop_and_reconnect("Connection stalled, reconnecting...")
		# A host from before the handshake never sends its fingerprint.
		if not _handshake_done and Time.get_ticks_msec() - _connected_at > 3000:
			_refuse_version()
			return
		_ping_t -= delta
		if _ping_t <= 0.0:
			_ping_t = 1.0
			_send(&"ping_req", [Time.get_ticks_msec(), int(rtt_ms)])
	_run_delayed()
	_stats_t += delta
	if _stats_t >= 1.0:
		snapshots_per_sec = _snap_count / _stats_t
		snapshot_bytes = _snap_bytes_acc / maxf(1.0, float(_snap_count))
		_snap_count = 0
		_snap_bytes_acc = 0
		_stats_t = 0.0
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
	_delayed.clear()
	_reconnect_left = RECONNECT_GIVE_UP
	_reconnect_t = 0.5
	connection_lost.emit()
	if get_tree().current_scene and get_tree().current_scene.name != "ClientLobby":
		get_tree().change_scene_to_file("res://scenes/client_lobby.tscn")


# Snapshots are frequent; roomy buffers stop a slow frame from dropping them.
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


# Settings that should survive a restart: the player's name and the last join code.
func load_setting(key: String, fallback: String) -> String:
	if OS.has_feature("web"):
		var v = JavaScriptBridge.eval("(function(){try{return localStorage.getItem(%s)||'';}catch(e){return '';}})()" % JSON.stringify("santa_" + key), true)
		return v if v is String and v != "" else fallback
	var cfg := ConfigFile.new()
	if cfg.load("user://settings.cfg") == OK:
		return str(cfg.get_value("net", key, fallback))
	return fallback


func save_setting(key: String, value: String) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("(function(){try{localStorage.setItem(%s,%s);}catch(e){}})()" % [JSON.stringify("santa_" + key), JSON.stringify(value)], true)
		return
	var cfg := ConfigFile.new()
	cfg.load("user://settings.cfg")
	cfg.set_value("net", key, value)
	cfg.save("user://settings.cfg")


static func clean_name(n: String) -> String:
	var out := ""
	for ch in n.strip_edges():
		if ch.unicode_at(0) >= 32:
			out += ch
	return out.substr(0, NAME_MAX).strip_edges()


# --- Version handshake -------------------------------------------------------------------------

func _protocol_fingerprint() -> String:
	# Only the names of the network functions (sorted, as Godot numbers them), so the fingerprint is
	# the same in the editor, a desktop export and a web export of the same code.
	var names: Array = []
	var cfg = get_script().get_rpc_config() if get_script().has_method("get_rpc_config") else null
	if cfg is Dictionary and not cfg.is_empty():
		names = cfg.keys().map(func(n): return str(n))
	else:
		names = get_script().get_script_method_list().map(func(m): return str(m.name))
	names.sort()
	return ",".join(names).md5_text().substr(0, 6)


# Same code if both know their code hash; otherwise at least the same network functions.
static func same_version(a: String, b: String) -> bool:
	var pa := a.split("|")
	var pb := b.split("|")
	if pa.size() < 2 or pb.size() < 2:
		return a == b
	if pa[0] != "" and pb[0] != "":
		return pa[0] == pb[0]
	return pa[1] == pb[1]


static func short_version(p: String) -> String:
	var parts := p.split("|")
	return parts[0].substr(0, 6) if parts[0] != "" else "net " + parts[-1]


func _listen_for_handshake() -> void:
	var sm := multiplayer as SceneMultiplayer
	if not sm.peer_packet.is_connected(_on_peer_packet):
		sm.peer_packet.connect(_on_peer_packet)


func _send_handshake(to_id: int) -> void:
	(multiplayer as SceneMultiplayer).send_bytes((HANDSHAKE + protocol).to_utf8_buffer(), to_id)


func _on_peer_packet(id: int, packet: PackedByteArray) -> void:
	var text := packet.get_string_from_utf8()
	if not text.begins_with(HANDSHAKE):
		return
	var theirs := text.trim_prefix(HANDSHAKE)
	if role == Role.HOST:
		if same_version(theirs, protocol):
			_verified[id] = true
		else:
			_stale_peer(id)
	elif role == Role.CLIENT:
		# In a browser this can arrive before "connected" does, so hello waits for whichever is last.
		_handshake_done = true
		host_protocol = theirs
		_host_matches = same_version(theirs, protocol)
		if not _host_matches:
			_refuse_version()
		elif _session_up:
			_send_hello()


func _refuse_version() -> void:
	refused = true
	refused_kind = "version"
	status_text = "This page is from a different version of the game than the host (this page: build %s, host: %s). Reload the page. If that doesn't help, the host needs to export the web build again (see the README)." % [short_version(protocol), "build " + short_version(host_protocol) if host_protocol != "" else "a build from before version checks"]
	if peer:
		peer.close()
	connection_lost.emit()


func _stale_peer(id: int) -> void:
	stale_page_at = Time.get_ticks_msec()
	log_line("A device with a different game version tried to join")
	lobby_changed.emit()
	_pending_kicks[id] = Time.get_ticks_msec() + 1500


# Host: true when the calling peer has shown a matching fingerprint.
func _from_verified() -> bool:
	return _verified.has(multiplayer.get_remote_sender_id())


func stale_page_recently() -> bool:
	return Time.get_ticks_msec() - stale_page_at < 30000


# --- Host side -------------------------------------------------------------------------------

func _on_peer_connected(id: int) -> void:
	# A peer only joins the lobby once its fingerprint matches and its hello arrives (with the right
	# join code). A page from before the handshake never sends one and is let go after 10 s.
	_pending_kicks[id] = Time.get_ticks_msec() + 10000
	_send_handshake(id)


func _on_peer_disconnected(id: int) -> void:
	_pending_kicks.erase(id)
	_verified.erase(id)
	if remote_players.has(id):
		log_line("%s left" % remote_players[id].name)
		if peer_tokens.has(id):
			_token_order[peer_tokens[id]] = [remote_players[id].get("order", 0), Time.get_ticks_msec(), remote_players[id].name]
	remote_players.erase(id)
	if remote_inputs.has(id):
		remote_inputs[id].net_clear()
		remote_inputs.erase(id)
	peer_tokens.erase(id)
	_last_ping_req.erase(id)
	_broadcast_lobby()


func _kick_stragglers() -> void:
	var now := Time.get_ticks_msec()
	for id in _pending_kicks.keys():
		if now >= _pending_kicks[id]:
			_pending_kicks.erase(id)
			if not remote_players.has(id) and multiplayer.get_peers().has(id):
				# Silent for 10 s without a fingerprint: a page from before the handshake existed.
				if not _verified.has(id):
					stale_page_at = Time.get_ticks_msec()
					lobby_changed.emit()
				peer.disconnect_peer(id)


func _broadcast_lobby() -> void:
	var leader := leader_id()
	for id in remote_players:
		remote_players[id].leader = id == leader
	lobby_info.dedicated = dedicated
	lobby_info.build = BuildInfo.label()
	lobby_info.tags = Game.name_tags
	lobby_changed.emit()
	if role == Role.HOST and multiplayer.get_peers().size() > 0:
		map_state.rpc(Game.map_id)
		lobby_state.rpc(remote_players, lobby_info)


# On a dedicated server the earliest arrival still here runs the room (can start without stragglers).
# The leader is remembered by browser token. A leader who drops, or whose page stops answering
# (no ping for 3 s or a ping over 500 ms, as a background or frozen tab does), keeps the role for
# LEADER_GRACE_MS; back within that, nothing changes. After it the earliest arrival who is still
# answering takes over and keeps it.
const LEADER_GRACE_MS := 10000
var _leader_token := ""
var _leader_bad_since := -1
var _last_ping_req := {}
# token -> [join order, msec it left, name]: a player back within the grace keeps their place in the queue.
var _token_order := {}


func _responsive(id: int) -> bool:
	var now := Time.get_ticks_msec()
	return now - int(_last_ping_req.get(id, now)) < 3000 and int(remote_players[id].get("ping", -1)) < 500


func _id_for_token(t: String) -> int:
	for id in peer_tokens:
		if peer_tokens[id] == t and remote_players.has(id):
			return id
	return 0


func leader_id() -> int:
	if not dedicated:
		return 0
	var now := Time.get_ticks_msec()
	if _leader_token != "":
		var cur := _id_for_token(_leader_token)
		if cur != 0 and _responsive(cur):
			_leader_bad_since = -1
			return cur
		if _leader_bad_since < 0:
			_leader_bad_since = now
		if now - _leader_bad_since < LEADER_GRACE_MS:
			return cur
	var best := 0
	var best_order := 1 << 30
	for pass_ in 2:
		for id in remote_players:
			var o: int = remote_players[id].get("order", 0)
			if o < best_order and (pass_ == 1 or _responsive(id)):
				best_order = o
				best = id
		if best != 0:
			break
	if best != 0:
		_leader_token = peer_tokens.get(best, "")
		_leader_bad_since = -1
	return best


func set_lobby_info(key: String, value) -> void:
	if lobby_info.get(key) == value:
		return
	lobby_info[key] = value
	_broadcast_lobby()


@rpc("any_peer", "reliable")
func hello(client_token: String, client_name: String, code: String, team: int, character: String, ready: bool) -> void:
	if not _from_verified():
		return
	if role != Role.HOST:
		return
	var id := multiplayer.get_remote_sender_id()
	if server_code != "" and code.strip_edges().to_upper() != server_code:
		log_line("Refused a join with the wrong code")
		refused_join.rpc_id(id, "Wrong join code" if code != "" else "This game needs a join code")
		_pending_kicks[id] = Time.get_ticks_msec() + 1500
		return
	_pending_kicks.erase(id)
	for other in peer_tokens.keys():
		if peer_tokens[other] == client_token and other != id:
			_on_peer_disconnected(other)
			peer.disconnect_peer(other)
	peer_tokens[id] = client_token
	var nm := clean_name(client_name)
	var seat: Dictionary = match_seats.get(client_token, {})
	if seat.is_empty():
		_join_order += 1
		var order := _join_order
		var fallback := "Player %d" % _join_order
		var back: Array = _token_order.get(client_token, [])
		if not back.is_empty() and Time.get_ticks_msec() - int(back[1]) < LEADER_GRACE_MS:
			order = back[0]
			fallback = back[2]
		_token_order.erase(client_token)
		remote_players[id] = {"name": nm if nm != "" else fallback, "team": remote_players.size() % 2, "character": "penguin", "ready": false, "ping": -1, "order": order}
		var inp := PlayerInput.new()
		inp.kind = PlayerInput.Kind.NET
		remote_inputs[id] = inp
		log_line("%s joined (%d in the lobby)" % [remote_players[id].name, remote_players.size()])
		_apply_choice(id, team, character, ready)
		return
	remote_players[id] = seat.info.duplicate()
	remote_players[id].ready = false
	remote_inputs[id] = seat.input
	seat.input.net_clear()
	for c in match_configs:
		if c.slot == seat.slot:
			c.peer = id
	log_line("%s rejoined the match" % remote_players[id].name)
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
	if not _from_verified():
		return
	if role == Role.HOST:
		match_seats.erase(peer_tokens.get(multiplayer.get_remote_sender_id(), ""))


func send_choice() -> void:
	if role == Role.CLIENT and _connected_now():
		submit_lobby.rpc_id(1, my_choice.team, my_choice.character, my_choice.ready, my_name)


@rpc("any_peer", "reliable")
func submit_lobby(team: int, character: String, ready: bool, client_name: String) -> void:
	if not _from_verified():
		return
	if role != Role.HOST:
		return
	var id := multiplayer.get_remote_sender_id()
	var nm := clean_name(client_name)
	if remote_players.has(id) and nm != "":
		remote_players[id].name = nm
	_apply_choice(id, team, character, ready)


func _apply_choice(id: int, team: int, character: String, ready: bool) -> void:
	if not remote_players.has(id) or not Characters.CLASSES.has(character):
		return
	var p: Dictionary = remote_players[id]
	p.team = clampi(team, 0, 1)
	p.character = character
	p.ready = ready
	_broadcast_lobby()


# On a dedicated server the room leader starts the match, picks the map and turns name tags on or off.
func request_map(dir: int) -> void:
	if role == Role.CLIENT and _connected_now():
		leader_map.rpc_id(1, dir)


func request_tags(on: bool) -> void:
	if role == Role.CLIENT and _connected_now():
		leader_tags.rpc_id(1, on)


@rpc("any_peer", "reliable")
func leader_map(dir: int) -> void:
	if not _from_verified():
		return
	if role == Role.HOST and dedicated and multiplayer.get_remote_sender_id() == leader_id() and not lobby_info.get("in_match", false):
		Game.cycle_map(signi(dir) if dir != 0 else 1)
		_broadcast_lobby()


@rpc("any_peer", "reliable")
func leader_tags(on: bool) -> void:
	if not _from_verified():
		return
	if role == Role.HOST and dedicated and multiplayer.get_remote_sender_id() == leader_id():
		Game.name_tags = on
		_broadcast_lobby()


func request_start() -> void:
	if role == Role.CLIENT and _connected_now():
		start_now.rpc_id(1)


@rpc("any_peer", "reliable")
func start_now() -> void:
	if not _from_verified():
		return
	if role == Role.HOST and dedicated and multiplayer.get_remote_sender_id() == leader_id():
		if lobby_info.get("in_match", false):
			# After a race the leader takes everyone from the winter house back to the lobby.
			var m := get_tree().current_scene
			if m and m.get("race") and m.race.lounging():
				Game.back_to_menu()
			return
		force_start_requested.emit()


func i_lead() -> bool:
	return role == Role.CLIENT and remote_players.get(multiplayer.get_unique_id(), {}).get("leader", false)


@rpc("any_peer", "unreliable")
func ping_req(client_ms: int, last_rtt: int) -> void:
	if not _from_verified():
		return
	if role != Role.HOST:
		return
	var id := multiplayer.get_remote_sender_id()
	_last_ping_req[id] = Time.get_ticks_msec()
	if remote_players.has(id) and last_rtt >= 0:
		var old: int = remote_players[id].get("ping", -1)
		remote_players[id].ping = last_rtt
		# Only re-send the lobby for a noticeable change, so pings don't flood it.
		if lobby_info.get("in_match", false) == false and absi(old - last_rtt) > 15:
			_broadcast_lobby()
	ping_ack.rpc_id(id, client_ms, Time.get_ticks_msec())


# --- Client side -----------------------------------------------------------------------------

func _on_connected() -> void:
	status_text = "Connected"
	_ever_connected = true
	_first_tries = 0
	_reconnect_left = 0.0
	_last_packet = Time.get_ticks_msec() / 1000.0
	_clock_samples.clear()
	_ping_t = 0.0
	joined.emit()
	# Show the host our fingerprint; hello follows once the host's fingerprint matches ours.
	_connected_at = Time.get_ticks_msec()
	_session_up = true
	_send_handshake(1)
	if _host_matches:
		_send_hello()


func _send_hello() -> void:
	hello.rpc_id(1, token, my_name, join_code, my_choice.team, my_choice.character, my_choice.ready)


func _on_connection_failed() -> void:
	role = Role.OFFLINE
	multiplayer.multiplayer_peer = null
	if _ever_connected and _reconnect_left > 0.0:
		status_text = "Reconnecting to the host..."
	elif _first_tries < 3:
		# A freshly reloaded page can catch the server still closing its old connection; try again.
		_first_tries += 1
		status_text = "Connecting..."
		get_tree().create_timer(1.0).timeout.connect(func():
			if role == Role.OFFLINE and not refused:
				join(host_address))
		return
	else:
		status_text = "Couldn't reach the game server. Is it running?"
	connection_lost.emit()


func _on_server_disconnected() -> void:
	if refused:
		role = Role.OFFLINE
		multiplayer.multiplayer_peer = null
		connection_lost.emit()
		return
	_drop_and_reconnect("Lost connection, reconnecting...")


@rpc("authority", "reliable")
func refused_join(reason: String) -> void:
	refused = true
	refused_kind = "code"
	status_text = reason
	connection_lost.emit()


# Retry button: start over, keeping the token so a running match still recognises this device.
func retry() -> void:
	_reconnect_left = 0.0
	join(host_address if host_address != "" else default_server_url())


@rpc("authority", "unreliable")
func ping() -> void:
	_last_packet = Time.get_ticks_msec() / 1000.0


@rpc("authority", "unreliable")
func ping_ack(client_ms: int, host_ms: int) -> void:
	_received(func():
		var now := Time.get_ticks_msec()
		var rtt := float(now - client_ms)
		rtt_ms = rtt if rtt_ms < 0.0 else lerpf(rtt_ms, rtt, 0.3)
		# NTP-style: the host's clock read halfway through the round trip. Keep the cleanest recent sample.
		_clock_samples.append([rtt, host_ms + rtt * 0.5 - now])
		if _clock_samples.size() > 10:
			_clock_samples.pop_front()
		var best: Array = _clock_samples[0]
		for s in _clock_samples:
			if s[0] < best[0]:
				best = s
		clock_offset = best[1] if _clock_samples.size() == 1 else lerpf(clock_offset, best[1], 0.2))


func clock_ready() -> bool:
	return not _clock_samples.is_empty()


# How far behind the host's clock other players are shown: enough that the next snapshot has
# nearly always arrived, more on a slower connection.
func interp_delay_ms() -> float:
	return clampf(maxf(rtt_ms, 0.0) * 0.5 + 60.0, float(INTERP_MS), 250.0)


# Client: the host's clock right now, in msec.
func host_now_ms() -> float:
	return Time.get_ticks_msec() + clock_offset


@rpc("authority", "reliable")
func lobby_state(players: Dictionary, info: Dictionary) -> void:
	_last_packet = Time.get_ticks_msec() / 1000.0
	remote_players = players
	lobby_info = info
	lobby_changed.emit()


# Host: tell every client to load the match. configs include every player, local and remote.
func start_remote_match(configs: Array) -> void:
	match_configs = configs.duplicate(true)
	match_seats.clear()
	_loading_tokens.clear()
	for c in configs:
		if c.has("peer") and peer_tokens.has(c.peer):
			match_seats[peer_tokens[c.peer]] = {"slot": c.slot, "info": remote_players[c.peer].duplicate(), "input": remote_inputs[c.peer]}
			_loading_tokens[peer_tokens[c.peer]] = true
	for c in configs:
		if c.has("peer"):
			begin_match.rpc_id(c.peer, configs, c.slot)
	lobby_info.countdown = -1
	set_lobby_info("in_match", true)
	log_line("Match started with %d players" % configs.size())


@rpc("authority", "reliable")
func begin_match(configs: Array, slot: int) -> void:
	my_slot = slot
	_last_packet = Time.get_ticks_msec() / 1000.0
	my_choice.ready = false
	if not configs.is_empty() and Game.MAPS.has(configs[0].get("map", "")):
		Game.map_id = configs[0].map
	if not configs.is_empty():
		Game.name_tags = bool(configs[0].get("tags", true))
	Game.player_configs = configs
	get_tree().change_scene_to_file("res://scenes/match.tscn")


func end_remote_match() -> void:
	match_seats.clear()
	_loading_tokens.clear()
	match_configs = []
	if role == Role.HOST and multiplayer.get_peers().size() > 0:
		match_finished.rpc()
	for id in remote_players:
		remote_players[id].ready = false
	lobby_info.in_match = false
	_broadcast_lobby()
	log_line("Match over, back to the lobby")


# Host: names of connected players still loading the match. Someone who dropped out while loading
# isn't waited for; if they come back they load again and report in like everyone else.
func loading_names() -> Array:
	var out := []
	for t in _loading_tokens:
		var id := _id_for_token(t)
		if id != 0:
			out.append(remote_players[id].name)
	return out


# Host: stop waiting for anyone (the load timeout ran out).
func stop_waiting_for_load() -> void:
	_loading_tokens.clear()


# Client: the match scene is built and drawn; tell the host we're ready for the countdown.
func report_loaded() -> void:
	if role == Role.CLIENT and _connected_now():
		match_loaded.rpc_id(1)


@rpc("any_peer", "reliable")
func match_loaded() -> void:
	if not _from_verified():
		return
	if role != Role.HOST:
		return
	var id := multiplayer.get_remote_sender_id()
	if _loading_tokens.erase(peer_tokens.get(id, "")) and remote_players.has(id):
		log_line("%s finished loading" % remote_players[id].name)


@rpc("authority", "reliable")
func match_finished() -> void:
	my_slot = -1
	get_tree().change_scene_to_file("res://scenes/client_lobby.tscn")


# Client: one input command per physics tick. view_ms is the host time of what this client shows
# for other players, so the host can check hitscan shots against those positions.
func send_input(seq: int, move: Vector2, yaw: float, pitch: float, held: int, pressed: int, view_ms: int) -> void:
	_send(&"client_input", [seq, move, yaw, pitch, held, pressed, view_ms])


@rpc("any_peer", "unreliable_ordered")
func client_input(seq: int, move: Vector2, yaw: float, pitch: float, held: int, pressed: int, view_ms: int) -> void:
	if not _from_verified():
		return
	if role != Role.HOST:
		return
	var inp: PlayerInput = remote_inputs.get(multiplayer.get_remote_sender_id())
	if inp:
		inp.net_push(seq, move, yaw, pitch, held, pressed, view_ms)


# Client: ask the host to change my class (heist). The host checks it's allowed.
func request_class(id: String) -> void:
	if role == Role.CLIENT and _connected_now():
		_send(&"class_request", [id])


@rpc("any_peer", "reliable")
func class_request(id: String) -> void:
	if not _from_verified():
		return
	if role != Role.HOST:
		return
	var inp: PlayerInput = remote_inputs.get(multiplayer.get_remote_sender_id())
	var m := get_tree().get_first_node_in_group("match")
	if inp and m:
		m.remote_class_request(inp, id)


@rpc("authority", "unreliable_ordered")
func snapshot(data: Array) -> void:
	_last_packet = Time.get_ticks_msec() / 1000.0
	_received(func():
		_snap_count += 1
		var m := get_tree().current_scene
		if m and m.has_method("apply_snapshot"):
			m.apply_snapshot(data))


func send_snapshot(data: Array) -> void:
	if role == Role.HOST and multiplayer.get_peers().size() > 0:
		snapshot.rpc(data)


# Host: name tags over players on or off, shown on every phone's lobby.
func set_name_tags(on: bool) -> void:
	Game.name_tags = on
	_broadcast_lobby()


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


func count_snapshot_bytes(n: int) -> void:
	_snap_bytes_acc += n


# --- Simulated lag (testing only) --------------------------------------------------------------

func _send(method: StringName, args: Array) -> void:
	if fake_lag_ms <= 0:
		callv("rpc_id", [1, method] + args)
		return
	_delay(func():
		if _connected_now():
			callv("rpc_id", [1, method] + args))


func _received(fn: Callable) -> void:
	if fake_lag_ms <= 0:
		fn.call()
	else:
		_delay(fn)


# Half the round trip each way, with some jitter, but never out of order (it's TCP underneath).
func _delay(fn: Callable) -> void:
	var half := fake_lag_ms * 0.5
	var due := Time.get_ticks_msec() + int(half + randf_range(-0.15, 0.15) * half)
	due = maxi(due, _last_due)
	_last_due = due
	_delayed.append([due, fn])


func _run_delayed() -> void:
	var now := Time.get_ticks_msec()
	while not _delayed.is_empty() and _delayed[0][0] <= now:
		var item: Array = _delayed.pop_front()
		item[1].call()


func _physics_process(_delta: float) -> void:
	_run_delayed()
