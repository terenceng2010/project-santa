extends Node

# Penguin Run test: godot --headless --fixed-fps 60 --path . res://tests/race_test.tscn
# Builds the track, checks its shape, then lets simple bots race it end to end.

var failures := 0
var m


func check(cond: bool, what: String) -> void:
	print(("PASS " if cond else "FAIL ") + what)
	if not cond:
		failures += 1


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	_run.call_deferred()


# Bot: look at a point a few samples down the track and hold forward.
func _steer(p: Player, track: RaceTrack) -> void:
	var i := track.sample_near(p.global_position)
	if i < 0:
		return
	var j := mini(i + 5, track.sample_count() - 1)
	var aim := track.pos[j]
	if p.swimming:
		aim.y += track.floor_off(j, 0.0) * 0.5
	var to := aim - p.global_position
	p.yaw = atan2(-to.x, -to.z)
	p.pitch = clampf(atan2(to.y, Vector2(to.x, to.z).length()), -0.6, 0.6) if p.swimming else 0.0
	p.input.forced["move"] = Vector2(0, 1)


func _run() -> void:
	Game.map_id = "penguin_run"
	Game.player_configs = [
		{"slot": 0, "team": 0, "character": "penguin", "joy": -1},
		{"slot": 1, "team": 1, "character": "reindeer", "joy": -1},
		{"slot": 2, "team": 0, "character": "elf", "joy": -1},
		{"slot": 3, "team": 1, "character": "snowman", "joy": -1},
	]
	m = load("res://scenes/match.tscn").instantiate()
	get_tree().root.add_child(m)
	await frames(5)
	var track := m.world as RaceTrack
	m.race.save_records = false
	check(track != null and m.race != null, "race map builds a track and race rules")
	check(track.sample_count() > 500, "track has %d samples (%.0f m)" % [track.sample_count(), track.sample_count() * RaceTrack.STEP])
	print("drop: %.0f m" % (track.pos[0].y - track.pos[track.sample_count() - 1].y))
	# Legs of the track must not cross each other at the same height.
	var clash := ""
	for a in range(0, track.sample_count(), 3):
		for b in range(a + 40, track.sample_count(), 3):
			var d: Vector3 = track.pos[a] - track.pos[b]
			var room: float = (track.width[a] + track.width[b]) * 0.5 + 8.0
			if Vector2(d.x, d.z).length() < room and absf(d.y) < 14.0:
				clash = "%s / %s" % [track.section_name(a), track.section_name(b)]
				break
		if clash != "":
			break
	check(clash == "", "no overlapping legs " + clash)
	check(m.race.fish.size() > 60, "%d fish along the track" % m.race.fish.size())
	check(m.bells.size() >= 4, "ammo bells along the track")
	check(m.presents.is_empty(), "no presents on the race map")
	var peng: Player = m.players[0]
	var deer: Player = m.players[1]
	check(peng.is_foe(m.players[2]), "free-for-all: same colour is still a foe")
	await frames(30)
	var start := peng.global_position
	peng.input.forced["move"] = Vector2(0, 1)
	await frames(30)
	check(peng.frozen and peng.global_position.distance_to(start) < 0.2, "racers are held on the grid during the countdown")
	var behind := peng.view_transform().origin.distance_to(peng.camera_transform().origin)
	check(peng.chase_active() and behind > 2.0, "race starts in the chase camera (%.1f m behind the eye)" % behind)
	check(peng.camera.unproject_position(peng.aim_point()).distance_to(peng.camera.get_viewport().get_visible_rect().size * 0.5) < 200.0, "crosshair lands near the middle of the screen")
	peng.third_person = false
	check(not peng.chase_active() and peng.view_transform() == peng.camera_transform(), "and switches to first person")
	peng.third_person = true
	check(track.surface_point(track.start_gate_sample, 0).distance_to(start) < 20.0, "grid is at the start gate")
	await frames(int(RaceMode.COUNTDOWN * 60) - 50)
	check(m.race.racing() and not peng.frozen, "GO after the countdown")

	var report := {}
	var deaths := {}
	var t := 0
	var last_section := {}
	var peng_kinds := {}  # surface kind -> [frames on the floor, frames belly-down]
	while t < 60 * 300 and not m.race.lounging():
		for p in m.players:
			_steer(p, track)
			if p.dead and p.respawn_timer > track.respawn_time() - 0.02:
				deaths[p.slot] = deaths.get(p.slot, 0) + 1
				var di := track.sample_near(p.global_position)
				print("  death: %s at %s (%s, lat %.1f, dy %.1f)" % [m.race.racers[p.slot].name, RaceMode.time_text(m.race.clock), track.section_name(di), track.lateral(di, p.global_position), p.global_position.y - track.pos[di].y])
			if p == peng and p.is_on_floor() and not p.dead and not p.swimming:
				var ki := track.sample_near(p.global_position)
				if ki >= 0:
					var c: Array = peng_kinds.get(track.kind_at(ki), [0, 0])
					peng_kinds[track.kind_at(ki)] = [c[0] + 1, c[1] + int(p.belly)]
					var sname := track.section_name(ki)
					var cs: Array = peng_kinds.get(sname, [0, 0])
					peng_kinds[sname] = [cs[0] + 1, cs[1] + int(p.belly)]
			var r: Dictionary = m.race.racers[p.slot]
			var sn := track.section_name(r.progress)
			if last_section.get(p.slot, "") != sn:
				last_section[p.slot] = sn
				report["%d %s" % [p.slot, sn]] = m.race.clock
		await get_tree().physics_frame
		t += 1
	for p in m.players:
		var r: Dictionary = m.race.racers[p.slot]
		print("%s: %s, fish %d, progress %d%%, deaths %d" % [r.name, RaceMode.time_text(r.finish) if r.finish >= 0.0 else "DNF", r.fish, int(track.progress_fraction(r.progress) * 100), deaths.get(p.slot, 0)])
	var keys := report.keys()
	for k in keys:
		if k.begins_with("0 ") or k.begins_with("3 "):
			print("  ", k, " @ ", RaceMode.time_text(report[k]))
	check(m.race.racers[0].finish > 0.0, "penguin bot finishes the run")
	check(m.race.racers[1].finish > 0.0, "reindeer bot finishes the run")
	check(m.race.racers[0].fish > 0, "penguin picked up fish")
	check(m.race.racers[0].finish < m.race.racers[1].finish or m.race.racers[1].finish < 0.0, "penguin beats the reindeer")
	var ice: Array = peng_kinds.get("ice", [0, 0])
	var cob: Array = peng_kinds.get("cobble", [0, 0])
	check(ice[0] > 0 and ice[1] > ice[0] * 0.9, "penguin belly-slides the icy hairpins")
	# A few frames of grace while it gets up as it rolls off the ice or snow onto the stone.
	check(cob[0] > 0 and cob[1] < 20, "penguin stands up and runs on the High Street's stone (%d/%d frames belly-down)" % [cob[1], cob[0]])
	var chute: Array = peng_kinds.get("The Chute", [0, 0])
	check(chute[0] > 0 and chute[1] > chute[0] * 0.7, "penguin belly-slides down the snowy Chute (%d/%d)" % [chute[1], chute[0]])
	var top: Array = peng_kinds.get("Summit start", [0, 0])
	check(top[0] > 0 and top[1] < top[0] * 0.2, "penguin walks on the flat snow at the start (%d/%d)" % [top[1], top[0]])
	check(m.race.lounging() and m.result_text.contains("FISH SCORE"), "results show both boards")
	check(not m.players[0].frozen and not m.players[0].is_foe(m.players[1]), "winter house: free to walk about, no fighting")
	check(track._board_order.text.contains("P1 Penguin") and track._board_fish.text.contains("FISH SCORE"), "the winter house board shows both leaderboards")
	var house_y := track.pos[track.pos.size() - 1].y
	await frames(120)
	var p0: Player = m.players[3]
	check(p0.global_position.y > house_y - 2.0 and not p0.dead, "racers stay on their feet in the winter house")
	print(m.result_text)
	var named: Player = m.players[0]
	named.display_name = "Terence"
	check(named.full_label() == "Terence (Penguin)" and m.players[1].full_label() == "P2 Reindeer", "boards name players with their class")
	named.display_name = ""
	# Fish: back fast, but each player takes a given fish only once.
	var f: Fish = m.race.fish[5]
	f.taken.clear()
	f.active = true
	var pa: Player = m.players[0]
	var pb: Player = m.players[1]
	pa.global_position = f.global_position - (pa.center() - pa.global_position)
	m.race._update_fish(0.016)
	check(not f.active and f.taken.has(pa.slot), "a fish is taken")
	m.race._update_fish(Fish.RESPAWN + 0.1)
	check(f.active, "and back %.1f s later" % Fish.RESPAWN)
	m.race._update_fish(0.016)
	check(f.active, "the same player can't take it twice")
	pb.global_position = f.global_position - (pb.center() - pb.global_position)
	m.race._update_fish(0.016)
	check(not f.active and f.taken.has(pb.slot), "but someone else can")
	m.queue_free()
	await frames(2)
	await _cave_run()
	await _climb_run()
	print("RACE TEST DONE, failures: %d" % failures)
	get_tree().quit(1 if failures > 0 else 0)


