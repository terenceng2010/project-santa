extends Node

# Internet-play check with a headless dedicated server and two clients, one of them on a slow link.
# Run all three (see tests/run_online_test.sh):
#   godot --headless --path . res://tests/online_test.tscn -- server --ws-port 8912 --http-port 8913
#   godot --headless --path . res://tests/online_test.tscn -- alice --ws-port 8912 --fake-lag 150
#   godot --headless --path . res://tests/online_test.tscn -- bob --ws-port 8912
# Alice connects straight to the game port; Bob goes through the web server's /ws pass-through
# (or wherever --bob-url points, such as a local Caddy in front of the server).

const CODE := "ABCD"
const A_SPOT := Vector3(30, 0.2, -12)
const B_SPOT := Vector3(30, 0.2, 0)

var failures := 0
var role := ""


func check(cond: bool, label: String) -> void:
	print(("PASS " if cond else "FAIL ") + "[%s] %s" % [role, label])
	if not cond:
		failures += 1


func wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	role = "server" if args.has("server") else ("alice" if args.has("alice") else "bob")
	# The match replaces the current scene, so step aside to keep this test running.
	var stand_in := Node.new()
	get_tree().root.add_child.call_deferred(stand_in)
	(func(): get_tree().current_scene = stand_in).call_deferred()
	match role:
		"server": _server.call_deferred()
		"alice": _alice.call_deferred()
		_: _bob.call_deferred()


func _until(cond: Callable, limit: float) -> bool:
	var t := 0.0
	while not cond.call() and t < limit:
		await wait(0.1)
		t += 0.1
	return cond.call()


func _match() -> Node:
	var cs := get_tree().current_scene
	return cs if cs and cs.has_method("apply_snapshot") else null


# --- server ---------------------------------------------------------------------------------

func _server() -> void:
	Net.dedicated = true
	Net.server_code = CODE
	get_tree().change_scene_to_file("res://scenes/server_lobby.tscn")
	var got_both: bool = await _until(func(): return Net.remote_players.size() == 2, 40.0)
	check(got_both, "both clients got into the lobby")
	var names: Array = Net.remote_players.values().map(func(p): return p.name)
	check(names.has("Alice") and names.has("Bob"), "players' names reached the server (%s)" % [names])
	var started: bool = await _until(func(): return _match() != null, 30.0)
	check(started, "room leader started the match without everyone ready")
	if not started:
		return _finish()
	check(not Game.name_tags and Net.match_configs.all(func(c): return c.get("tags", true) == false), "name tags setting went out with the match")
	var m := _match()
	var go: bool = await _until(func(): return not m.loading and m.start_clock >= 0.0, 40.0)
	check(go, "server waited for both to load, then counted down")
	check(Net.loading_names().is_empty(), "both clients reported loaded")
	await wait(1.0)
	var a: Player
	var b: Player
	for p in m.players:
		if p.display_name == "Alice":
			a = p
		elif p.display_name == "Bob":
			b = p
	check(a != null and b != null, "match players carry their names")
	if a == null or b == null:
		return _finish()
	a.global_position = A_SPOT
	b.global_position = B_SPOT
	a.velocity = Vector3.ZERO
	var q := PhysicsRayQueryParameters3D.create(A_SPOT + Vector3.UP * 1.5, B_SPOT + Vector3.UP * 1.0, 1)
	check(m.world.get_world_3d().direct_space_state.intersect_ray(q).is_empty() if m.world.is_inside_tree() else true, "clear line between the test spots")
	# Hit counting: Alice fires the rifle at Bob, who strafes. First 10 shots with lag compensation,
	# then 10 without, to show it matters.
	var hits := [0, 0]
	var shots := [0, 0]
	var last_shot := a.shot_count
	var t := 0.0
	while t < 60.0 and shots[1] < 10:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		var phase := 0 if shots[0] < 10 else 1
		Net.lag_comp = phase == 0
		b.protection = 0.0
		a.refill_ammo()
		if b.hp < b.stats.hp:
			hits[phase] += 1
			b.hp = b.stats.hp
		if a.shot_count != last_shot:
			last_shot = a.shot_count
			var ph := 0 if shots[0] < 10 else 1
			shots[ph] += 1
		# Keep both near their spots so the strafing stays in the open.
		if absf(b.global_position.x - B_SPOT.x) > 4.0 or absf(b.global_position.z - B_SPOT.z) > 2.0:
			b.global_position = B_SPOT
	print("  hits with lag compensation %d/%d, without %d/%d" % [hits[0], shots[0], hits[1], shots[1]])
	check(shots[0] >= 10, "Alice fired from the slow link")
	check(hits[0] >= 7, "with lag compensation most shots at a strafing target land (%d/%d)" % [hits[0], shots[0]])
	check(hits[0] > hits[1] + 2, "lag compensation lands clearly more shots than without (%d vs %d)" % [hits[0], hits[1]])
	await wait(4.0)
	_finish()


# --- Alice: room leader, on a 150 ms link, Santa on red --------------------------------------

