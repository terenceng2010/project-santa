extends Node

# Windowed frame-time check while Santa fires: godot --path . res://tests/perf_test.tscn

var _deltas: Array[float] = []
var _recording := false
var _last := ""


func _ready() -> void:
	_run.call_deferred()


func _process(delta: float) -> void:
	if _recording:
		_deltas.append(delta)
		if delta > 0.03:
			print("spike %.1f ms after %s" % [delta * 1000.0, _last])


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
	await get_tree().create_timer(2.0).timeout
	var santa: Player = m.players[0]
	var snowman: Player = m.players[3]
	santa.global_position = Vector3(30, 0.2, 0)
	snowman.global_position = Vector3(30, 0.2, -10)
	santa.yaw = 0.0
	_recording = true
	await get_tree().create_timer(1.0).timeout
	var idle := _stats()
	_deltas.clear()
	for i in 6:
		_last = "rifle %d" % i
		santa._shoot(Characters.WEAPONS["candy_cane_rifle"])
		await get_tree().create_timer(0.3).timeout
		_last = "coal %d" % i
		santa._shoot(Characters.WEAPONS["coal_lobber"])
		await get_tree().create_timer(0.3).timeout
	var shooting := _stats()
	print("idle: ", idle)
	print("shooting: ", shooting)
	get_tree().quit()


func _stats() -> String:
	var mx := 0.0
	var total := 0.0
	for d in _deltas:
		mx = maxf(mx, d)
		total += d
	return "frames %d, avg %.1f ms, worst %.1f ms" % [_deltas.size(), total / maxf(1, _deltas.size()) * 1000.0, mx * 1000.0]
