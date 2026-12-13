extends Node

# Two-process check that a phone/web client gets the Penguin Run. Host first, then client:
#   godot --headless --path . res://tests/net_race_test.tscn -- host --ws-port 8912
#   godot --headless --path . res://tests/net_race_test.tscn -- client --ws-port 8912

var failures := 0


func check(cond: bool, label: String) -> void:
	print(("PASS " if cond else "FAIL ") + label)
	if not cond:
		failures += 1


func wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _ready() -> void:
	if OS.get_cmdline_user_args().has("client"):
		_client.call_deferred()
	else:
		_host.call_deferred()


func _host() -> void:
	Net.host()
	Game.map_id = "penguin_run"
	var t := 0.0
	while Net.remote_players.is_empty() and t < 20.0:
		await wait(0.1)
		t += 0.1
	check(Net.remote_players.size() == 1, "host: client joined")
	if Net.remote_players.is_empty():
		_finish()
		return
	var id: int = Net.remote_players.keys()[0]
	var configs := [
		{"slot": 0, "team": 0, "character": "elf", "joy": -1, "map": Game.map_id},
		{"slot": 4, "team": 1, "character": "penguin", "joy": -1, "peer": id, "map": Game.map_id},
	]
	Game.player_configs = configs
	Net.start_remote_match(configs)
	var m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	check(m.race != null, "host: race map")
	var remote: Player = m.by_slot[4]
	var start := remote.global_position
	# A stuck player (connected, never reports loaded) holds the start, but only until the timeout.
	Net.peer_tokens[999999] = "stuck-token"
	Net.remote_players[999999] = {"name": "Stuck", "team": 0, "character": "penguin", "ready": false, "ping": 0, "order": 99}
	Net._loading_tokens["stuck-token"] = true
	m.load_left = 3.0
	await wait(2.0)
	check(m.loading and m.load_wait == ["Stuck"], "host: waits for the stuck player (%s)" % [m.load_wait])
	check(m.race.clock < -RaceMode.COUNTDOWN + 0.01, "host: race countdown hasn't started while loading")
	check(remote.global_position.distance_to(start) < 0.5, "host: remote penguin held still while loading")
	await wait(1.5)
	check(not m.loading, "host: starts without the stuck player after the timeout")
	Net.peer_tokens.erase(999999)
	Net.remote_players.erase(999999)
	start = remote.global_position
	await wait(RaceMode.COUNTDOWN + 3.0)
	check(remote.global_position.distance_to(start) > 3.0, "host: remote penguin races from the client's input")
	await wait(2.0)
	_finish()


func _client() -> void:
	# The match replaces the current scene on the client, so step aside to keep this test running.
	var stand_in := Node.new()
	get_tree().root.add_child(stand_in)
	get_tree().current_scene = stand_in
	Net.my_choice = {"team": 1, "character": "penguin", "ready": true}
	Net.join("127.0.0.1")
	var t := 0.0
	while not (get_tree().current_scene and get_tree().current_scene.has_method("apply_snapshot")) and t < 25.0:
		await wait(0.1)
		t += 0.1
	await wait(1.0)
	check(Game.map_id == "penguin_run", "client: map came with the match configs")
	var m = get_tree().current_scene
	check(m != null and m.has_method("apply_snapshot") and m.race != null, "client: built the race track")
	if m == null or m.race == null:
		_finish()
		return
	m.client_input.forced["move"] = Vector2(0, 1)
	await wait(1.0)
	check(m.loading and m.load_wait == ["Stuck"], "client: shows who it's waiting for (%s)" % [m.load_wait])
	check("Stuck" in m.loading_text(), "client: loading text names the stuck player")
	check(m.own_player.frozen and m.own_player.global_position.distance_to(m.world.spawn_for(m.own_player)[0]) < 0.5, "client: own penguin held still while others load")
	await wait(2.0)
	check(not m.loading, "client: loading over")
	await wait(RaceMode.COUNTDOWN + 2.0)
	check(m.race.racing() and m.race.clock > 0.5, "client: race clock from the host (%.1f)" % m.race.clock)
	check(m.race.racers.size() == 2, "client: both racers known")
	check(m.own_player.global_position.distance_to(m.world.spawn_for(m.own_player)[0]) > 3.0, "client: own penguin moved down the hill")
	_finish()


func _finish() -> void:
	print("NET RACE TEST DONE, failures: %d" % failures)
	get_tree().quit(1 if failures > 0 else 0)
