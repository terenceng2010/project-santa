extends Node

# Two-process network check. Run the host first, then the client:
#   godot --headless --path . res://tests/net_test.tscn -- host [--ws-port 8911]
#   godot --headless --path . res://tests/net_test.tscn -- client [--ws-port 8911]

var failures := 0


func check(cond: bool, label: String) -> void:
	print(("PASS " if cond else "FAIL ") + label, "  t=", Time.get_unix_time_from_system())
	if not cond:
		failures += 1


func wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("client"):
		_client.call_deferred()
	else:
		_host.call_deferred()


func _host() -> void:
	Net.host()
	var t := 0.0
	var limit := 60.0 if OS.get_cmdline_user_args().has("any") else 20.0
	while Net.remote_players.is_empty() and t < limit:
		await wait(0.1)
		t += 0.1
	check(Net.remote_players.size() == 1, "client joined the host lobby")
	if Net.remote_players.is_empty():
		_finish()
		return
	var id: int = Net.remote_players.keys()[0]
	await wait(0.5)
	if not OS.get_cmdline_user_args().has("any"):
		check(Net.remote_players[id].character == "reindeer" and Net.remote_players[id].team == 1, "client's lobby choice reached the host")
	var configs := [
		{"slot": 0, "team": 0, "character": "santa", "joy": -1},
		{"slot": 4, "team": 1, "character": "reindeer", "joy": -1, "peer": id},
	]
	Game.player_configs = configs
	Net.start_remote_match(configs)
	var m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	await wait(0.5)
	var remote: Player = m.by_slot[4]
	var local: Player = m.by_slot[0]
	var start := remote.global_position
	var t1 := 0.0
	while remote.global_position.distance_to(start) <= 2.0 and t1 < 25.0:
		await wait(0.1)
		t1 += 0.1
	await wait(0.3)
	check(remote.global_position.distance_to(start) > 2.0, "remote player moves from the client's input")
	var t2 := 0.0
	while Vector2(remote.velocity.x, remote.velocity.z).length() > 0.2 and t2 < 3.0:
		await wait(0.05)
		t2 += 0.05
	# Back to the open spawn area, so a wall it walked up to can't sit between the two players.
	remote.place_at_spawn()
	await wait(0.5)
	local.global_position = remote.global_position + Basis(Vector3.UP, remote.yaw) * Vector3(0, 0, -6)
	local.protection = 0.0
	var hp := local.hp
	var t3 := 0.0
	while local.hp >= hp and t3 < (40.0 if OS.get_cmdline_user_args().has("any") else 8.0):
		# Keep the target in the shooter's sights so spread and drift don't make the check flaky.
		local.global_position = remote.global_position + Basis(Vector3.UP, remote.yaw) * Vector3(0, 0, -4)
		local.velocity = Vector3.ZERO
		await wait(0.1)
		t3 += 0.1
	check(remote.shot_count > 0, "remote player fires from the client's input")
	check(local.hp < hp, "remote player's shots hit the host's player")
	if local.hp >= hp:
		print("  debug: dist=%.1f remote_dead=%s shots=%d weapon=%s pitch=%.2f local_prot=%.1f" % [local.global_position.distance_to(remote.global_position), remote.dead, remote.shot_count, remote.current_weapon().name, remote.pitch, local.protection])
	# Class change: put the client's reindeer at its home base; the client picks Elf.
	remote.global_position = m.world.base_center(remote.team) + Vector3(0, 0.3, 0)
	var t5 := 0.0
	while remote.char_id == "reindeer" and t5 < 15.0:
		remote.global_position = m.world.base_center(remote.team) + Vector3(0, 0.3, 0)
		await wait(0.1)
		t5 += 0.1
	check(remote.char_id == "elf", "client's class change reached the host (got %s)" % remote.char_id)
	var t4 := 0.0
	while not Net.remote_inputs.keys().any(func(k): return k != id and Net.remote_inputs[k] == remote.input) and t4 < 30.0:
		await wait(0.1)
		t4 += 0.1
	var new_ids: Array = Net.remote_players.keys().filter(func(k): return k != id)
	check(new_ids.size() == 1 and Net.remote_players.size() == 1, "dropped client reconnects as one lobby entry")
	check(not new_ids.is_empty() and remote.input == Net.remote_inputs.get(new_ids[0]), "reconnected client gets its old player back")
	# Give the client time to finish its own checks before the host goes away.
	await wait(5.0)
	_finish()


