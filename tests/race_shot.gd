extends Node

# Renders Penguin Run screenshots: godot --path . res://tests/race_shot.tscn -- out_dir

var out_dir := "user://"


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	if OS.get_cmdline_user_args().size() > 0:
		out_dir = OS.get_cmdline_user_args()[0]
	Game.map_id = "penguin_run"
	Game.player_configs = [
		{"slot": 0, "team": 0, "character": "penguin", "joy": -1},
		{"slot": 1, "team": 1, "character": "penguin", "joy": -1, "peer": 9001},
		{"slot": 2, "team": 0, "character": "reindeer", "joy": -1, "peer": 9002},
		{"slot": 3, "team": 1, "character": "snowman", "joy": -1, "peer": 9003},
	]
	var m = load("res://scenes/match.tscn").instantiate()
	get_tree().root.add_child(m)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var track := m.world as RaceTrack
	await get_tree().create_timer(1.0).timeout
	var me: Player = m.players[0]
	await _shot("01_start_grid")
	m.race.clock = 5.0
	await get_tree().create_timer(0.3).timeout
	# Stop the race clock so the posed racers stay put.
	m.race.phase = RaceMode.Phase.DONE
	# name, section, metres in, lateral, height above road, pitch, yaw offset
	var spots := [
		["02_chute", 1, 20.0, 0.0, 0.0, -0.15, 0.0],
		["03_hairpin", 2, 6.0, 2.0, 0.0, -0.1, 0.25],
		["04_moguls", 7, 20.0, 0.0, 0.0, -0.1, 0.0],
		["05_kicker", 8, 24.0, 0.0, 0.0, -0.05, 0.0],
		["06_gorge_air", 9, 4.0, 0.0, 4.0, -0.2, 0.0],
		["07_river", 11, 30.0, 0.0, 1.5, -0.05, 0.0],
		["08_tunnel", 12, 30.0, 0.0, 1.4, 0.0, 0.0],
		["09_flume", 14, 20.0, 0.0, 0.0, -0.1, 0.0],
		["10_lane", 16, 20.0, 1.0, 0.0, -0.1, 0.0],
		["11_finish", 21, 6.0, 0.0, 0.0, 0.0, 0.0],
		["13_ramp", 3, 10.0, 0.0, 0.0, -0.1, 0.0],
		["14_cave_mouth", 16, 66.0, -6.7, 0.6, -0.15, 0.0],
		["15_cave", 17, 24.0, -6.4, -7.2, 0.0, 0.0],
		["16_cave_exit", 19, 2.0, -4.9, -2.6, 0.5, 0.0],
		["17_high_street", 20, 22.0, 0.0, 2.5, -0.12, 0.0],
		["18_street_clock", 21, 2.0, 2.0, 0.5, 0.12, -0.15],
		["19_town_square", 22, 4.0, 0.0, 1.0, 0.05, 0.0],
	]
	# Optional second argument: only shots whose name contains it.
	var only: String = OS.get_cmdline_user_args()[1] if OS.get_cmdline_user_args().size() > 1 else ""
	for s in spots:
		if only != "" and not String(s[0]).contains(only):
			continue
		var i: int = track.sec_start[s[1]] + int(s[2] / RaceTrack.STEP)
		var others := [m.players[1], m.players[2], m.players[3]]
		for k in others.size():
			var o: Player = others[k]
			o.global_position = track.surface_point(i + 6 + k * 3, (k - 1) * 3.5) + Vector3.UP * (0.4 + maxf(s[4], 0.0))
			o.yaw = track.heading[i]
		me.global_position = track.surface_point(i, s[3]) + Vector3.UP * (0.3 + s[4])
		me.velocity = Vector3.ZERO
		me.yaw = track.heading[i] + s[6]
		me.pitch = s[5]
		me.frozen = true
		for o in others:
			o.frozen = true
		await get_tree().create_timer(0.4).timeout
		await _shot(s[0])
	# The winter house, after the race so the board is filled in.
	if only == "" or "house".contains(only) or only.contains("house"):
		m.race.phase = RaceMode.Phase.RACING
		m.race.finish_race()
		await get_tree().create_timer(0.2).timeout
		var e := track.pos.size() - 1
		var poses := [
			["20_house_outside", Vector3(-2, 2.6, 16), 0.0, 0.05],
			["21_house_door", Vector3(-1, 1.2, 1.5), 0.0, 0.12],
			["22_house_fire", Vector3(-1, 1.4, -10), 0.0, -0.05],
			["23_house_gallery", Vector3(-8.5, 6.4, -20.5), -2.6, -0.12],
			["24_house_board", Vector3(1.8, 2.0, -2), 0.0, 0.35],
		]
		var k := 0
		for o in m.players:
			var at: Array = track.lounge_spot(k * 2 + 1)
			o.global_position = at[0]
			o.yaw = at[1] + PI
			o.frozen = true
			k += 1
		for ps in poses:
			me.global_position = track._hx(ps[1])
			me.velocity = Vector3.ZERO
			me.yaw = track.heading[e] + ps[2]
			me.pitch = ps[3]
			me.frozen = true
			await get_tree().create_timer(0.5).timeout
			await _shot(ps[0])
	# TV overview following the leader.
	m.toggle_tv_mode()
	await get_tree().create_timer(1.0).timeout
	await _shot("12_tv_overview")
	get_tree().quit()


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := out_dir.path_join(name + ".png")
	img.save_png(path)
	print("saved ", path)
