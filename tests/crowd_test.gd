extends Node

# Checks a match with far more players than the old 8-slot cap.
#   godot --headless --path . res://tests/crowd_test.tscn

const COUNT := 16


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var failures := 0
	var configs := [
		{"slot": 0, "team": 0, "character": "santa", "joy": -1},
		{"slot": 1, "team": 1, "character": "penguin", "joy": -1},
	]
	for i in range(2, COUNT):
		configs.append({"slot": i + 2, "team": i % 2, "character": Characters.ORDER[i % Characters.ORDER.size()], "joy": -1, "peer": 1000 + i})
	Game.player_configs = configs
	var m = load("res://scenes/match.tscn").instantiate()
	add_child(m)
	for i in 60:
		await get_tree().physics_frame
	var ok: bool = m.players.size() == COUNT and m.by_slot.size() == COUNT
	print(("PASS " if ok else "FAIL ") + "match spawns %d players" % COUNT)
	# What one snapshot costs on the wire, to keep an eye on bandwidth for internet play.
	var snap_bytes := var_to_bytes(m.build_snapshot()).size()
	var per_client := snap_bytes * Net.SNAPSHOT_RATE / 1024.0
	print(("PASS " if per_client < 200.0 else "FAIL ") + "snapshot for %d players is %d bytes (%.0f KB/s per client)" % [COUNT, snap_bytes, per_client])
	failures += 0 if ok else 1
	var local: Player = m.by_slot[0]
	var far: Player = m.by_slot[COUNT + 1]
	ok = local.own_layer_bit() == 2 and far.own_layer_bit() == Player.OTHER_BODY_BIT and local.camera.cull_mask & Player.OTHER_BODY_BIT != 0 and local.camera.cull_mask & Player.UNSEEN_VIEW_BIT == 0
	print(("PASS " if ok else "FAIL ") + "local cameras see phone players' bodies but not their first-person props")
	failures += 0 if ok else 1
	# Away from the spawn crowd, so nobody else stands in the line of fire.
	local.global_position = Vector3(-30, 0.3, 0)
	local.velocity = Vector3.ZERO
	far.global_position = Vector3(-30, 0.3, -6)
	far.velocity = Vector3.ZERO
	far.protection = 0.0
	local.yaw = 0.0
	local.pitch = 0.0
	for i in 3:
		await get_tree().physics_frame
	var hp := far.hp
	local.weapon_index = 0
	local._shoot(local.current_weapon())
	for i in 30:
		await get_tree().physics_frame
	ok = far.hp < hp
	print(("PASS " if ok else "FAIL ") + "high-slot player can be hit")
	failures += 0 if ok else 1
	print("CROWD TEST DONE, failures: %d" % failures)
	get_tree().quit()
