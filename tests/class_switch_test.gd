extends Node

# Heist class change: godot --headless --path . res://tests/class_switch_test.tscn

var failures := 0


func check(cond: bool, what: String) -> void:
	print(("PASS " if cond else "FAIL ") + what)
	if not cond:
		failures += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func press(p: Player, action: String) -> void:
	p.input.forced[action] = true
	await frames(2)
	p.input.forced[action] = false
	await frames(2)


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	Game.player_configs = [
		{"slot": 0, "team": 0, "character": "penguin", "joy": -1},
		{"slot": 1, "team": 1, "character": "santa", "joy": -1},
	]
	var m = load("res://scenes/match.tscn").instantiate()
	get_tree().root.add_child(m)
	await frames(30)
	m.loading = false
	m.start_clock = 2.0
	var p: Player = m.players[0]
	var foe: Player = m.players[1]
	p.global_position = m.world.base_center(0) + Vector3(0, 0.3, 0)
	await frames(5)
	check(p.at_home() and p.class_block_reason() == "", "penguin at home base may change class")

	# Picker: open with the class key, step right to Santa, confirm.
	await press(p, "class")
	check(p.picker_open, "class key opens the picker")
	check(p.input.forced.get("jump") == false and p.input.move() == Vector2.ZERO, "picker holds off movement and buttons")
	p.hp = p.stats.hp * 0.5
	await press(p, "right")
	check(Characters.ORDER[p.picker_index] == "santa", "picker moves to Santa")
	await press(p, "confirm")
	await frames(2)
	check(not p.picker_open and p.char_id == "santa", "confirm swaps to Santa")
	check(absf(p.hp - Characters.CLASSES.santa.hp * 0.5) < 1.0, "HP share kept (got %.1f)" % p.hp)
	check(is_equal_approx(p.capsule.radius, Characters.CLASSES.santa.radius), "hitbox resized")
	check(p.weapons()[0] == "candy_cane_rifle" and p.ammo.has("candy_cane_rifle") and not p.ammo.has("fish_flinger"), "weapons and ammo replaced")
	check(p.hand_models.has("candy_cane_rifle") and p.view_models.has("candy_cane_rifle"), "weapon models rebuilt")
	check(p.class_cooldown > 19.0, "swap cooldown started")
	check(not p.input.forced.has("jump"), "controls released after the picker closes")

	# Cooldown blocks a second swap.
	p.try_change_class("snowman")
	check(p.char_id == "santa", "cooldown blocks an immediate second swap")
	p.class_cooldown = 0.0

	# Away from home: blocked.
	p.global_position = Vector3(0, 0.3, 0)
	await frames(3)
	p.try_change_class("elf")
	check(p.char_id == "santa", "can't swap away from the home base")

	# Carrying: blocked.
	p.global_position = Vector3(3.6, 0.3, 0)
	await frames(5)
	check(p.carrying != null, "santa grabs a present")
	p.global_position = m.world.base_center(0) + Vector3(0, 0.3, 0)
	p.try_change_class("elf")
	check(p.char_id == "santa", "can't swap while carrying")
	await frames(5)

	# Dead: pick applies on respawn, free of cooldown.
	p.class_cooldown = 10.0
	p.global_position = Vector3(0, 0.3, 0)
	await frames(2)
	p.take_damage(9999.0, foe)
	check(p.dead, "player splatted")
	p.try_change_class("snowman")
	check(p.char_id == "santa" and p.pending_class == "snowman", "splatted pick is held for respawn")
	p.respawn_timer = 0.05
	await frames(10)
	check(not p.dead and p.char_id == "snowman", "respawns as Snowman")
	check(is_equal_approx(p.hp, Characters.CLASSES.snowman.hp), "full Snowman HP on respawn")
	check(p.pending_class == "", "pending pick cleared")

	# Snapshot carries the class to clients.
	var st := Player.decode_state(p.net_state())
	check(st[20] == "snowman" and st[8].size() == p.weapons().size(), "snapshot carries class and ammo")
	foe.net_apply_state(st.duplicate(), false, m.by_slot)
	check(foe.char_id == "snowman", "client-side apply rebuilds the class")

	m.time_left = 0.01
	await frames(3)
	check(not m.class_change_allowed(), "no swaps after the match ends")
	print("CLASS SWITCH TEST DONE, failures: %d" % failures)
	get_tree().quit(1 if failures > 0 else 0)
