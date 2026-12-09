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
	check(santa.can_fire(), "carriers can still use weapons")
	santa.global_position = m.world.base_center(0) + Vector3(0, 0.1, 0)
	await frames(5)
	check(santa.carrying == null, "present captured at home base")
	check(m.scores()[0] == 1 and m.scores()[1] == 0 and m.presents_at_tree() == 11, "score now 1-0 (got %s)" % str(m.scores()))

	# Manual drop and regrab cooldown.
	santa.global_position = Vector3(3.6, 0.3, 0)
	await frames(5)
	check(santa.carrying != null, "santa grabs another present")
	m.drop_carried(santa)
	await frames(2)
	check(santa.carrying == null, "manual drop releases the present")
	await frames(70)
	check(santa.carrying != null, "santa can regrab after cooldown")
	m.drop_carried(santa)
	santa.global_position = m.world.base_center(0) + Vector3(0, 0.1, 0)
	await frames(3)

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
	var hp_spawn := penguin.hp
	penguin.take_damage(50.0, santa)
	check(penguin.hp == hp_spawn, "respawned player is protected")
	penguin.protection = 0.0
	var hole2: Vector2 = World.HOLES[1]
	penguin.global_position = Vector3(hole2.x, -1.5, hole2.y)
	await frames(5)
	check(penguin.swimming, "penguin swims")

	# Penguin belly-slides on ice and swims the home channel.
	penguin.global_position = Vector3(-12, 0.3, -6)
	await frames(20)
	check(penguin.belly, "penguin belly-slides on ice")
	check(m.world.is_in_water(Vector3(0, -1.8, -24)), "channel counts as water")
	penguin.global_position = Vector3(0, -1.8, -24)
	await frames(5)
	check(penguin.swimming, "penguin swims in the channel")

	# Big characters fit in the channel while swimming.
	snowman.global_position = Vector3(0, -2.6, 24)
	await frames(20)
	check(snowman.swimming and snowman.global_position.y < World.CHANNEL_CEIL and snowman.capsule.height < 1.5, "snowman fits in the channel (y %.2f)" % snowman.global_position.y)

	# Reindeer glide.
	deer.global_position = Vector3(30, 8.0, 20)
	deer.velocity = Vector3.ZERO
	deer.input.forced["jump"] = true
	await frames(40)
	check(deer.gliding and deer.velocity.y >= -1.7, "reindeer glides slowly (vy %.2f)" % deer.velocity.y)
	deer.input.forced.clear()

	# Ammo.
	santa.weapon_index = 1
	check(santa.ammo.has("coal_lobber") and santa.ammo.has("candy_cane_rifle"), "every weapon has ammo")
	check(Characters.falloff_mult(Characters.WEAPONS["icicle_shotgun"], 20.0) < 0.3, "shotgun is weak at range")
	santa.ammo["coal_lobber"] = 0.0
	check(santa.out_of_ammo(), "coal lobber can run dry")
	santa.global_position = m.world.base_center(0) + Vector3(0, 0.2, 0)
	await frames(150)
	check(santa.ammo["coal_lobber"] >= 5.0, "ammo refills at home base")
	santa.weapon_index = 0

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

	# Melee.
	await frames(40)
	snowman.global_position = Vector3(30, 0.2, -1.8)
	await frames(5)
	var hp_m := snowman.hp
	santa._melee(santa.melee_weapon())
	check(snowman.hp < hp_m, "melee hits an adjacent enemy")

	# A carrier's melee shoves.
	var gift: Present = m.presents[0]
	gift.state = Present.State.CARRIED
	gift.carrier = santa
	santa.carrying = gift
	snowman.global_position = Vector3(30, 0.2, -1.6)
	snowman.velocity = Vector3.ZERO
	await frames(3)
	var hp_b := snowman.hp
	santa._melee(santa.melee_weapon())
	check(snowman.hp < hp_b and snowman.stagger > 0.0 and santa.carrying == gift, "carrier melee shoves enemy and keeps the present")

	santa.carrying = null
	gift.carrier = null
	santa.weapon_index = 0
	santa.input.forced["zoom"] = true
	await frames(30)
	check(santa.scoped() and is_equal_approx(santa.camera.fov, 80.0 / 3.0), "rifle zoom gives a sniper scope")
	santa.weapon_index = 1
	await frames(30)
	check(santa.zooming and not santa.scoped() and santa.zoom_level < 1.5, "coal lobber only zooms lightly")
	santa.input.forced.erase("zoom")
	await frames(30)
	check(not santa.zooming and is_equal_approx(santa.zoom_level, 1.0), "releasing zoom restores the view")
	var bell: AmmoBell = m.bells[0]
	santa.ammo["candy_cane_rifle"] = 1.0
	santa.global_position = bell.global_position + Vector3(0, 0.2, 0)
	santa.velocity = Vector3.ZERO
	await frames(3)
	check(santa.ammo["candy_cane_rifle"] == Characters.WEAPONS["candy_cane_rifle"].ammo and not bell.active, "ammo bell refills ammo and goes away")
	santa.global_position = Vector3(-30, 0.3, 0)
	await frames(2)
	var tin := PlayerInput.new()
	tin.kind = PlayerInput.Kind.TOUCH
	var tc := TouchControls.new()
	tc.input = tin
	add_child(tc)
	await frames(1)
	var zoom_at: Vector2 = tc._buttons().filter(func(x): return x[0] == "zoom")[0][2]
	var tap := InputEventScreenTouch.new()
	tap.position = zoom_at
	tap.pressed = true
	tc._input(tap)
	tap.pressed = false
	tc._input(tap)
	tin.poll()
	check(tin.held("zoom"), "phone zoom stays on after a tap")
	var sw := InputEventScreenTouch.new()
	sw.position = tc._buttons().filter(func(x): return x[0] == "switch")[0][2]
	sw.pressed = true
	tc._input(sw)
	tin.poll()
	check(not tin.held("zoom"), "phone zoom turns off on weapon switch")
	tc.queue_free()

	santa.global_position = Vector3(-30, 0.3, 0)
	santa.yaw = 0.0
	santa.pitch = 0.0
	await frames(2)
	santa._shoot(Characters.WEAPONS["toy_crossbow"])
	var arrow: Projectile = null
	for n in m.arena.get_children():
		if n is Projectile and n.weapon.get("shape", "") == "arrow":
			arrow = n
	check(arrow != null and arrow.velocity.length() < 60.0 and (-arrow.global_basis.z).dot(arrow.velocity.normalized()) > 0.99, "crossbow fires a slower arrow that points where it flies")

	m.time_left = 0.01
	await frames(3)
	check(m.match_over, "match ends when timer runs out")
	m.queue_free()
	await frames(2)

	# Character select: join, pick, ready, countdown.
	var lobby = load("res://scenes/lobby.tscn").instantiate()
	get_tree().root.add_child(lobby)
	await frames(2)
	for i in 2:
		lobby.slots[i].joined = false
	for step in ["confirm", "right", "confirm"]:
		for i in 2:
			lobby.inputs[i].forced[step] = true
		await get_tree().process_frame
		await get_tree().process_frame
		for i in 2:
			lobby.inputs[i].forced[step] = false
		await get_tree().process_frame
		await get_tree().process_frame
	check(lobby.slots[0].joined and lobby.slots[0].ready and lobby.slots[0].character == Characters.ORDER[1], "lobby: P1 joins, changes character, readies")
	check(lobby.slots[0].team != lobby.slots[1].team and lobby.countdown > 0.0, "lobby: countdown starts with both teams ready")
	lobby.set_process(false)

	print("SMOKE TEST DONE, failures: %d" % failures)
	get_tree().quit(1 if failures > 0 else 0)
