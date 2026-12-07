extends Node

# Headless smoke test: godot --headless --path . res://tests/smoke_test.tscn

var failures := 0


func check(cond: bool, what: String) -> void:
	print(("PASS " if cond else "FAIL ") + what)
	if not cond:
		failures += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var game = Game
	game.player_configs = [
		{"slot": 0, "team": 0, "character": "santa", "joy": -1},
		{"slot": 1, "team": 0, "character": "reindeer", "joy": -1},
		{"slot": 2, "team": 1, "character": "penguin", "joy": -1},
		{"slot": 3, "team": 1, "character": "snowman", "joy": -1},
	]
	var m = load("res://scenes/match.tscn").instantiate()
	get_tree().root.add_child(m)
	await frames(30)
	check(m != null and m.players.size() == 4, "match spawns 4 players")
	check(m.presents.size() == 12 and m.presents_at_tree() == 12, "12 presents under the tree")
	var santa: Player = m.players[0]
	var deer: Player = m.players[1]
	var penguin: Player = m.players[2]
	var snowman: Player = m.players[3]
	check(santa.is_on_floor(), "santa lands on the ground")

	# Grab from the tree.
	santa.global_position = Vector3(3.6, 0.3, 0)
	await frames(5)
	check(santa.carrying != null, "santa picks up a present at the tree")
	check(not santa.can_fire(), "carrying disables weapons")
	santa.global_position = m.world.base_center(0) + Vector3(0, 0.1, 0)
	await frames(5)
	check(santa.carrying == null, "present captured at home base")
	check(m.scores()[0] == 1 and m.scores()[1] == 0 and m.presents_at_tree() == 11, "score now 1-0 (got %s)" % str(m.scores()))

	# Damage and death drops present.
	penguin.global_position = m._slot_position(0, 0) + Vector3(0, 0.1, 0)
	await frames(5)
	check(penguin.carrying != null, "penguin raids red home")
	penguin.take_damage(1000.0, santa)
	await frames(3)
	check(penguin.dead, "penguin dies")
	check(penguin.carrying == null, "dead carrier drops present")

	# Sleigh.
	deer.global_position = santa.global_position + Vector3(1.5, 0, 0)
	await frames(5)
	check(m.find_sleigh_partner(santa) == deer, "santa finds reindeer partner")
	m.try_form_sleigh(santa)
	await frames(5)
	check(deer.is_driver and santa.is_passenger, "sleigh formed")
	var hp_before_s := santa.hp
	deer.take_damage(40.0, snowman)
	check(santa.hp < hp_before_s, "sleigh damage is shared")
	m.split_sleigh(santa)
	await frames(5)
	check(not deer.is_driver and not santa.is_passenger, "sleigh split")

	# Swimming: drop snowman into an ice hole.
	var hole: Vector2 = World.HOLES[0]
	snowman.global_position = Vector3(hole.x, -1.5, hole.y)
	await frames(30)
	check(snowman.swimming, "snowman swims in hole")
	penguin._respawn()
	var hole2: Vector2 = World.HOLES[1]
	penguin.global_position = Vector3(hole2.x, -1.5, hole2.y)
	await frames(5)
	check(penguin.swimming, "penguin swims")

	# Hitscan shot from santa at snowman.
	await frames(250)
	santa.global_position = Vector3(30, 0.2, 0)
	snowman.global_position = Vector3(30, 0.2, -6)
	santa.yaw = 0.0
	santa.pitch = 0.0
	await frames(10)
	var hp_before := snowman.hp
	santa._shoot(Characters.WEAPONS["candy_cane_rifle"])
	check(snowman.hp < hp_before, "hitscan hits enemy (hp %s -> %s)" % [hp_before, snowman.hp])

	m.time_left = 0.01
	await frames(3)
	check(m.match_over, "match ends when timer runs out")
	print("SMOKE TEST DONE, failures: %d" % failures)
	get_tree().quit(1 if failures > 0 else 0)
