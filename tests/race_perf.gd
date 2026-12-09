extends Node

# Frame-time check for the start of a Penguin Run (rendered, single player): reports frames
# that take far longer than the rest, with the race clock and section, so hitches can be traced.
#   godot --path . res://tests/race_perf.tscn

var m: Node
var spikes: Array[String] = []
var _last := 0
var _times: Array[float] = []


func _ready() -> void:
	_run.call_deferred()


func _steer(p: Player, track: RaceTrack) -> void:
	var i := track.sample_near(p.global_position)
	if i < 0:
		return
	var j := mini(i + 5, track.sample_count() - 1)
	var aim := track.pos[j]
	var to := aim - p.global_position
	p.yaw = atan2(-to.x, -to.z)
	p.pitch = 0.0
	p.input.forced["move"] = Vector2(0, 1)


func _run() -> void:
	Game.map_id = "penguin_run"
	Game.player_configs = [{"slot": 0, "team": 0, "character": "penguin", "joy": -1}]
	m = load("res://scenes/match.tscn").instantiate()
	get_tree().root.add_child(m)
	m.race.save_records = false
	var track := m.world as RaceTrack
	var p: Player = m.players[0]
	var limit := float(OS.get_cmdline_user_args()[0]) if OS.get_cmdline_user_args().size() > 0 else 25.0
	_last = Time.get_ticks_usec()
	while m.race.clock < limit:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var ms := (now - _last) / 1000.0
		_last = now
		_times.append(ms)
		if ms > 20.0:
			spikes.append("%6.0f ms at %5.1f s  %s" % [ms, m.race.clock, track.section_name(track.sample_near(p.global_position))])
		_steer(p, track)
	_times.sort()
	print("frames %d, median %.1f ms, 95%% %.1f ms" % [_times.size(), _times[_times.size() / 2], _times[int(_times.size() * 0.95)]])
	print("spikes over 60 ms: %d" % spikes.size())
	for s in spikes:
		print(s)
	get_tree().quit()