# A penguin dives into the water lane at Frozen Falls and swims the secret cave to the ski jump.
func _cave_run() -> void:
	Game.player_configs = [{"slot": 0, "team": 0, "character": "penguin", "joy": -1}]
	m = load("res://scenes/match.tscn").instantiate()
	get_tree().root.add_child(m)
	await frames(3)
	m.race.save_records = false
	var track := m.world as RaceTrack
	m.race.clock = 0.0
	await frames(2)
	var p: Player = m.players[0]
	check(track.is_in_water(track._cp(track.cave_mouth + 10, track.cave_lat(track.cave_mouth + 10), -5.3)), "cave is full of water")
	check(not track.is_in_water(track.surface_point(track.cave_mouth + 10, 0.0) + Vector3.UP), "road above the cave is dry")
	var start := track.cave_dive - 6
	p.global_position = track.pos[start] + track.right[start] * track.CAVE_LAT_IN + Vector3.DOWN * 1.2
	p.velocity = Vector3.ZERO
	p.checkpoint_sample = track.sec_start[16]
	m.race.racers[0].progress = start
	var t := 0
	var deepest := 0.0
	while t < 60 * 30 and track.sample_near(p.global_position) < track.cave_end + 4:
		var i := track.sample_near(p.global_position)
		var j := mini(i + 4, track.sample_count() - 1)
		var aim := track._cp(j, track.cave_lat(j), (track.CAVE_CEIL + track.CAVE_FLOOR) * 0.5)
		if i >= track.cave_exit - 1:
			aim = track._cp(j, track.cave_lat(j), 1.0)
		var to := aim - p.global_position
		p.yaw = atan2(-to.x, -to.z)
		p.pitch = clampf(atan2(to.y, Vector2(to.x, to.z).length()), -0.8, 0.8)
		p.input.forced["move"] = Vector2(0, 1)
		# No jumping: the exit pool slopes up to the road.
		p.input.forced["jump"] = false
		deepest = minf(deepest, p.global_position.y - track.pos[i].y)
		await get_tree().physics_frame
		t += 1
	var secs := t / 60.0
	var metres := (track.cave_end - start) * RaceTrack.STEP
	print("cave run: %.1f s for %.0f m (%.1f m/s), deepest %.1f m, dead %s" % [secs, metres, metres / secs, deepest, p.dead])
	check(not p.dead and t < 60 * 30, "penguin swims the cave and walks out up the slope at the ski jump, no jump needed")
	check(deepest < -4.0, "it really went under the hairpins")
	check(m.race.racers[0].fish > 0, "and picked up cave fish (%d)" % m.race.racers[0].fish)
	m.queue_free()
	await frames(2)


