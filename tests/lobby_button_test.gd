extends Node

# Touch BACK TO LOBBY button after a race: hidden mid-race, shown once the race is over, and a tap
# takes everyone back to the lobby. godot --path . res://tests/lobby_button_test.tscn [-- shot.png]

var failures := 0


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		failures += 1


func _tap(pos: Vector2) -> void:
	for pressed in [true, false]:
		var e := InputEventScreenTouch.new()
		e.index = 0
		e.position = pos
		e.pressed = pressed
		Input.parse_input_event(e)
	await get_tree().process_frame
	await get_tree().process_frame


func _run() -> void:
	Game.map_id = "penguin_run"
	Game.player_configs = [
		{"slot": 0, "team": 0, "character": "penguin", "joy": -1},
		{"slot": 1, "team": 1, "character": "penguin", "joy": -1, "peer": 9001},
	]
	var m = load("res://scenes/match.tscn").instantiate()
	get_tree().root.add_child(m)
	get_tree().current_scene = m
	m.client_input = PlayerInput.new()
	m._add_touch_controls()
	var tc: TouchControls = m.find_children("*", "TouchControls", true, false)[0]
	await get_tree().create_timer(1.0).timeout
	m.race.phase = RaceMode.Phase.RACING
	m.race.clock = 5.0
	await get_tree().process_frame
	_check(not tc._lobby_button_shown(), "no lobby button mid-race")
	await _tap(tc._lobby_rect().get_center())
	_check(get_tree().current_scene == m, "tapping where the button would be mid-race does nothing")
	m.race.phase = RaceMode.Phase.DONE
	m.race.done_at = m.race.clock - RaceMode.RESULTS_SECONDS - 1.0
	await get_tree().process_frame
	_check(tc._lobby_button_shown(), "lobby button shows once the race is over")
	_check(m.huds[0]._race_top().contains("BACK TO LOBBY"), "HUD points phone players at the button")
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(args[0])
	await _tap(tc._lobby_rect().get_center())
	await get_tree().create_timer(0.3).timeout
	_check(get_tree().current_scene != m, "tapping it goes back to the lobby")
	print("LOBBY BUTTON TEST DONE, failures: %d" % failures)
	get_tree().quit(1 if failures > 0 else 0)
