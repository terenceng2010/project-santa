extends Node

# Renders walking characters and first-person weapons: godot --path . res://tests/anim_shot.tscn -- out.png


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	Game.player_configs = [
		{"slot": 0, "team": 0, "character": "santa", "joy": -1},
		{"slot": 1, "team": 1, "character": "elf", "joy": -1},
		{"slot": 2, "team": 1, "character": "reindeer", "joy": -1},
		{"slot": 3, "team": 0, "character": "snowman", "joy": -1},
	]
	var m = load("res://scenes/match.tscn").instantiate()
	get_tree().root.add_child(m)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await get_tree().create_timer(0.5).timeout
	var p: Array = m.players
	p[0].global_position = Vector3(-30, 0.3, 20)
	p[1].global_position = Vector3(-29, 0.3, 16.5)
	p[2].global_position = Vector3(-31, 0.3, 15.5)
	p[3].global_position = Vector3(-27, 0.3, 15)
	for i in 4:
		p[i].protection = 0.0
	p[0].yaw = 0.0
	p[0].pitch = -0.1
	for i in [1, 2, 3]:
		p[i].yaw = PI * 0.5
		p[i].input.forced["move"] = Vector2(0, 0.6)
	p[1].weapon_index = 0
	p[3].weapon_index = 0
	await get_tree().create_timer(0.55).timeout
	var out := OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://anim.png"
	get_viewport().get_texture().get_image().save_png(out)
	await get_tree().create_timer(0.17).timeout
	get_viewport().get_texture().get_image().save_png(out.replace(".png", "_b.png"))
	p[0].input.forced["melee"] = true
	await get_tree().create_timer(0.12).timeout
	get_viewport().get_texture().get_image().save_png(out.replace(".png", "_c.png"))
	p[0].input.forced.erase("melee")
	await get_tree().create_timer(0.4).timeout
	p[0].pitch = 0.02
	p[0].yaw = PI * 0.15
	for i in [0, 3]:
		p[i].input.forced["zoom"] = true
	p[1].input.forced.erase("move")
	p[1].global_position = Vector3(-33, 0.3, 17)
	p[1].yaw = -PI * 0.5
	p[1].pitch = 0.05
	await get_tree().create_timer(0.4).timeout
	p[1]._shoot(Characters.WEAPONS["toy_crossbow"])
	await get_tree().create_timer(0.08).timeout
	get_viewport().get_texture().get_image().save_png(out.replace(".png", "_zoom.png"))
	get_tree().quit()