func _client() -> void:
	# The match replaces the current scene on the client, so step aside to keep this test running.
	var stand_in := Node.new()
	get_tree().root.add_child(stand_in)
	get_tree().current_scene = stand_in
	Net.my_choice = {"team": 1, "character": "reindeer", "ready": true}
	Net.join("127.0.0.1")
	var t := 0.0
	while not (get_tree().current_scene and get_tree().current_scene.has_method("apply_snapshot")) and t < 25.0:
		await wait(0.1)
		t += 0.1
	var m = get_tree().current_scene
	check(m and m.has_method("apply_snapshot"), "client loaded the match")
	if not (m and m.has_method("apply_snapshot")):
		_finish()
		return
	await wait(0.5)
	var me: Player = m.own_player
	check(me != null and me.slot == 4, "client controls its assigned player")
	check(me.frozen and (m.loading or m.start_clock < 0.0), "client held still until loading and the 3-2-1 are over")
	t = 0.0
	while (m.loading or m.start_clock < 0.0) and t < 10.0:
		await wait(0.1)
		t += 0.1
	check(not me.frozen, "client free to move after GO")
	var start := me.global_position
	m.client_input.forced["move"] = Vector2(0, 1)
	await wait(2.0)
	m.client_input.forced["move"] = Vector2.ZERO
	check(me.global_position.distance_to(start) > 2.0, "client sees its own player move via snapshots")
	await wait(0.3)
	m.client_input.forced["fire"] = true
	await wait(4.0)
	m.client_input.forced["fire"] = false
	check(me.shot_count > 0, "client sees its own shots")
	var host_player: Player = m.by_slot[0]
	check(host_player.hp < host_player.stats.hp, "client sees the host's player take damage")
	var t5 := 0.0
	while not me.at_home() and t5 < 5.0:
		await wait(0.1)
		t5 += 0.1
	await wait(0.5)
	for step in ["class", "right", "confirm"]:
		m.client_input.forced[step] = true
		await wait(0.1)
		m.client_input.forced[step] = false
		await wait(0.1)
	t5 = 0.0
	while me.char_id != "elf" and t5 < 5.0:
		await wait(0.1)
		t5 += 0.1
	check(me.char_id == "elf" and me.weapons()[0] == "toy_crossbow", "client picks Elf at home base and gets its weapons")
	check(me.class_cooldown > 0.0, "client sees the swap cooldown")
	var old_id := multiplayer.get_unique_id()
	Net._drop_and_reconnect("test drop")
	var t2 := 0.0
	var m2 = null
	while t2 < 20.0:
		await wait(0.1)
		t2 += 0.1
		var cs := get_tree().current_scene
		if cs and cs != m and cs.has_method("apply_snapshot") and cs.own_player:
			m2 = cs
			break
	check(m2 != null and m2.own_player.slot == 4 and multiplayer.get_unique_id() != old_id, "client rejoins its match after the connection drops")
	if m2:
		await wait(0.5)
		var p2: Vector3 = m2.own_player.global_position
		m2.client_input.forced["move"] = Vector2(0, -1)
		await wait(1.5)
		m2.client_input.forced["move"] = Vector2.ZERO
		check(m2.own_player.global_position.distance_to(p2) > 1.5, "rejoined client can move again")
	_finish()


func _finish() -> void:
	print("NET TEST DONE, failures: %d" % failures)
	get_tree().quit()