func _alice() -> void:
	Net.my_name = "Alice"
	Net.my_choice = {"team": 0, "character": "santa", "ready": false}
	Net.join_code = "NOPE"
	Net.join("127.0.0.1")
	var refused: bool = await _until(func(): return Net.refused, 10.0)
	check(refused, "wrong join code is refused (%s)" % Net.status_text)
	await wait(0.5)
	Net.join_code = CODE
	Net.retry()
	var ok: bool = await _until(func(): return Net._connected_now() and Net.remote_players.has(multiplayer.get_unique_id()), 10.0)
	check(ok, "right join code gets in")
	var both: bool = await _until(func(): return Net.remote_players.size() == 2, 30.0)
	check(both, "Alice sees Bob in the lobby")
	check(Net.remote_players.get(multiplayer.get_unique_id(), {}).get("leader", false), "first to arrive runs the room")
	await wait(1.0)
	check(Net.rtt_ms > 120.0, "fake lag shows in the ping (%d ms)" % int(Net.rtt_ms))
	Net.request_tags(false)
	var tags_off: bool = await _until(func(): return Net.lobby_info.get("tags", true) == false, 5.0)
	check(tags_off, "room leader turned name tags off")
	check(_match() == null, "the match waits for the room leader")
	Net.request_start()
	var started: bool = await _until(func(): return _match() != null and _match().own_player != null, 20.0)
	check(started, "Alice loaded the match")
	if not started:
		return _finish()
	var m := _match()
	var me: Player = m.own_player
	await _until(func(): return not m.loading and m.start_clock >= 0.0, 40.0)
	await _until(func(): return me.global_position.distance_to(A_SPOT) < 1.0, 10.0)
	await wait(1.0)
	check(me._pred_active, "Alice's own player is predicted")
	# Responsiveness: with 150 ms of lag, moving should still show up within a few ticks.
	var start := me._view_pos()
	m.client_input.forced["move"] = Vector2(0, -1)
	var frames := 0
	while me._view_pos().distance_to(start) < 0.02 and frames < 60:
		await get_tree().physics_frame
		frames += 1
	check(frames <= 4, "own movement shows after %d ticks despite the lag" % frames)
	var worst := 0.0
	for i in 120:
		if i == 60:
			m.client_input.forced["move"] = Vector2(0, 1)
		await get_tree().physics_frame
		worst = maxf(worst, m.last_correction)
	m.client_input.forced["move"] = Vector2.ZERO
	check(worst < 0.25, "host agrees with the prediction while walking (worst correction %.3f m)" % worst)
	check(me.global_position.distance_to(start) < 2.0, "Alice walked back and forth")
	# Watch Bob: he should move smoothly, no teleport-sized hops between frames.
	var bob: Player
	for p in m.players:
		if p != me:
			bob = p
	var hop := 0.0
	var prev := bob.global_position
	for i in 90:
		await get_tree().process_frame
		var d := bob.global_position.distance_to(prev)
		if d < 3.0:
			hop = maxf(hop, d)
		prev = bob.global_position
	check(hop < 0.35, "Bob moves smoothly on Alice's screen (biggest step %.2f m)" % hop)
	# Aim where Bob is shown and keep firing; the server counts the hits.
	m.client_input.forced["fire"] = true
	var t := 0.0
	while t < 40.0:
		var eye := me.camera_transform().origin
		var target := bob.global_position + Vector3(0, bob.stats.height * 0.6, 0)
		var d := target - eye
		me.yaw = atan2(-d.x, -d.z)
		me.pitch = atan2(d.y, Vector2(d.x, d.z).length())
		await get_tree().process_frame
		t += get_process_delta_time()
		if _match() == null or not Net._connected_now():
			break
	if is_instance_valid(m):
		m.client_input.forced["fire"] = false
	_finish()


# --- Bob: Reindeer on blue, joins through the web server's /ws pass-through, strafes ----------

func _bob() -> void:
	await wait(1.5)
	Net.my_name = "Bob"
	Net.my_choice = {"team": 1, "character": "reindeer", "ready": false}
	Net.join_code = CODE
	var url := Net._arg("--bob-url", "ws://127.0.0.1:8913/ws")
	# First pretend to be a page exported from other code: the host must turn it away clearly.
	var real_protocol := Net.protocol
	Net.protocol = "stale"
	Net.join(url)
	var told: bool = await _until(func(): return Net.refused and Net.refused_kind == "version", 10.0)
	check(told, "a page from a different version is refused with a clear message")
	await wait(0.5)
	Net.protocol = real_protocol
	Net.join(url)
	var ok: bool = await _until(func(): return Net._connected_now() and Net.remote_players.has(multiplayer.get_unique_id()), 10.0)
	check(ok, "Bob got in through the /ws pass-through")
	var started: bool = await _until(func(): return _match() != null and _match().own_player != null, 30.0)
	check(started, "Bob loaded the match")
	if not started:
		return _finish()
	var m := _match()
	var others: Array = m.players.filter(func(p): return p != m.own_player)
	check(not others.is_empty() and others.all(func(p): return not p.name_tag.visible), "Bob sees no name tags")
	var t := 0.0
	var dir := 1.0
	var flip := 0.0
	while t < 60.0 and _match() != null:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		flip += 1.0 / 60.0
		if flip > 0.6:
			flip = 0.0
			dir = -dir
		if not Net._connected_now() or not is_instance_valid(m):
			break
		m.client_input.forced["move"] = Vector2(dir, 0)
	_finish()


func _finish() -> void:
	print("ONLINE TEST DONE [%s], failures: %d" % [role, failures])
	get_tree().quit()
