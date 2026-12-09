class_name RaceMode
extends Node

# Penguin Run rules: a countdown on the start grid, then everyone races to the finish arch.
# Fish along the track score points, with a combo for grabbing them close together.
# Two boards at the end: finish order (times) and fish score. The host keeps the best ever in a file.

const COUNTDOWN := 4.0
const FINISH_GRACE := 60.0
const TIME_CAP := 420.0
const COMBO_WINDOW := 2.0
const RESULTS_SECONDS := 15.0
# A dedicated server with nobody to press Enter goes back to the lobby after this long.
const LOUNGE_MAX := 600.0
const RECORDS_PATH := "user://penguin_run_records.json"
const RECORDS_KEEP := 5

enum Phase { COUNTDOWN, RACING, DONE }

var m: Node
var track: RaceTrack
var phase := Phase.COUNTDOWN
var clock := -COUNTDOWN
var first_finish := -1.0
var done_at := -1.0
var fish: Array[Fish] = []
# slot -> {progress, fish, combo, combo_t, finish, name}
var racers := {}
var new_records: Array[String] = []
var records := {"times": [], "fish": []}
# Tests turn this off so they don't write over the real records.
var save_records := true


func setup(p_match: Node, p_track: RaceTrack) -> void:
	m = p_match
	track = p_track
	var spots := track.fish_spots()
	for k in spots.size():
		var f := Fish.new()
		m.arena.add_child(f)
		f.global_position = spots[k][0]
		f.setup(spots[k][1], k * 0.37)
		fish.append(f)
	records = load_records()


func add_racer(p: Player) -> void:
	racers[p.slot] = {"progress": 0, "fish": 0, "combo": 0, "combo_t": -10.0, "finish": -1.0, "name": "P%d %s" % [p.slot + 1, p.stats.name]}
	p.checkpoint_sample = 0


func racing() -> bool:
	return phase == Phase.RACING


# Host only.
func tick(delta: float) -> void:
	if phase == Phase.DONE:
		# After the race: everyone hangs out in the winter house until the host heads back.
		clock += delta
		if Net.dedicated and clock - done_at > LOUNGE_MAX:
			Game.back_to_menu()
		return
	var was := clock
	clock += delta
	if clock < 0.0:
		if ceili(was) != ceili(clock):
			Sfx.play("hit", 1.5, -2.0)
	elif was < 0.0:
		phase = Phase.RACING
		Sfx.play("start")
		m.announce("GO!")
	for p in m.players:
		p.frozen = clock < 0.0
		if not racers.has(p.slot):
			add_racer(p)
		_track_progress(p)
	_update_fish(delta)
	var all_done := not racers.is_empty() and racers.values().all(func(r): return r.finish >= 0.0)
	if all_done or (first_finish >= 0.0 and clock - first_finish > FINISH_GRACE) or clock > TIME_CAP:
		finish_race()


func _track_progress(p: Player) -> void:
	var r: Dictionary = racers[p.slot]
	if p.dead or r.finish >= 0.0:
		return
	var i := track.sample_near(p.global_position)
	# Progress only moves forward, and never by a jump bigger than a gap could explain.
	if i > r.progress and i - r.progress < 40:
		r.progress = i
		for cp in track.checkpoints:
			if cp <= i and cp > p.checkpoint_sample:
				p.checkpoint_sample = cp
	if r.progress >= track.finish_sample and clock >= 0.0:
		r.finish = clock
		var place := _finished_count()
		if first_finish < 0.0:
			first_finish = clock
		Sfx.play("capture", 1.1)
		m.announce("%s finished %s!  %s" % [r.name, ordinal(place), time_text(clock)])


func _finished_count() -> int:
	var n := 0
	for r in racers.values():
		if r.finish >= 0.0:
			n += 1
	return n


func _update_fish(delta: float) -> void:
	for f in fish:
		if not f.active:
			f.timer -= delta
			if f.timer <= 0.0:
				f.active = true
			continue
		for p in m.players:
			if p.dead or not racers.has(p.slot) or f.taken.has(p.slot):
				continue
			if p.center().distance_squared_to(f.global_position) < Fish.RADIUS * Fish.RADIUS:
				_collect(p, f)
				break


