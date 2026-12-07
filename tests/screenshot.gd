extends Node

# Renders a 4-player match for a few seconds and saves a screenshot: godot --path . res://tests/screenshot.tscn


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	Game.player_configs = [
		{"slot": 0, "team": 0, "character": "santa", "joy": -1},
		{"slot": 1, "team": 0, "character": "reindeer", "joy": -1},
		{"slot": 2, "team": 1, "character": "penguin", "joy": -1},
		{"slot": 3, "team": 1, "character": "snowman", "joy": -1},
	]
	var m = load("res://scenes/match.tscn").instantiate()
	get_tree().root.add_child(m)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await get_tree().create_timer(1.0).timeout
	var santa: Player = m.players[0]
	var deer: Player = m.players[1]
	var penguin: Player = m.players[2]
	var snowman: Player = m.players[3]
	santa.global_position = Vector3(-4, 0.2, -16)
	santa.yaw = PI * 0.92
	santa.pitch = 0.12
	deer.global_position = Vector3(2, 0.2, 18)
	deer.yaw = 0.15
	deer.pitch = 0.05
	penguin.global_position = Vector3(3, 0.2, -30)
	penguin.yaw = 0.0
	snowman.global_position = Vector3(0, 0.2, -22)
	snowman.yaw = PI
	snowman.pitch = -0.05
	await get_tree().create_timer(1.5).timeout
	var img := get_viewport().get_texture().get_image()
	var out := OS.get_user_data_dir().path_join("screenshot.png")
	if OS.get_cmdline_user_args().size() > 0:
		out = OS.get_cmdline_user_args()[0]
	img.save_png(out)
	print("saved ", out)

	deer.global_position = Vector3(-30, 0.2, -10)
	santa.global_position = Vector3(-29, 0.2, -10)
	await get_tree().create_timer(0.3).timeout
	m.try_form_sleigh(santa)
	deer.yaw = PI * 0.5
	santa.yaw = PI * 0.8
	snowman.global_position = Vector3(-36, 0.2, -2)
	snowman.yaw = -0.6
	snowman.pitch = 0.0
	penguin.global_position = Vector3(3.6, 0.3, 0)
	await get_tree().create_timer(0.5).timeout
	penguin.yaw = PI
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png(out.replace(".png", "_2.png"))

	m.split_sleigh(santa)
	await get_tree().create_timer(0.3).timeout
	penguin.global_position = Vector3(-12, 0.3, -6)
	penguin.yaw = PI * 0.5
	snowman.global_position = Vector3(-15, 0.3, -11)
	_aim(snowman, penguin.global_position + Vector3(0, -0.6, 0))
	santa.global_position = Vector3(4, 0.3, -36)
	_aim(santa, Vector3(0, -0.5, -28.5))
	deer.global_position = Vector3(-6, 0.3, -9)
	_aim(deer, penguin.global_position)
	await get_tree().create_timer(1.0).timeout
	get_viewport().get_texture().get_image().save_png(out.replace(".png", "_3.png"))
	penguin.global_position = Vector3(0, -2.2, -21)
	penguin.yaw = 0.0
	penguin.pitch = -0.1
	await get_tree().create_timer(0.4).timeout
	get_viewport().get_texture().get_image().save_png(out.replace(".png", "_4.png"))

	santa.global_position = Vector3(0, -2.4, -24)
	santa.yaw = 0.0
	penguin.global_position = Vector3(0, -2.4, -20.5)
	await get_tree().create_timer(0.3).timeout
	_aim(penguin, santa.global_position + Vector3(0, 0.4, 0))
	await get_tree().create_timer(0.3).timeout
	get_viewport().get_texture().get_image().save_png(out.replace(".png", "_5.png"))
	m.queue_free()
	var menu = load("res://scenes/menu.tscn").instantiate()
	get_tree().root.add_child(menu)
	await get_tree().process_frame
	menu.stats_page.visible = true
	await get_tree().create_timer(0.5).timeout
	get_viewport().get_texture().get_image().save_png(out.replace(".png", "_menu.png"))
	get_tree().quit()


func _aim(p: Player, target: Vector3) -> void:
	var d := target - (p.global_position + Vector3(0, p.eye_height(), 0))
	p.yaw = atan2(-d.x, -d.z)
	p.pitch = atan2(d.y, Vector2(d.x, d.z).length())