# A penguin turned round on the snowy Chute walks back up it on its feet.
func _climb_run() -> void:
	Game.player_configs = [{"slot": 0, "team": 0, "character": "penguin", "joy": -1}]
	m = load("res://scenes/match.tscn").instantiate()
	get_tree().root.add_child(m)
	await frames(3)
	m.race.save_records = false
	var track := m.world as RaceTrack
	m.race.clock = 0.0
	await frames(2)
	var p: Player = m.players[0]
	var i := track.sec_start[1] + 20
	p.global_position = track.surface_point(i, 0.0) + Vector3.UP * 0.3
	p.velocity = Vector3.ZERO
	p.checkpoint_sample = track.sec_start[1]
	m.race.racers[0].progress = i
	var up := -track.fwd[i]
	p.yaw = atan2(-up.x, -up.z)
	p.input.forced["move"] = Vector2(0, 1)
	p.input.forced["jump"] = false
	var on_floor := 0
	var down := 0
	for t in 60 * 3:
		await get_tree().physics_frame
		if t > 30 and p.is_on_floor():
			on_floor += 1
			down += int(p.belly)
	var climbed := track.sample_near(p.global_position) < i
	check(on_floor > 60 and climbed and down == 0, "penguin walks back up the Chute on its feet (%d/%d frames belly-down)" % [down, on_floor])
	m.queue_free()
	await frames(2)