func _collect(p: Player, f: Fish) -> void:
	var r: Dictionary = racers[p.slot]
	if clock - r.combo_t < COMBO_WINDOW:
		r.combo += 1
	else:
		r.combo = 0
	r.combo_t = clock
	var pts := f.points() * combo_mult(r.combo)
	r.fish += pts
	f.taken[p.slot] = true
	_mark_spent()
	f.active = false
	f.timer = Fish.RESPAWN
	p._sfx("jingle", 1.6 if f.golden else 2.0, -6.0 if f.golden else -10.0)


# The one player watching this screen (a phone or browser, or a lone player on the PC), or -1
# when several share the screen.
func _viewer_slot() -> int:
	if m.own_player:
		return m.own_player.slot
	var slot := -1
	for p in m.players:
		if p.camera:
			if slot >= 0:
				return -1
			slot = p.slot
	return slot


# Fish the watching player already took are hidden for them.
func _mark_spent() -> void:
	var v := _viewer_slot()
	for f in fish:
		f.spent_here = v >= 0 and f.taken.has(v)


static func combo_mult(combo: int) -> int:
	return 1 + mini(combo / 3, 2)


# Finish order: finishers by time, then everyone else by how far down the mountain they got.
func standings() -> Array:
	var slots := racers.keys()
	slots.sort_custom(func(a, b):
		var ra: Dictionary = racers[a]
		var rb: Dictionary = racers[b]
		var fa: bool = ra.finish >= 0.0
		var fb: bool = rb.finish >= 0.0
		if fa != fb:
			return fa
		if fa:
			return ra.finish < rb.finish
		return ra.progress > rb.progress)
	return slots


func place_of(slot: int) -> int:
	return standings().find(slot) + 1


func fish_board() -> Array:
	var slots := racers.keys()
	slots.sort_custom(func(a, b): return racers[a].fish > racers[b].fish)
	return slots


func finish_race() -> void:
	if phase == Phase.DONE:
		return
	phase = Phase.DONE
	done_at = clock
	# Anyone still out on the course is brought down to the winter house.
	var k := 0
	for p in m.players:
		p.frozen = false
		p.checkpoint_sample = RaceTrack.LOUNGE
		if racers.has(p.slot) and racers[p.slot].finish < 0.0:
			var at: Array = track.lounge_spot(k)
			p.global_position = at[0]
			p.yaw = at[1]
			p.velocity = Vector3.ZERO
			k += 1
	if not Net.is_client() and save_records:
		_save_records()
	m.result_text = results_text()
	track.set_board(order_text(), fish_text())
	Sfx.play("capture", 0.8)


func lounging() -> bool:
	return phase == Phase.DONE


func results_showing() -> bool:
	return phase == Phase.DONE and clock - done_at < RESULTS_SECONDS


func results_text() -> String:
	var lines: Array[String] = ["PENGUIN RUN RESULTS", ""]
	lines.append(boards_text())
	if not new_records.is_empty():
		lines.append("")
		lines.append_array(new_records)
	lines.append("")
	lines.append("Warm up in the winter house at the end of the square!")
	return "\n".join(lines)


func boards_text() -> String:
	return order_text() + "\n\n" + fish_text()


func order_text() -> String:
	var lines: Array[String] = ["FINISH ORDER"]
	var k := 1
	for slot in standings():
		var r: Dictionary = racers[slot]
		lines.append("%d.  %s   %s" % [k, r.name, time_text(r.finish) if r.finish >= 0.0 else "DNF (%d%%)" % int(track.progress_fraction(r.progress) * 100.0)])
		k += 1
	return "\n".join(lines)


func fish_text() -> String:
	var lines: Array[String] = ["FISH SCORE"]
	var k := 1
	for slot in fish_board():
		var r: Dictionary = racers[slot]
		lines.append("%d.  %s   %d" % [k, r.name, r.fish])
		k += 1
	return "\n".join(lines)


static func ordinal(n: int) -> String:
	if n % 100 >= 11 and n % 100 <= 13:
		return "%dth" % n
	match n % 10:
		1: return "%dst" % n
		2: return "%dnd" % n
		3: return "%drd" % n
	return "%dth" % n


static func time_text(t: float) -> String:
	t = maxf(t, 0.0)
	return "%d:%04.1f" % [int(t) / 60, fmod(t, 60.0)]


# --- High scores (host only) -----------------------------------------------------------------

static func load_records() -> Dictionary:
	var out := {"times": [], "fish": []}
	if not FileAccess.file_exists(RECORDS_PATH):
		return out
	var f := FileAccess.open(RECORDS_PATH, FileAccess.READ)
	if f == null:
		return out
	var data = JSON.parse_string(f.get_as_text())
	if data is Dictionary:
		out.times = data.get("times", [])
		out.fish = data.get("fish", [])
	return out


func _save_records() -> void:
	var date := Time.get_date_string_from_system()
	for r in racers.values():
		if r.finish >= 0.0:
			records.times.append({"name": r.name, "time": r.finish, "date": date})
		if r.fish > 0:
			records.fish.append({"name": r.name, "fish": r.fish, "date": date})
	records.times.sort_custom(func(a, b): return a.time < b.time)
	records.fish.sort_custom(func(a, b): return a.fish > b.fish)
	records.times = records.times.slice(0, RECORDS_KEEP)
	records.fish = records.fish.slice(0, RECORDS_KEEP)
	new_records.clear()
	if not records.times.is_empty() and racers.values().any(func(r): return r.finish >= 0.0 and is_equal_approx(r.finish, records.times[0].time) and records.times[0].date == date):
		new_records.append("NEW TRACK RECORD: %s %s" % [records.times[0].name, time_text(records.times[0].time)])
	if not records.fish.is_empty() and racers.values().any(func(r): return r.fish > 0 and r.fish == int(records.fish[0].fish) and records.fish[0].date == date):
		new_records.append("NEW FISH RECORD: %s %d" % [records.fish[0].name, int(records.fish[0].fish)])
	var f := FileAccess.open(RECORDS_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(records, "  "))


static func records_text(recs: Dictionary) -> String:
	var t: Array = recs.get("times", [])
	var fz: Array = recs.get("fish", [])
	if t.is_empty() and fz.is_empty():
		return "No Penguin Run records yet."
	var parts: Array[String] = []
	if not t.is_empty():
		parts.append("Track record: %s %s" % [t[0].name, time_text(t[0].time)])
	if not fz.is_empty():
		parts.append("Most fish: %s %d" % [fz[0].name, int(fz[0].fish)])
	return "     ".join(parts)


# --- Network (host -> clients) ----------------------------------------------------------------

func net_state() -> Array:
	var bits := PackedByteArray()
	bits.resize((fish.size() + 7) / 8)
	for k in fish.size():
		if fish[k].active:
			bits[k / 8] |= 1 << (k % 8)
	var rs := []
	for slot in racers:
		var r: Dictionary = racers[slot]
		var taken := PackedByteArray()
		taken.resize((fish.size() + 7) / 8)
		for k in fish.size():
			if fish[k].taken.has(slot):
				taken[k / 8] |= 1 << (k % 8)
		rs.append([slot, r.progress, r.fish, r.combo, r.finish, r.combo_t, taken])
	return [phase, clock, first_finish, bits, rs, done_at]


func net_apply(d: Array) -> void:
	var was := phase
	phase = d[0]
	if d.size() > 5:
		done_at = d[5]
	clock = d[1]
	first_finish = d[2]
	var bits: PackedByteArray = d[3]
	for k in mini(fish.size(), bits.size() * 8):
		var on := (bits[k / 8] >> (k % 8)) & 1 == 1
		if fish[k].active and not on and m.own_player and m.own_player.center().distance_to(fish[k].global_position) < 3.0:
			Sfx.play("jingle", 1.6 if fish[k].golden else 2.0, -8.0)
		fish[k].active = on
	for e in d[4]:
		var slot: int = e[0]
		if not racers.has(slot):
			var p: Player = m.by_slot.get(slot)
			racers[slot] = {"progress": 0, "fish": 0, "combo": 0, "combo_t": -10.0, "finish": -1.0, "name": "P%d %s" % [slot + 1, p.stats.name if p else "?"]}
		var r: Dictionary = racers[slot]
		r.progress = e[1]
		r.fish = e[2]
		r.combo = e[3]
		r.finish = e[4]
		r.combo_t = e[5]
		if e.size() > 6:
			var taken: PackedByteArray = e[6]
			for k in mini(fish.size(), taken.size() * 8):
				if (taken[k / 8] >> (k % 8)) & 1 == 1:
					fish[k].taken[slot] = true
	_mark_spent()
	if phase == Phase.DONE and was != Phase.DONE:
		track.set_board(order_text(), fish_text())
