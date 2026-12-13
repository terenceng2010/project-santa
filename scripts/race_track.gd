class_name RaceTrack
extends Arena

# Penguin Run: a one-way downhill race built in code. A centre line is laid down section by
# section (length, turn, grade), then a cross-section is swept along it for the road, walls,
# river beds, the water tunnel and the flume. Everything else (water, ice, checkpoints, fish)
# is looked up from the nearest centre-line sample.

const STEP := 2.0
const START := Vector3(0, 260, 0)
const CELL := 8.0
const LAT_SEGS := 20
const WALL_H := 1.5
const RIVER_DEPTH := 2.6
const WATER_BELOW := 0.5
const TUNNEL_FLOOR := 4.6
const TUNNEL_CEIL := 1.1
const LANE_W := 3.6
const KERB_H := 0.25
# checkpoint_sample once the race is over: respawn in the winter house.
const LOUNGE := -5
const BOOST_SPEED := 25.0
const EASE := 10.0

# turn: degrees over the section, + is right. grade: metres dropped per metre. bank: degrees, into the turn.
const SECTIONS := [
	{"name": "Summit start", "len": 40, "turn": 0, "grade": 0.02, "kind": "snow", "w": 18},
	{"name": "The Chute", "len": 90, "turn": 0, "grade": 0.2, "kind": "snow", "w": 14},
	{"name": "Hairpin 1", "len": 74, "turn": -165, "grade": 0.08, "kind": "ice", "w": 13, "bank": 14},
	{"name": "Pine straight", "len": 54, "turn": 6, "grade": 0.13, "kind": "snow", "w": 13},
	{"name": "Hairpin 2", "len": 74, "turn": 170, "grade": 0.08, "kind": "ice", "w": 13, "bank": 14},
	{"name": "Lamp straight", "len": 44, "turn": 0, "grade": 0.13, "kind": "ice", "w": 13},
	{"name": "Hairpin 3", "len": 66, "turn": -150, "grade": 0.08, "kind": "ice", "w": 13, "bank": 14},
	{"name": "Mogul field", "len": 96, "turn": 25, "grade": 0.11, "kind": "bumps", "w": 17},
	{"name": "Big kicker", "len": 54, "turn": 0, "grade": 0.14, "kind": "kicker", "w": 15},
	{"name": "The gorge", "len": 22, "turn": 0, "grade": 0.42, "kind": "gap", "w": 15},
	{"name": "Landing", "len": 44, "turn": 0, "grade": 0.2, "kind": "snow", "w": 19},
	{"name": "Glacier river", "len": 140, "turn": -55, "grade": 0.06, "kind": "river", "w": 13},
	{"name": "Water tunnel", "len": 72, "turn": 35, "grade": 0.06, "kind": "tunnel", "w": 9},
	{"name": "River mouth", "len": 32, "turn": 0, "grade": 0.05, "kind": "river", "w": 13},
	{"name": "Bobsled flume", "len": 74, "turn": 85, "grade": 0.13, "kind": "flume", "w": 11, "bank": 8},
	{"name": "Flume twist", "len": 74, "turn": -85, "grade": 0.13, "kind": "flume", "w": 11, "bank": 8},
	{"name": "Frozen falls", "len": 96, "turn": 0, "grade": 0.1, "kind": "lane", "w": 17},
	{"name": "Hairpin 4", "len": 66, "turn": 165, "grade": 0.08, "kind": "ice", "w": 13, "bank": 14},
	{"name": "Hairpin 5", "len": 66, "turn": -165, "grade": 0.08, "kind": "ice", "w": 13, "bank": 14},
	{"name": "Ski jump", "len": 54, "turn": 0, "grade": 0.16, "kind": "kicker", "w": 15},
	{"name": "The drop", "len": 24, "turn": 0, "grade": 0.5, "kind": "gap", "w": 15},
	{"name": "High Street", "len": 80, "turn": 0, "grade": 0.07, "kind": "cobble", "w": 16},
	{"name": "Town square", "len": 40, "turn": 0, "grade": 0.0, "kind": "cobble", "w": 26},
]
const FINISH_SECTION := 21
const FINISH_AT := 30.0

# Small jump ramps: section, metres in, centre lateral. Each is RAMP_LEN long and RAMP_H high.
const RAMPS := [[3, 22.0, 0.0], [5, 14.0, -3.0], [7, 72.0, 3.5], [16, 40.0, 4.0], [21, 8.0, 0.0]]
const RAMP_LEN := 7.0
const RAMP_H := 1.3
const RAMP_HW := 2.3

# The secret cave: the Frozen Falls water lane dives into an ice cave that runs under the last two
# hairpins with a fast current and comes up through a pool at the start of the ski jump.
const CAVE_FROM := 17
const CAVE_TO := 19
const CAVE_DIVE := 16.0
const CAVE_EXIT := 22.0
const CAVE_HW := 1.875
const CAVE_FLOOR := -7.0
const CAVE_CEIL := -3.6
const CAVE_LAT_IN := -6.7
const CAVE_LAT_OUT := -4.875
const CAVE_CURRENT := 20.0

# Per-sample data, index = sample number along the track.
var pos := PackedVector3Array()
var fwd := PackedVector3Array()
var right := PackedVector3Array()
var heading := PackedFloat32Array()
var bank := PackedFloat32Array()
var width := PackedFloat32Array()
var sec := PackedInt32Array()
var sec_s := PackedFloat32Array()
var dist := PackedFloat32Array()
var sec_start: Array[int] = []
var checkpoints: Array[int] = []
var finish_sample := 0
var start_gate_sample := 0
# Cave sample range: dive starts in the lane, mouth under the first hairpin, exit pool at the ski jump.
var cave_dive := 0
var cave_mouth := 0
var cave_exit := 0
var cave_end := 0
var _grid := {}
var _mats := {}
var _tools := {}
var _collision := PackedVector3Array()


func build() -> void:
	_lay_centre_line()
	_index()
	_environment()
	_sweep()
	_water()
	_portals()
	_boost_arrows()
	_gates()
	_scenery()


# --- Centre line ----------------------------------------------------------------------------

func _lay_centre_line() -> void:
	var p := START
	var h := 0.0
	var d := 0.0
	var prev_grade: float = SECTIONS[0].grade
	for si in SECTIONS.size():
		var s: Dictionary = SECTIONS[si]
		sec_start.append(pos.size())
		var n := int(round(float(s.len) / STEP))
		var turn := deg_to_rad(float(s.turn))
		var bank_max := deg_to_rad(float(s.get("bank", 0.0))) * signf(turn)
		var grade: float = s.grade
		for k in n:
			var t := (k + 0.5) / float(n)
			var local_s := k * STEP
			# Turn rate follows 6t(1-t) so curvature eases in and out and the total is exactly `turn`.
			var dh := turn * 6.0 * t * (1.0 - t) / float(n)
			# Grade blends from the previous section over the first metres (gaps keep their real drop).
			var g := grade
			if s.kind != "gap" and local_s < EASE * 1.5:
				g = lerpf(prev_grade, grade, smoothstep(0.0, EASE * 1.5, local_s))
			var f := Vector3(-sin(h), 0.0, -cos(h))
			pos.append(p)
			heading.append(h)
			var tangent := (f + Vector3.DOWN * g).normalized()
			fwd.append(tangent)
			right.append(Vector3(cos(h), 0.0, -sin(h)))
			bank.append(bank_max * sin(PI * t))
			width.append(float(s.w))
			sec.append(si)
			sec_s.append(local_s)
			dist.append(d)
			p += f * STEP + Vector3.DOWN * g * STEP
			h -= dh
			d += STEP
		prev_grade = grade
		if s.kind != "gap" and s.kind != "tunnel":
			checkpoints.append(sec_start[si])
	finish_sample = sec_start[FINISH_SECTION] + int(FINISH_AT / STEP)
	cave_mouth = sec_start[CAVE_FROM]
	cave_dive = cave_mouth - int(CAVE_DIVE / STEP)
	cave_exit = sec_start[CAVE_TO]
	cave_end = cave_exit + int(CAVE_EXIT / STEP)
	start_gate_sample = sec_start[0] + int(34.0 / STEP)


func _index() -> void:
	for i in pos.size():
		var c := Vector2i(floori(pos[i].x / CELL), floori(pos[i].z / CELL))
		if not _grid.has(c):
			_grid[c] = []
		_grid[c].append(i)


func sample_count() -> int:
	return pos.size()


# Nearest centre-line sample. Height counts double, so stacked legs of a hairpin don't mix up.
func sample_near(p: Vector3) -> int:
	var c := Vector2i(floori(p.x / CELL), floori(p.z / CELL))
	var best := -1
	var best_d := INF
	var r := 2
	for dx in range(-r, r + 1):
		for dz in range(-r, r + 1):
			var list: Array = _grid.get(c + Vector2i(dx, dz), [])
			for i in list:
				var o: Vector3 = p - pos[i]
				var dd := o.x * o.x + o.z * o.z + o.y * o.y * 4.0
				if dd < best_d:
					best_d = dd
					best = i
	return best


func kind_at(i: int) -> String:
	return SECTIONS[sec[i]].kind


func section_name(i: int) -> String:
	return SECTIONS[sec[maxi(i, 0)]].name


func section_len(i: int) -> float:
	return float(SECTIONS[sec[i]].len)


func lateral(i: int, p: Vector3) -> float:
	return (p - pos[i]).dot(right[i])


func progress_fraction(i: int) -> float:
	return clampf(float(i) / float(finish_sample), 0.0, 1.0)


# 0 in the middle of a section, rising to 1 at a boundary with a section of another kind.
func _edge_env(i: int, kinds: Array) -> float:
	var si := sec[i]
	var s := sec_s[i]
	var l := section_len(i)
	var e := 1.0
	if si > 0 and not kinds.has(SECTIONS[si - 1].kind):
		e = minf(e, smoothstep(0.0, EASE, s))
	if si < SECTIONS.size() - 1 and not kinds.has(SECTIONS[si + 1].kind):
		e = minf(e, smoothstep(0.0, EASE, l - STEP - s))
	return e


const WET := ["river", "tunnel"]


# Floor height at sample i, lat metres right of centre, relative to the centre line (before banking).
func floor_off(i: int, lat: float) -> float:
	return _base_floor(i, lat) + ramp_height(i, lat)


func _ramp_at(i: int, lat: float) -> Array:
	for r in RAMPS:
		if sec[i] == r[0]:
			var t: float = (sec_s[i] - r[1]) / RAMP_LEN
			if t >= 0.0 and t <= 1.0 and absf(lat - r[2]) < RAMP_HW:
				return [t, 1.0 - smoothstep(RAMP_HW - 0.7, RAMP_HW, absf(lat - r[2]))]
	return []


func ramp_height(i: int, lat: float) -> float:
	var r := _ramp_at(i, lat)
	return RAMP_H * r[0] * r[1] if not r.is_empty() else 0.0


func _base_floor(i: int, lat: float) -> float:
	var k := kind_at(i)
	var hw := width[i] * 0.5
	var s := sec_s[i]
	match k:
		"bumps":
			var env := _edge_env(i, ["bumps"])
			return 0.6 * env * sin(dist[i] * 0.55 + lat * 0.35) * cos(lat * 0.75)
		"kicker":
			var l := section_len(i)
			var t := clampf((s - (l - 16.0)) / 14.0, 0.0, 1.0)
			return t * t * 3.2
		"river":
			# Into a tunnel the bed keeps dropping, so the tunnel floor starts deep.
			return -RIVER_DEPTH * _edge_env(i, WET)
		"tunnel":
			var env := smoothstep(0.0, 8.0, s) * smoothstep(0.0, 8.0, section_len(i) - STEP - s)
			return -lerpf(RIVER_DEPTH, TUNNEL_FLOOR, env)
		"flume":
			var env := _edge_env(i, ["flume"])
			return 3.4 * pow(clampf(absf(lat) / hw, 0.0, 1.0), 2.2) * env
		"lane":
			var env := _edge_env(i, ["lane"])
			var deep := 2.2
			if i >= cave_dive:
				# The lane keeps going and dives towards the cave mouth.
				env = smoothstep(0.0, EASE, s)
				deep = lerpf(2.2, -CAVE_FLOOR, smoothstep(float(cave_dive), float(cave_mouth), float(i)))
			var inner := -hw + LANE_W
			var dip := smoothstep(inner + 0.9, inner - 0.3, lat)
			return -deep * dip * env
	return 0.0


func water_level(i: int) -> float:
	var k := kind_at(i)
	if k == "river" or k == "tunnel" or k == "lane":
		return pos[i].y - WATER_BELOW
	return -INF


func _wet_at(i: int, lat: float) -> bool:
	var k := kind_at(i)
	if k == "river" or k == "tunnel":
		return absf(lat) < width[i] * 0.5 + 0.5 and _edge_env(i, WET) > 0.25
	if k == "lane":
		var env := smoothstep(0.0, EASE, sec_s[i]) if i >= cave_dive else _edge_env(i, ["lane"])
		return lat < -width[i] * 0.5 + LANE_W - 0.3 and env > 0.3
	return false


func ceiling(i: int) -> float:
	if kind_at(i) != "tunnel":
		return INF
	var s := sec_s[i]
	var l := section_len(i) - STEP
	# The roof dips in over the first metres so the current steers swimmers under it, and lifts at the far end.
	var dip := smoothstep(0.0, 8.0, s) * smoothstep(0.0, 8.0, l - s)
	return lerpf(3.0, -TUNNEL_CEIL, dip)


func cave_lat(i: int) -> float:
	return lerpf(CAVE_LAT_IN, CAVE_LAT_OUT, smoothstep(float(cave_mouth), float(cave_exit), float(i)))


func cave_floor(i: int) -> float:
	if i < cave_exit:
		return CAVE_FLOOR
	# The exit pool's floor rises in a long even slope that comes out flush with the road, so a
	# swimmer just carries on up it and out instead of having to jump.
	var t := clampf(float(i - cave_exit) / float(cave_end - cave_exit), 0.0, 1.0)
	return lerpf(CAVE_FLOOR, -0.02, t)


# Is p inside the cave tube or its exit pool? Returns the height of the water there, or -INF.
func cave_water(i: int, p: Vector3) -> float:
	if i < cave_mouth or i > cave_end:
		return -INF
	if absf(lateral(i, p) - cave_lat(i)) > CAVE_HW + 0.3:
		return -INF
	var y := p.y - pos[i].y
	if y < cave_floor(i) - 1.0:
		return -INF
	if i < cave_exit:
		return pos[i].y + CAVE_CEIL if y < CAVE_CEIL + 0.2 else -INF
	return pos[i].y - WATER_BELOW if y < -WATER_BELOW else -INF


# Banked frame: right and up vectors tilted around the forward direction.
func _rb(i: int) -> Vector3:
	return (right[i] * cos(bank[i]) + Vector3.DOWN * sin(bank[i])).normalized()


func _ub(i: int) -> Vector3:
	return _rb(i).cross(fwd[i]).normalized()


func surface_point(i: int, lat: float) -> Vector3:
	return pos[i] + _rb(i) * lat + _ub(i) * floor_off(i, lat)


# --- Arena interface ------------------------------------------------------------------------

func has_bases() -> bool:
	return false


func base_center(_team: int) -> Vector3:
	return Vector3(0, -10000, 0)


func downhill() -> bool:
	return true


func respawn_time() -> float:
	return 2.0


func spawn_protection() -> float:
	return 3.0


func is_in_water(p: Vector3) -> bool:
	var i := sample_near(p)
	if i < 0:
		return false
	if cave_water(i, p) > -INF:
		return true
	var lat := lateral(i, p)
	return _wet_at(i, lat) and p.y < water_level(i) and p.y > pos[i].y + minf(-TUNNEL_FLOOR, CAVE_FLOOR) - 1.0


func water_y(p: Vector3) -> float:
	var i := sample_near(p)
	if i >= 0 and cave_water(i, p) > -INF:
		return cave_water(i, p)
	return water_level(i) if i >= 0 and water_level(i) > -INF else p.y


func water_current(p: Vector3) -> Vector3:
	var i := sample_near(p)
	if i < 0:
		return Vector3.ZERO
	var cw := cave_water(i, p)
	if cw > -INF:
		var cf := Vector3(fwd[i].x, 0.0, fwd[i].z).normalized() * CAVE_CURRENT
		if i >= cave_exit:
			cf = cf * 0.6 + Vector3.UP * 3.0
		return cf
	var speed := 0.0
	match kind_at(i):
		"river": speed = 5.0
		"tunnel": speed = 7.0
		"lane": speed = 4.0
	var f := Vector3(fwd[i].x, 0.0, fwd[i].z).normalized() * speed
	# The tunnel sucks swimmers down under the roof at the mouth and lifts them out at the far end.
	if kind_at(i) == "tunnel":
		var s := sec_s[i]
		if s < 12.0:
			f += Vector3.DOWN * 3.5
		elif s > section_len(i) - 12.0:
			f += Vector3.UP * 3.0
	elif kind_at(i) == "river" and i + 6 < pos.size() and kind_at(i + 6) == "tunnel":
		f += Vector3.DOWN * 2.5
	elif kind_at(i) == "lane" and i >= cave_dive:
		f = f * 3.5 + Vector3.DOWN * 3.0
	return f


func is_on_ice(p: Vector3) -> bool:
	var i := sample_near(p)
	if i < 0:
		return false
	var k := kind_at(i)
	return k == "ice" or k == "flume" or (k == "lane" and not _wet_at(i, lateral(i, p)))


# Grip and specials under a player: drag while sliding / while running, boost pads, kicker lips.
func surface(p: Vector3) -> Dictionary:
	var i := sample_near(p)
	var out := {"ice": false, "snow": false, "slide_drag": 0.12, "run_drag": 0.2, "boost": false, "lip": false, "dir": Vector3.FORWARD, "i": i}
	if i < 0:
		return out
	var k := kind_at(i)
	out.dir = Vector3(fwd[i].x, 0.0, fwd[i].z).normalized()
	out.snow = k in ["snow", "bumps", "kicker", "gap"]
	match k:
		"ice", "flume":
			out.ice = true
			out.slide_drag = 0.03
			out.run_drag = 0.06
		"lane":
			out.ice = true
			out.slide_drag = 0.035
			out.run_drag = 0.07
		"bumps":
			out.slide_drag = 0.16
			out.run_drag = 0.25
		"cobble":
			# Stone setts: grippy and slow, so the high street is a steadier run in on foot.
			out.slide_drag = 0.4
			out.run_drag = 0.26
		"kicker":
			var s := sec_s[i]
			var l := section_len(i)
			out.boost = s > 8.0 and s < l - 16.0
			out.lip = s >= l - 4.0
			out.slide_drag = 0.05
	var r := _ramp_at(i, lateral(i, p))
	if not r.is_empty() and r[0] > 0.6 and r[1] > 0.5:
		out.lip = true
	return out


func out_of_bounds(p: Vector3) -> bool:
	var i := sample_near(p)
	if i < 0:
		return true
	return p.y < pos[i].y - 22.0


func spawn_for(p: Player) -> Array:
	var cp: int = p.checkpoint_sample
	if cp == LOUNGE:
		return lounge_spot(randi() % 8)
	if cp <= 0:
		# Start grid: four abreast behind the gate, in slot order.
		var slots: Array = Game.player_configs.map(func(c): return int(c.slot))
		slots.sort()
		var idx := maxi(0, slots.find(p.slot))
		var row := idx / 4
		var col := idx % 4
		var i := maxi(0, start_gate_sample - 2 - row * 2)
		var at := surface_point(i, (col - 1.5) * 3.6) + Vector3.UP * 0.3
		return [at, heading[i]]
	var lat := randf_range(-2.5, 2.5)
	return [surface_point(cp + 1, lat) + Vector3.UP * 0.8, heading[cp + 1]]


func bell_spots() -> Array:
	var out := []
	for si in [3, 7, 10, 16, 21]:
		var i: int = sec_start[si] + 8
		out.append(surface_point(i, width[i] * 0.5 - 2.0))
	return out


func overview_view() -> Array:
	var i := start_gate_sample
	return [pos[i] - fwd[i] * 20.0 + Vector3.UP * 10.0, pos[i] + fwd[i] * 10.0]


# Fish to collect: [position, golden]. Laid along the racing line, with golden ones on risky lines.
func fish_spots() -> Array:
	var out := []
	for si in SECTIONS.size():
		var s: Dictionary = SECTIONS[si]
		var a := sec_start[si]
		var b := sec_start[si + 1] if si + 1 < SECTIONS.size() else pos.size()
		var hw := float(s.w) * 0.5
		match s.kind:
			"snow", "ice", "bumps":
				if si == 0 or si >= FINISH_SECTION:
					continue
				var i := a + 4
				while i < b - 2:
					var lat := sin(dist[i] * 0.045) * hw * 0.55
					out.append([surface_point(i, lat) + Vector3.UP * 0.55, false])
					i += 6
			"kicker":
				# An arc through the air off the lip, golden at the top.
				var lip := b - 1
				var v0 := Vector3(fwd[lip].x, 0, fwd[lip].z).normalized() * BOOST_SPEED + Vector3.UP * BOOST_SPEED * 0.3
				var p0 := surface_point(lip, 0.0) + Vector3.UP * 1.0
				for k in 7:
					var t := 0.18 + k * 0.16
					var pp := p0 + v0 * t + Vector3.DOWN * 10.0 * t * t
					out.append([pp, k == 2 or k == 3])
				var j := a + 5
				while j < b - 16:
					out.append([surface_point(j, 0.0) + Vector3.UP * 0.55, false])
					j += 5
			"river", "tunnel":
				var i := a + 3
				while i < b - 2:
					var lat := sin(dist[i] * 0.06) * hw * 0.5
					var y := water_level(i) - 0.7
					if s.kind == "tunnel":
						y = pos[i].y - TUNNEL_CEIL - 1.4
					out.append([pos[i] + right[i] * lat + Vector3.UP * (y - pos[i].y), s.kind == "tunnel"])
					i += 6 if s.kind == "river" else 5
			"flume":
				var i := a + 6
				var side := 1.0
				while i < b - 4:
					out.append([surface_point(i, side * hw * 0.82) + _ub(i) * 0.8, true])
					out.append([surface_point(i + 2, 0.0) + Vector3.UP * 0.8, false])
					side = -side
					i += 9
			"lane":
				var i := a + 6
				while i < b - 4:
					var lane_lat := -hw + LANE_W * 0.5
					out.append([pos[i] + right[i] * lane_lat + Vector3.UP * (water_level(i) - 0.7 - pos[i].y), true])
					out.append([surface_point(i, hw * 0.3) + Vector3.UP * 0.55, false])
					i += 7
	# Over each jump ramp, an arc of three.
	for r in RAMPS:
		var a: int = sec_start[r[0]] + int((r[1] + RAMP_LEN) / STEP)
		for k in 3:
			var i := a + 1 + k * 2
			out.append([surface_point(i, r[2]) + Vector3.UP * (1.8 + 0.6 * float(k == 1)), k == 1])
	# Big fish all through the secret cave.
	for i in range(cave_mouth + 3, cave_exit, 6):
		out.append([_cp(i, cave_lat(i), (CAVE_CEIL + CAVE_FLOOR) * 0.5), true])
	return out


# --- Geometry -------------------------------------------------------------------------------

func _m(key: String) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	match key:
		"snow":
			m.albedo_color = Color(0.93, 0.95, 1.0)
			m.roughness = 0.9
		"ice":
			m.albedo_color = Color(0.45, 0.75, 0.95)
			m.roughness = 0.05
			m.metallic = 0.35
		"bed":
			m.albedo_color = Color(0.32, 0.4, 0.48)
			m.roughness = 0.8
		"wall":
			m.albedo_color = Color(0.86, 0.9, 0.98)
			m.roughness = 0.9
		"rock":
			m.albedo_color = Color(0.36, 0.36, 0.42)
			m.roughness = 0.95
		"cave":
			m.albedo_color = Color(0.22, 0.38, 0.6)
			m.roughness = 0.15
			m.metallic = 0.3
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"ramp":
			m.albedo_color = Color(0.55, 0.78, 1.0)
			m.roughness = 0.1
			m.metallic = 0.3
		"skirt":
			m.albedo_color = Color(0.8, 0.84, 0.95)
			m.roughness = 1.0
		"water":
			m.albedo_color = Color(0.08, 0.35, 0.55, 0.7)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.05
			m.metallic = 0.3
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"cobble":
			m.albedo_texture = _cobble_texture()
			m.normal_enabled = true
			m.normal_texture = _cobble_normal
			m.normal_scale = 0.8
			m.uv1_scale = Vector3.ONE * 0.5
			m.roughness = 0.42
			m.metallic_specular = 0.6
		"kerb":
			m.albedo_color = Color(0.62, 0.6, 0.58)
			m.roughness = 0.8
		"boost":
			m.albedo_color = Color(1.0, 0.35, 0.02)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.3, 0.0)
			m.emission_energy_multiplier = 0.5
	_mats[key] = m
	return m


func _st(key: String) -> SurfaceTool:
	if not _tools.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[key] = st
	return _tools[key]


# Quad a-b-c-d (a,b on this row, d,c on the next). collide adds it to the trimesh.
func _quad(key: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, collide := true) -> void:
	var st := _st(key)
	for v in [a, b, c, a, c, d]:
		st.add_vertex(v)
	if collide:
		_collision.append_array(PackedVector3Array([a, b, c, a, c, d]))


func _quad_uv(key: String, v: Array, uv: Array) -> void:
	var st := _st(key)
	for k in [0, 1, 2, 0, 2, 3]:
		st.set_uv(uv[k])
		st.add_vertex(v[k])
		_collision.append(v[k])


func _floor_key(i: int, lat: float) -> String:
	if not _ramp_at(i, lat).is_empty() or not _ramp_at(mini(i + 1, pos.size() - 1), lat).is_empty():
		return "ramp"
	var k := kind_at(i)
	match k:
		"ice", "flume": return "ice"
		"river", "tunnel": return "bed"
		"lane": return "bed" if _wet_at(i, lat) else "ice"
		"cobble": return "cobble"
	return "snow"


func _wall_top(i: int, side: float) -> float:
	var hw := width[i] * 0.5
	var top := maxf(floor_off(i, side * hw), 0.0) + WALL_H
	# The outside of a bend gets a taller wall to lean on.
	var turn := float(SECTIONS[sec[i]].turn)
	if turn != 0.0 and signf(turn) == -side and kind_at(i) != "flume":
		top += 1.2 * absf(sin(PI * sec_s[i] / section_len(i)))
	if kind_at(i) == "tunnel":
		top = ceiling(i) + 0.05
	if kind_at(i) == "cobble":
		# A stone kerb up to the pavement; the shop fronts behind it hold everyone in.
		top = KERB_H
	return top


func _sweep() -> void:
	var n := pos.size()
	for i in n - 1:
		var j := i + 1
		if kind_at(i) == "gap" or kind_at(j) == "gap":
			continue
		var hw_i := width[i] * 0.5
		var hw_j := width[j] * 0.5
		# Road surface.
		for k in LAT_SEGS:
			var u0 := lerpf(-1.0, 1.0, float(k) / LAT_SEGS)
			var u1 := lerpf(-1.0, 1.0, float(k + 1) / LAT_SEGS)
			var a := surface_point(i, u0 * hw_i)
			var b := surface_point(i, u1 * hw_i)
			var c := surface_point(j, u1 * hw_j)
			var d := surface_point(j, u0 * hw_j)
			if _cave_hole(i, j, (u0 + u1) * 0.5 * hw_i, (u0 + u1) * 0.5 * hw_j):
				continue
			var fk := _floor_key(i, (u0 + u1) * 0.5 * hw_i)
			if fk == "cobble":
				# Setts laid in courses across the street, so they follow the road round.
				var uv := [Vector2(u0 * hw_i, dist[i]), Vector2(u0 * hw_j, dist[j]), Vector2(u1 * hw_j, dist[j]), Vector2(u1 * hw_i, dist[i])]
				_quad_uv(fk, [a, d, c, b], uv)
			else:
				_quad(fk, a, d, c, b)
		# Walls, wall tops and a steep snowy skirt falling away below the road.
		for side: float in [-1.0, 1.0]:
			var ei := surface_point(i, side * hw_i)
			var ej := surface_point(j, side * hw_j)
			var ti := pos[i] + _rb(i) * side * hw_i + _ub(i) * _wall_top(i, side)
			var tj := pos[j] + _rb(j) * side * hw_j + _ub(j) * _wall_top(j, side)
			var oi := ti + right[i] * side * 1.2
			var oj := tj + right[j] * side * 1.2
			var key := "rock" if kind_at(i) == "tunnel" else "wall"
			if kind_at(i) == "cobble":
				key = "kerb"
			if side < 0.0:
				_quad(key, ei, ti, tj, ej)
				_quad(key, ti, oi, oj, tj)
			else:
				_quad(key, ei, ej, tj, ti)
				_quad(key, ti, tj, oj, oi)
			var bi := oi + right[i] * side * 7.0 + Vector3.DOWN * 26.0
			var bj := oj + right[j] * side * 7.0 + Vector3.DOWN * 26.0
			if side < 0.0:
				_quad("skirt", oi, bi, bj, oj, false)
			else:
				_quad("skirt", oi, oj, bj, bi, false)
		# Tunnel roof, with collision so swimmers stay under the mountain.
		if kind_at(i) == "tunnel":
			var ci := ceiling(i)
			var cj := ceiling(j) if kind_at(j) == "tunnel" else 3.0
			var a := pos[i] + right[i] * -hw_i + Vector3.UP * ci
			var b := pos[i] + right[i] * hw_i + Vector3.UP * ci
			var c := pos[j] + right[j] * hw_j + Vector3.UP * cj
			var d := pos[j] + right[j] * -hw_j + Vector3.UP * cj
			_quad("rock", a, b, c, d)
	_cave()
	# A snow bank across the top of the track (the bottom ends at the winter house).
	for end in [0]:
		var hw := width[end] * 0.5 + 1.5
		var body := StaticBody3D.new()
		body.position = pos[end] + Vector3.UP * 1.5 + fwd[end] * (-1.0 if end == 0 else 1.0)
		body.rotation.y = heading[end]
		var sh := BoxShape3D.new()
		sh.size = Vector3(hw * 2.0, 6.0, 2.0)
		var cs := CollisionShape3D.new()
		cs.shape = sh
		body.add_child(cs)
		ModelBuilder.part(body, ModelBuilder.box(sh.size), Vector3.ZERO, Color(0.9, 0.93, 1.0))
		add_child(body)
	# Under the kicker lips: a cliff face so the gorge reads as a drop.
	for si in SECTIONS.size():
		if SECTIONS[si].kind == "gap":
			var i: int = sec_start[si] - 1
			var hw := width[i] * 0.5
			var a := surface_point(i, -hw)
			var b := surface_point(i, hw)
			_quad("rock", a, b, b + Vector3.DOWN * 30.0, a + Vector3.DOWN * 30.0, false)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(_collision)
	cs.shape = shape
	body.add_child(cs)
	add_child(body)
	for key in _tools:
		var st: SurfaceTool = _tools[key]
		st.generate_normals()
		if key == "cobble":
			st.generate_tangents()
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = _m(key)
		if key == "skirt":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
	_tools.clear()


# Road quads left out: the cave mouth at the end of the water lane, and the exit pool.
func _cave_hole(i: int, j: int, lat_i: float, lat_j: float) -> bool:
	if j == cave_mouth:
		return lat_j < CAVE_LAT_IN + CAVE_HW
	if i >= cave_exit and i < cave_end:
		return absf(lat_i - CAVE_LAT_OUT) < CAVE_HW
	return false


func _cp(i: int, lat: float, y: float) -> Vector3:
	return pos[i] + right[i] * lat + Vector3.UP * y


func _road_y(i: int, lat: float) -> float:
	return surface_point(i, lat).y - pos[i].y


func _cave() -> void:
	var key := "cave"
	for i in range(cave_mouth, cave_end):
		var j := i + 1
		var li := cave_lat(i) - CAVE_HW
		var ri := cave_lat(i) + CAVE_HW
		var lj := cave_lat(j) - CAVE_HW
		var rj := cave_lat(j) + CAVE_HW
		var exit_i := i >= cave_exit
		_quad(key, _cp(i, li, cave_floor(i)), _cp(j, lj, cave_floor(j)), _cp(j, rj, cave_floor(j)), _cp(i, ri, cave_floor(i)))
		var ti_l := _road_y(i, li) if exit_i else CAVE_CEIL
		var ti_r := _road_y(i, ri) if exit_i else CAVE_CEIL
		var tj_l := _road_y(j, lj) if exit_i else CAVE_CEIL
		var tj_r := _road_y(j, rj) if exit_i else CAVE_CEIL
		_quad(key, _cp(i, li, cave_floor(i)), _cp(i, li, ti_l), _cp(j, lj, tj_l), _cp(j, lj, cave_floor(j)))
		_quad(key, _cp(i, ri, cave_floor(i)), _cp(j, rj, cave_floor(j)), _cp(j, rj, tj_r), _cp(i, ri, ti_r))
		if not exit_i:
			_quad(key, _cp(i, li, CAVE_CEIL), _cp(i, ri, CAVE_CEIL), _cp(j, rj, CAVE_CEIL), _cp(j, lj, CAVE_CEIL))
	# Back wall of the exit pool, above the cave roof, and the far end of the pool.
	for e in [cave_exit, cave_end]:
		var l := cave_lat(e) - CAVE_HW
		var r := cave_lat(e) + CAVE_HW
		var bottom := CAVE_CEIL if e == cave_exit else cave_floor(e)
		_quad(key, _cp(e, l, bottom), _cp(e, r, bottom), _cp(e, r, _road_y(e, r)), _cp(e, l, _road_y(e, l)))
	# Headwall over the cave mouth, from the roof up to the road and the wall top beside it.
	var m := cave_mouth
	var hw := width[m] * 0.5
	var lo := cave_lat(m) - CAVE_HW
	var seg := 2.0 * hw / LAT_SEGS
	var hi := -hw
	while hi + seg * 0.5 < CAVE_LAT_IN + CAVE_HW:
		hi += seg
	_quad(key, _cp(m, lo, CAVE_CEIL), _cp(m, hi, CAVE_CEIL), _cp(m, hi, _road_y(m, hi)), _cp(m, lo, _road_y(m, -hw)))
	_quad("wall", _cp(m, lo, _road_y(m, -hw)), _cp(m, -hw, _road_y(m, -hw)), _cp(m, -hw, _wall_top(m, -1.0) - 0.2), _cp(m, lo, _wall_top(m, -1.0) - 0.2))
	# Glowing ice crystals and coloured lights all the way through.
	var crystal := PrismMesh.new()
	crystal.size = Vector3(0.35, 1.1, 0.35)
	var mats := [ModelBuilder.mat(Color(0.3, 0.95, 1.0), 3.0, 0.1), ModelBuilder.mat(Color(0.75, 0.45, 1.0), 3.0, 0.1)]
	var rng := RandomNumberGenerator.new()
	rng.seed = 314
	var k := 0
	for i in range(cave_mouth + 1, cave_exit, 4):
		var col: Color = mats[k % 2].albedo_color
		var l := OmniLight3D.new()
		l.light_color = col
		l.light_energy = 2.2
		l.omni_range = 8.0
		l.position = _cp(i, cave_lat(i), (CAVE_CEIL + CAVE_FLOOR) * 0.5 + 0.6)
		add_child(l)
		for c in 3:
			var mi := MeshInstance3D.new()
			mi.mesh = crystal
			mi.material_override = mats[(k + c) % 2]
			var side := -1.0 if c == 0 else 1.0
			var at := _cp(i + c, cave_lat(i + c) + side * rng.randf_range(0.6, 1.5), CAVE_CEIL - 0.45)
			mi.position = at
			mi.rotation = Vector3(PI + rng.randf_range(-0.3, 0.3), rng.randf() * TAU, 0)
			mi.scale = Vector3.ONE * rng.randf_range(0.7, 1.4)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
		k += 1
	# Icicles hanging over the mouth so it's spotted from the lane.
	for c in 6:
		var mi := MeshInstance3D.new()
		mi.mesh = crystal
		mi.material_override = mats[c % 2]
		mi.position = _cp(m, lerpf(lo + 0.3, hi - 0.3, c / 5.0), _road_y(m, -hw) - 0.4) - fwd[m] * 0.3
		mi.rotation = Vector3(PI, 0, 0)
		mi.scale = Vector3(1.0, 1.6, 1.0)
		add_child(mi)
	# A glow at the mouth so it's spotted from the lane, and one in the exit pool.
	for at in [_cp(cave_mouth - 2, CAVE_LAT_IN, -1.5), _cp(cave_exit + 2, CAVE_LAT_OUT, -1.5)]:
		var g := OmniLight3D.new()
		g.light_color = Color(0.4, 0.95, 1.0)
		g.light_energy = 3.0
		g.omni_range = 9.0
		g.position = at
		add_child(g)


func _water() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in pos.size() - 1:
		var j := i + 1
		var k := kind_at(i)
		if k != "river" and k != "lane":
			continue
		if kind_at(j) == "tunnel" and k == "river":
			continue
		var hw_i := width[i] * 0.5
		var hw_j := width[j] * 0.5
		var l0i := -hw_i
		var l1i := hw_i
		var l0j := -hw_j
		var l1j := hw_j
		if k == "lane":
			l1i = -hw_i + LANE_W - 0.2
			l1j = -hw_j + LANE_W - 0.2
		var wi := water_level(i)
		var wj := water_level(j) if water_level(j) > -INF else wi
		var a := Vector3(pos[i].x, wi, pos[i].z) + right[i] * l0i
		var b := Vector3(pos[i].x, wi, pos[i].z) + right[i] * l1i
		var c := Vector3(pos[j].x, wj, pos[j].z) + right[j] * l1j
		var d := Vector3(pos[j].x, wj, pos[j].z) + right[j] * l0j
		for v in [a, d, c, a, c, b]:
			st.add_vertex(v)
	# The exit pool at the top of the ski jump.
	for i in range(cave_exit, cave_end):
		var j := i + 1
		var y := -WATER_BELOW
		var a := _cp(i, cave_lat(i) - CAVE_HW, y)
		var b := _cp(i, cave_lat(i) + CAVE_HW, y)
		var c := _cp(j, cave_lat(j) + CAVE_HW, y)
		var d := _cp(j, cave_lat(j) - CAVE_HW, y)
		for v in [a, d, c, a, c, b]:
			st.add_vertex(v)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _m("water")
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


# Rock faces where the river dives into the mountain and where it comes out.
func _portals() -> void:
	for si in SECTIONS.size():
		if SECTIONS[si].kind != "tunnel":
			continue
		var a: int = sec_start[si]
		var b: int = sec_start[si + 1] - 1
		for i in [a + 4, b - 4]:
			var hw := width[i] * 0.5 + 1.3
			var c := pos[i] + Vector3.UP * (ceiling(i) + 7.5)
			var body := StaticBody3D.new()
			body.position = c
			body.rotation.y = heading[i]
			var sh := BoxShape3D.new()
			sh.size = Vector3(hw * 2.0 + 6.0, 15.0, 2.0)
			var cs := CollisionShape3D.new()
			cs.shape = sh
			body.add_child(cs)
			ModelBuilder.part(body, ModelBuilder.box(sh.size), Vector3.ZERO, Color(0.36, 0.36, 0.42))
			add_child(body)


func _boost_arrows() -> void:
	var mesh := PrismMesh.new()
	mesh.size = Vector3(2.4, 1.6, 0.14)
	for si in SECTIONS.size():
		if SECTIONS[si].kind != "kicker":
			continue
		var a: int = sec_start[si]
		var l := float(SECTIONS[si].len)
		var i := a + 5
		while sec_s[i] < l - 16.0:
			for lat in [-3.5, 0.0, 3.5]:
				var mi := MeshInstance3D.new()
				mi.mesh = mesh
				mi.material_override = _m("boost")
				add_child(mi)
				var p := surface_point(i, lat) + _ub(i) * 0.05
				mi.global_transform = Transform3D(Basis.looking_at(-_ub(i), fwd[i]), p)
			i += 3


func _gates() -> void:
	_arch(start_gate_sample, "START", Color(0.2, 0.8, 0.3))
	_arch(finish_sample, "FINISH", Color(0.95, 0.15, 0.15))


func _arch(i: int, text: String, col: Color) -> void:
	var hw := width[i] * 0.5 + 0.6
	var root := Node3D.new()
	root.position = surface_point(i, 0.0)
	root.rotation.y = heading[i]
	add_child(root)
	for x in [-hw, hw]:
		ModelBuilder.part(root, ModelBuilder.cyl(0.35, 7.0), Vector3(x, 3.5, 0), Color(0.95, 0.95, 1.0))
		for k in 6:
			ModelBuilder.part(root, ModelBuilder.cyl(0.37, 0.4), Vector3(x, 0.6 + k * 1.1, 0), col)
	ModelBuilder.part(root, ModelBuilder.box(Vector3(hw * 2.0 + 1.0, 1.6, 0.4)), Vector3(0, 7.3, 0), col, Vector3.ZERO, Vector3.ONE, 0.6)
	var label := Label3D.new()
	label.text = text
	label.font_size = 160
	label.pixel_size = 0.01
	label.outline_size = 24
	label.position = Vector3(0, 7.3, 0.25)
	root.add_child(label)
	var back := label.duplicate()
	back.position.z = -0.25
	back.rotation.y = PI
	root.add_child(back)
	var l := OmniLight3D.new()
	l.light_color = col.lightened(0.3)
	l.light_energy = 2.0
	l.omni_range = 16.0
	l.position = Vector3(0, 6.0, 0)
	root.add_child(l)


# --- Look and feel --------------------------------------------------------------------------

func _environment() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	# Alpine dusk: deep blue overhead, a pink and orange glow on the horizon.
	sm.sky_top_color = Color(0.12, 0.22, 0.5)
	sm.sky_horizon_color = Color(0.98, 0.62, 0.45)
	sm.sky_curve = 0.12
	sm.ground_bottom_color = Color(0.12, 0.13, 0.2)
	sm.ground_horizon_color = Color(0.6, 0.5, 0.6)
	sm.sun_angle_max = 20.0
	sky.sky_material = sm
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.55, 0.78)
	env.ambient_light_energy = 0.65
	env.fog_enabled = true
	env.fog_light_color = Color(0.62, 0.6, 0.78)
	env.fog_density = 0.0022
	env.fog_sky_affect = 0.25
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.75, 0.55)
	sun.light_energy = 0.9
	sun.rotation_degrees = Vector3(-18, -40, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70.0
	add_child(sun)


func _scenery() -> void:
	var t0 := Time.get_ticks_msec()
	_terrain()
	_forest()
	print_verbose("Penguin Run landscape built in %d ms" % (Time.get_ticks_msec() - t0))
	_peaks()
	_lamps()
	_village()


# --- Landscape --------------------------------------------------------------------------------
# A heightfield mountainside the track is cut into: it sits just under the road next to the
# track, rises into slopes and ridges away from it, drops into the gorges under the jumps and
# heaps up over the water tunnel. Pine forest, rocks and snow cover it.

const TERRAIN_STEP := 10.0
const TERRAIN_MARGIN := 170.0

var _t_origin := Vector2.ZERO
var _t_size := Vector2i.ZERO
var _t_h := PackedFloat32Array()
var _t_d := PackedFloat32Array()


func _terrain_offset(i: int) -> float:
	var k := kind_at(i)
	if k == "gap":
		return -34.0
	if k == "tunnel":
		var s := sec_s[i]
		var l := section_len(i)
		return 16.0 * smoothstep(4.0, 14.0, s) * smoothstep(0.0, 10.0, l - s)
	return 0.0


func _terrain() -> void:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for p in pos:
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.z))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.z))
	lo -= Vector2.ONE * TERRAIN_MARGIN
	hi += Vector2.ONE * TERRAIN_MARGIN
	_t_origin = lo
	_t_size = Vector2i(ceili((hi.x - lo.x) / TERRAIN_STEP) + 1, ceili((hi.y - lo.y) / TERRAIN_STEP) + 1)
	var noise := FastNoiseLite.new()
	noise.seed = 4242
	noise.frequency = 0.008
	noise.fractal_octaves = 4
	var ridge := FastNoiseLite.new()
	ridge.seed = 77
	ridge.frequency = 0.003
	# Coarse copy of the centre line for blending heights.
	var cs: Array[int] = []
	for i in range(0, pos.size(), 4):
		cs.append(i)
	_t_h.resize(_t_size.x * _t_size.y)
	_t_d.resize(_t_size.x * _t_size.y)
	var end_p := pos[pos.size() - 1]
	var end_f := Vector3(fwd[pos.size() - 1].x, 0.0, fwd[pos.size() - 1].z).normalized()
	var end_r := Vector3(right[pos.size() - 1].x, 0.0, right[pos.size() - 1].z).normalized()
	for gz in _t_size.y:
		for gx in _t_size.x:
			var x := lo.x + gx * TERRAIN_STEP
			var z := lo.y + gz * TERRAIN_STEP
			var dmin := INF
			var near := 0
			var wsum := 0.0
			var hsum := 0.0
			for i in cs:
				var dx := pos[i].x - x
				var dz := pos[i].z - z
				var d2 := dx * dx + dz * dz
				if d2 < dmin:
					dmin = d2
					near = i
				var w := 1.0 / (d2 + 400.0)
				w *= w
				wsum += w
				hsum += w * (pos[i].y + _terrain_offset(i))
			# Refine the nearest sample on the fine line.
			for j in range(maxi(0, near - 4), mini(pos.size(), near + 5)):
				var dx := pos[j].x - x
				var dz := pos[j].z - z
				var d2 := dx * dx + dz * dz
				if d2 < dmin:
					dmin = d2
					near = j
			var d := sqrt(dmin)
			var edge := width[near] * 0.5 + 2.0
			var base := hsum / wsum
			var away := maxf(0.0, d - edge)
			var rise := away * 0.42 + absf(ridge.get_noise_2d(x, z)) * minf(away, 120.0) * 0.9
			var h := base - 2.5 + rise + noise.get_noise_2d(x, z) * 16.0 * clampf(away / 50.0, 0.0, 1.0)
			# Never poke through the road or the tunnel.
			var road := pos[near].y + _terrain_offset(near)
			if kind_at(near) == "tunnel":
				road = pos[near].y - TUNNEL_FLOOR
			if d < edge + 4.0:
				if kind_at(near) == "tunnel" and d < edge:
					h = maxf(h, pos[near].y + _terrain_offset(near))
				else:
					h = minf(h, road - 2.0)
			# Keep the ground (and the trees) out of the winter house past the end of the square.
			var hl := Vector3(x, 0.0, z) - Vector3(end_p.x, 0.0, end_p.z)
			var along := hl.dot(end_f)
			var across := absf(hl.dot(end_r))
			var in_house := along > -2.0 and along < HOUSE_D + 12.0 and across < HOUSE_HW + 12.0
			if in_house:
				h = minf(h, end_p.y - 1.5)
			_t_h[gz * _t_size.x + gx] = h
			_t_d[gz * _t_size.x + gx] = -1.0 if in_house else d - edge
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var snow := Color(0.92, 0.94, 1.0)
	var rock := Color(0.42, 0.42, 0.48)
	var forest := Color(0.78, 0.84, 0.88)
	for gz in _t_size.y - 1:
		for gx in _t_size.x - 1:
			var q: Array[Vector3] = [_tv(gx, gz), _tv(gx + 1, gz), _tv(gx + 1, gz + 1), _tv(gx, gz + 1)]
			var n := (q[2] - q[0]).cross(q[1] - q[3]).normalized()
			if n.y < 0.0:
				n = -n
			var c := snow
			if n.y < 0.72:
				c = rock
			elif n.y < 0.86:
				c = snow.lerp(rock, 0.45)
			elif _t_d[gz * _t_size.x + gx] > 20.0 and n.y > 0.95:
				c = forest
			for k in [0, 1, 2, 0, 2, 3]:
				st.set_color(c)
				st.add_vertex(q[k])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 0.95
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _tv(gx: int, gz: int) -> Vector3:
	return Vector3(_t_origin.x + gx * TERRAIN_STEP, _t_h[gz * _t_size.x + gx], _t_origin.y + gz * TERRAIN_STEP)


# Terrain height and distance from the road edge at any point, from the grid.
func terrain_at(x: float, z: float) -> Vector2:
	var fx := clampf((x - _t_origin.x) / TERRAIN_STEP, 0.0, _t_size.x - 1.001)
	var fz := clampf((z - _t_origin.y) / TERRAIN_STEP, 0.0, _t_size.y - 1.001)
	var gx := int(fx)
	var gz := int(fz)
	var tx := fx - gx
	var tz := fz - gz
	var k := gz * _t_size.x + gx
	var h := lerpf(lerpf(_t_h[k], _t_h[k + 1], tx), lerpf(_t_h[k + _t_size.x], _t_h[k + _t_size.x + 1], tx), tz)
	var d := lerpf(lerpf(_t_d[k], _t_d[k + 1], tx), lerpf(_t_d[k + _t_size.x], _t_d[k + _t_size.x + 1], tx), tz)
	return Vector2(h, d)


func _forest() -> void:
	var trunk := ModelBuilder.cyl(0.25, 1.2)
	trunk.radial_segments = 6
	var low := ModelBuilder.cyl(1.6, 2.6, 0.0)
	low.radial_segments = 8
	var mid := ModelBuilder.cyl(1.15, 2.2, 0.0)
	mid.radial_segments = 8
	var cap := ModelBuilder.cyl(0.65, 1.0, 0.0)
	cap.radial_segments = 8
	var boulder := ModelBuilder.sphere(1.0)
	boulder.radial_segments = 7
	boulder.rings = 4
	var parts := [[trunk, Color(0.3, 0.18, 0.08), 0.6], [low, Color(0.05, 0.27, 0.12), 2.2], [mid, Color(0.07, 0.33, 0.15), 3.6], [cap, Color(0.95, 0.96, 1.0), 4.6]]
	var rng := RandomNumberGenerator.new()
	rng.seed = 7071
	var trees: Array[Transform3D] = []
	var rocks: Array[Transform3D] = []
	var clump := FastNoiseLite.new()
	clump.seed = 99
	clump.frequency = 0.02
	var tries := 0
	var area := Vector2(_t_size.x - 1, _t_size.y - 1) * TERRAIN_STEP
	while trees.size() < 2600 and tries < 30000:
		tries += 1
		var x := _t_origin.x + rng.randf() * area.x
		var z := _t_origin.y + rng.randf() * area.y
		var td := terrain_at(x, z)
		if td.y < 2.5:
			continue
		# Thicker woods near the road, clumps and clearings further out, bare high slopes.
		var density := 0.75 if td.y < 30.0 else 0.35
		density += clump.get_noise_2d(x, z) * 0.6
		var i := sample_near(Vector3(x, td.x, z))
		if i >= 0 and kind_at(i) == "cobble" and td.y < 28.0:
			continue
		if i >= 0 and td.x > pos[i].y + 35.0:
			density *= 0.3
		if rng.randf() > density:
			if rng.randf() < 0.04:
				var r := rng.randf_range(0.8, 2.6)
				rocks.append(Transform3D(Basis.from_euler(Vector3(rng.randf(), rng.randf() * TAU, 0)).scaled(Vector3(r * 1.3, r * 0.8, r)), Vector3(x, td.x + r * 0.2, z)))
			continue
		var sc := rng.randf_range(0.9, 2.3)
		trees.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * sc), Vector3(x, td.x - 0.3, z)))
	# A line of trees just off the road edge on both sides, so the pass feels cut through the woods.
	var i2 := 4
	while i2 < pos.size() - 2:
		if kind_at(i2) != "gap" and kind_at(i2) != "tunnel" and kind_at(i2) != "cobble":
			for side: float in [-1.0, 1.0]:
				if rng.randf() < 0.7:
					var out := width[i2] * 0.5 + rng.randf_range(3.5, 9.0)
					var p := pos[i2] + right[i2] * side * out
					var td := terrain_at(p.x, p.z)
					if td.y > 1.5:
						trees.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(1.0, 1.9)), Vector3(p.x, td.x - 0.3, p.z)))
		i2 += 2
	for part in parts:
		_multimesh(part[0], ModelBuilder.mat(part[1]), trees, Transform3D(Basis(), Vector3(0, part[2], 0)))
	_multimesh(boulder, ModelBuilder.mat(Color(0.45, 0.45, 0.5), 0.0, 0.95), rocks, Transform3D())


func _multimesh(mesh: Mesh, mat: Material, xforms: Array[Transform3D], local: Transform3D) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for k in xforms.size():
		mm.set_instance_transform(k, xforms[k] * local)
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func _peaks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1999
	var centre := (pos[0] + pos[pos.size() - 1]) * 0.5
	for k in 18:
		var a := k * TAU / 18.0 + rng.randf_range(-0.1, 0.1)
		var r := rng.randf_range(820.0, 1000.0)
		var h := rng.randf_range(300.0, 480.0)
		var base := centre + Vector3(cos(a) * r, -160.0, sin(a) * r)
		var rock := MeshInstance3D.new()
		rock.mesh = ModelBuilder.cyl(rng.randf_range(200.0, 300.0), h, 0.0)
		(rock.mesh as CylinderMesh).radial_segments = 7
		rock.position = base + Vector3.UP * h * 0.5
		rock.material_override = _m("rock")
		rock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(rock)
		var snowcap := MeshInstance3D.new()
		var cr: float = (rock.mesh as CylinderMesh).bottom_radius * 0.38
		snowcap.mesh = ModelBuilder.cyl(cr, h * 0.38, 0.0)
		snowcap.position = base + Vector3.UP * (h - h * 0.19)
		snowcap.material_override = _m("snow")
		snowcap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(snowcap)


# Street lamps and reflector posts on the hairpins, mountain-pass style.
func _lamps() -> void:
	var post := ModelBuilder.cyl(0.12, 4.5)
	var bulb := ModelBuilder.sphere(0.35)
	for si in SECTIONS.size():
		var s: Dictionary = SECTIONS[si]
		if not String(s.name).begins_with("Hairpin") and s.name != "Lamp straight":
			continue
		var a: int = sec_start[si]
		var b: int = sec_start[si + 1]
		var turn := float(s.turn)
		var side := -signf(turn) if turn != 0.0 else 1.0
		var i := a + 3
		while i < b:
			var base := pos[i] + _rb(i) * side * (width[i] * 0.5 + 0.6) + _ub(i) * _wall_top(i, side)
			var root := Node3D.new()
			root.position = base
			add_child(root)
			var p := MeshInstance3D.new()
			p.mesh = post
			p.position.y = 2.25
			p.material_override = ModelBuilder.mat(Color(0.25, 0.25, 0.3))
			root.add_child(p)
			var bl := MeshInstance3D.new()
			bl.mesh = bulb
			bl.position = Vector3(0, 4.6, 0) - right[i] * side * 0.6
			bl.material_override = ModelBuilder.mat(Color(1.0, 0.8, 0.45), 4.0)
			root.add_child(bl)
			var l := OmniLight3D.new()
			l.light_color = Color(1.0, 0.78, 0.45)
			l.light_energy = 1.6
			l.omni_range = 14.0
			l.position = bl.position
			root.add_child(l)
			i += 11


# --- The village: a cobbled high street sloping down to a town square -------------------------
# Terraced shops and houses close in on both sides, lamps on the pavements, strings of lights
# across the street and a big clock hanging out over the road just before the finish.

var _cobble_normal: Texture2D


# Granite setts in staggered courses, 256 px for 2 m of road. Height doubles as a normal map.
func _cobble_texture() -> Texture2D:
	const N := 256
	const ROW := 32
	const GAP := 3
	var rng := RandomNumberGenerator.new()
	rng.seed = 1257
	var img := Image.create(N, N, false, Image.FORMAT_RGB8)
	var bump := Image.create(N, N, false, Image.FORMAT_RGBA8)
	for r in N / ROW:
		var count := 5
		var edges: Array[int] = [0]
		for k in count - 1:
			edges.append(int(N * (k + 1) / float(count)) + rng.randi_range(-7, 7))
		edges.append(N)
		var shift := rng.randi_range(0, N - 1)
		var tones: Array[Color] = []
		for k in count:
			var v := rng.randf_range(0.36, 0.56)
			tones.append(Color(v * rng.randf_range(0.97, 1.06), v * 0.98, v * rng.randf_range(0.93, 1.0)))
		for y in ROW:
			for x in N:
				var k := 0
				while edges[k + 1] <= x:
					k += 1
				var dx := mini(x - edges[k], edges[k + 1] - 1 - x)
				var dy := mini(y, ROW - 1 - y)
				var d := mini(dx, dy)
				var px := (x + shift) % N
				var py := r * ROW + y
				if d < GAP:
					img.set_pixel(px, py, Color(0.16, 0.15, 0.14))
					bump.set_pixel(px, py, Color(0, 0, 0))
					continue
				var dome := smoothstep(float(GAP), float(GAP + 7), float(d))
				var speck := rng.randf_range(-0.05, 0.05)
				var c := tones[k] * (0.72 + 0.28 * dome) + Color(speck, speck, speck)
				img.set_pixel(px, py, c)
				var h := 0.35 + 0.65 * dome
				bump.set_pixel(px, py, Color(h, h, h))
	bump.bump_map_to_normal_map(6.0)
	bump.generate_mipmaps()
	_cobble_normal = ImageTexture.create_from_image(bump)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


const HOUSE_COLORS := [
	Color(0.58, 0.24, 0.17), Color(0.93, 0.88, 0.75), Color(0.5, 0.2, 0.14), Color(0.94, 0.94, 0.92),
	Color(0.66, 0.75, 0.82), Color(0.62, 0.7, 0.6), Color(0.94, 0.94, 0.92), Color(0.86, 0.72, 0.55),
]
const AWNINGS := [Color(0.1, 0.3, 0.18), Color(0.45, 0.08, 0.12), Color(0.1, 0.14, 0.32), Color(0.75, 0.55, 0.1)]


func _village() -> void:
	var a: int = sec_start[FINISH_SECTION]
	var rng := RandomNumberGenerator.new()
	rng.seed = 1883
	var lit: Array[Transform3D] = []
	var dark: Array[Transform3D] = []
	var timber: Array[Transform3D] = []
	for side: float in [-1.0, 1.0]:
		var i := a - 1
		while i < pos.size() - 1:
			var w := rng.randf_range(6.0, 9.0)
			var span := int(round(w / STEP))
			var c := mini(i + span / 2, pos.size() - 1)
			_shop(c, side, w, rng, lit, dark, timber)
			i += span
	var unit := ModelBuilder.box(Vector3.ONE)
	_multimesh(unit, ModelBuilder.mat(Color(1.0, 0.72, 0.38), 0.9), lit, Transform3D())
	_multimesh(unit, ModelBuilder.mat(Color(0.12, 0.14, 0.2), 0.0, 0.2), dark, Transform3D())
	_multimesh(unit, ModelBuilder.mat(Color(0.14, 0.1, 0.08)), timber, Transform3D())
	_street_lamps(a)
	_light_strings(a)
	_street_clock(a + 4)
	_winter_house()


# One terraced building: a shop on the ground floor, two floors of windows, a snowy roof.
func _shop(i: int, side: float, w: float, rng: RandomNumberGenerator, lit: Array[Transform3D], dark: Array[Transform3D], timber: Array[Transform3D]) -> void:
	const DEPTH := 9.0
	var floors := rng.randi_range(2, 3)
	var h := 3.4 + floors * 2.8
	var root := StaticBody3D.new()
	root.position = pos[i] + right[i] * side * (width[i] * 0.5 + 1.2 + DEPTH * 0.5)
	root.rotation.y = heading[i]
	add_child(root)
	var col: Color = HOUSE_COLORS[rng.randi() % HOUSE_COLORS.size()]
	var tudor := col.r > 0.9 and col.b > 0.9 and rng.randf() < 0.6
	var size := Vector3(DEPTH, h + 5.0, w)
	ModelBuilder.part(root, ModelBuilder.box(size), Vector3(0, h * 0.5 - 2.5, 0), col)
	var shape := BoxShape3D.new()
	shape.size = size
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = Vector3(0, h * 0.5 - 2.5, 0)
	root.add_child(cs)
	# Roof: ridge along the street, or now and then a gable facing it.
	var roof := MeshInstance3D.new()
	var pm := PrismMesh.new()
	var rh := rng.randf_range(2.6, 3.8)
	if rng.randf() < 0.35:
		pm.size = Vector3(w + 0.3, rh, DEPTH + 0.6)
		roof.rotation.y = PI * 0.5
	else:
		pm.size = Vector3(DEPTH + 0.8, rh, w + 0.3)
	roof.mesh = pm
	roof.position = Vector3(0, h + rh * 0.5, 0)
	roof.material_override = _m("snow")
	root.add_child(roof)
	ModelBuilder.part(root, ModelBuilder.box(Vector3(0.9, 2.0, 0.9)), Vector3(side * 1.5, h + rh * 0.7, w * 0.25), Color(0.45, 0.22, 0.16))
	var fx := -side * (DEPTH * 0.5 + 0.06)
	var xf := root.transform
	# Shop window and awning.
	var sw := w - 2.6
	lit.append(xf * Transform3D(Basis().scaled(Vector3(0.1, 2.1, sw)), Vector3(fx, 1.6, -0.4)))
	var door := Transform3D(Basis().scaled(Vector3(0.12, 2.3, 1.0)), Vector3(fx, 1.15, w * 0.5 - 0.9))
	dark.append(xf * door)
	var awn := MeshInstance3D.new()
	awn.mesh = ModelBuilder.box(Vector3(1.4, 0.12, w - 0.6))
	awn.position = Vector3(fx - side * 0.6, 3.1, 0)
	awn.rotation.z = side * 0.3
	awn.material_override = ModelBuilder.mat(AWNINGS[rng.randi() % AWNINGS.size()])
	root.add_child(awn)
	# Upper floors.
	var cols := maxi(2, int(w / 2.4))
	for f in floors:
		var y := 4.9 + f * 2.8
		for k in cols:
			var z := lerpf(-w * 0.5, w * 0.5, (k + 0.5) / cols)
			var t := Transform3D(Basis().scaled(Vector3(0.1, 1.5, 1.1)), Vector3(fx, y, z))
			(lit if rng.randf() < 0.55 else dark).append(xf * t)
	if tudor:
		var fx2 := fx - side * 0.02
		for k in int(w / 1.3) + 1:
			var z := -w * 0.5 + k * 1.3
			timber.append(xf * Transform3D(Basis().scaled(Vector3(0.12, h - 3.6, 0.22)), Vector3(fx2, 3.6 + (h - 3.6) * 0.5, z)))
		for y in [3.6, h - 0.1]:
			timber.append(xf * Transform3D(Basis().scaled(Vector3(0.12, 0.25, w)), Vector3(fx2, y, 0)))


func _street_lamps(a: int) -> void:
	var post := ModelBuilder.cyl(0.1, 4.2)
	var lantern := ModelBuilder.box(Vector3(0.55, 0.7, 0.55))
	var cap := ModelBuilder.cyl(0.05, 0.35, 0.42)
	var black := ModelBuilder.mat(Color(0.06, 0.06, 0.07))
	var glow := ModelBuilder.mat(Color(1.0, 0.82, 0.5), 3.5)
	var side := 1.0
	var i := a + 2
	while i < pos.size() - 2:
		var root := Node3D.new()
		root.position = pos[i] + right[i] * side * (width[i] * 0.5 + 0.6) + Vector3.UP * KERB_H
		add_child(root)
		for m: Array in [[post, black, 2.1], [lantern, glow, 4.5], [cap, black, 5.0]]:
			var mi := MeshInstance3D.new()
			mi.mesh = m[0]
			mi.material_override = m[1]
			mi.position.y = m[2]
			root.add_child(mi)
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.78, 0.45)
		l.light_energy = 1.5
		l.omni_range = 13.0
		l.position.y = 4.4
		root.add_child(l)
		side = -side
		i += 6


# Strings of coloured bulbs zigzagging across the street.
func _light_strings(a: int) -> void:
	var bulb := ModelBuilder.sphere(0.13)
	bulb.radial_segments = 6
	bulb.rings = 3
	var cols := [Color(1.0, 0.2, 0.15), Color(0.2, 0.9, 0.3), Color(1.0, 0.8, 0.2), Color(0.3, 0.5, 1.0)]
	var sets := [[], [], [], []]
	var n := 0
	var i := a + 3
	while i + 5 < pos.size():
		var j := i + 5
		var hw := width[i] * 0.5 + 1.2
		var p0 := pos[i] + right[i] * -hw + Vector3.UP * 7.0
		var p1 := pos[j] + right[j] * hw + Vector3.UP * 7.0
		for k in 18:
			var t := (k + 0.5) / 18.0
			var p := p0.lerp(p1, t) + Vector3.DOWN * sin(PI * t) * 1.2
			sets[n % 4].append(Transform3D(Basis(), p))
			n += 1
		i += 7
	for c in 4:
		var xf: Array[Transform3D] = []
		xf.assign(sets[c])
		_multimesh(bulb, ModelBuilder.mat(cols[c], 3.0), xf, Transform3D())


# A big clock on an iron bracket, hung out over the high street from the left-hand shops.
func _street_clock(i: int) -> void:
	var hw := width[i] * 0.5 + 1.2
	var root := Node3D.new()
	root.position = pos[i] + right[i] * -hw + Vector3.UP * 7.6
	root.rotation.y = heading[i]
	add_child(root)
	var gold := Color(0.85, 0.65, 0.2)
	ModelBuilder.part(root, ModelBuilder.box(Vector3(5.2, 0.3, 0.3)), Vector3(2.6, 0, 0), Color(0.08, 0.08, 0.08))
	ModelBuilder.part(root, ModelBuilder.box(Vector3(3.0, 0.15, 0.15)), Vector3(1.2, -1.0, 0), Color(0.08, 0.08, 0.08), Vector3(0, 0, 35))
	var cx := 4.6
	ModelBuilder.part(root, ModelBuilder.cyl(1.25, 0.5), Vector3(cx, -1.6, 0), Color(0.08, 0.08, 0.1), Vector3(90, 0, 0))
	ModelBuilder.part(root, ModelBuilder.cyl(1.32, 0.42), Vector3(cx, -1.6, 0), gold, Vector3(90, 0, 0), Vector3.ONE, 0.4)
	ModelBuilder.part(root, ModelBuilder.box(Vector3(0.5, 0.6, 0.5)), Vector3(cx, 0.1, 0), gold, Vector3.ZERO, Vector3.ONE, 0.4)
	ModelBuilder.part(root, ModelBuilder.sphere(0.3), Vector3(cx, 0.6, 0), gold, Vector3.ZERO, Vector3.ONE, 0.6)
	for face: float in [-1.0, 1.0]:
		var z := face * 0.27
		ModelBuilder.part(root, ModelBuilder.cyl(1.05, 0.04), Vector3(cx, -1.6, z), Color(0.96, 0.94, 0.86), Vector3(90, 0, 0), Vector3.ONE, 0.8)
		for k in 12:
			var ang := TAU * k / 12.0
			ModelBuilder.part(root, ModelBuilder.box(Vector3(0.08, 0.2, 0.03)), Vector3(cx + sin(ang) * 0.88, -1.6 + cos(ang) * 0.88, z * 1.08), Color(0.05, 0.05, 0.05), Vector3(0, 0, -rad_to_deg(ang)))
		# Ten to midnight.
		ModelBuilder.part(root, ModelBuilder.box(Vector3(0.07, 0.6, 0.03)), Vector3(cx, -1.3, z * 1.12), Color(0.05, 0.05, 0.05))
		ModelBuilder.part(root, ModelBuilder.box(Vector3(0.05, 0.85, 0.03)), Vector3(cx - 0.37, -1.39, z * 1.14), Color(0.05, 0.05, 0.05), Vector3(0, 0, 60.0 * face))
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.85, 0.55)
	l.light_energy = 1.2
	l.omni_range = 8.0
	l.position = Vector3(cx, -3.2, 0)
	root.add_child(l)


# The winter house: a two-storey glass house closing off the town square, where everyone warms
# up after the race. A wood fire and chimney, café tables with tea and hot chocolate, a big
# Christmas tree with presents, and a board hung from the gallery with both leaderboards.
# Local frame: -Z goes away from the square, +X is to the right.

const HOUSE_HW := 12.0
const HOUSE_D := 22.0
const STOREY := 5.0
const GALLERY_Z := -11.0

var _house: Node3D
var _board_order: Label3D
var _board_fish: Label3D


func _hx(local: Vector3) -> Vector3:
	return _house.transform * local


func lounge_spot(k: int) -> Array:
	var col := k % 4
	var row := k / 4
	return [_hx(Vector3(-2.0 + col * 1.5, 0.6, -2.0 - row * 2.2)), heading[pos.size() - 1]]


func set_board(order: String, fish_lines: String) -> void:
	if _board_order:
		_board_order.text = order
		_board_fish.text = fish_lines


func _glass() -> StandardMaterial3D:
	if not _mats.has("glass"):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.75, 0.9, 1.0, 0.16)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.roughness = 0.05
		m.metallic = 0.3
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats["glass"] = m
	return _mats["glass"]


# A box in the house frame; solid ones get collision.
func _hbox(size: Vector3, at: Vector3, col: Variant, solid := true, rot := Vector3.ZERO, glow := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = ModelBuilder.box(size)
	mi.position = at
	mi.rotation = rot
	mi.material_override = col if col is Material else ModelBuilder.mat(col, glow)
	_house.add_child(mi)
	if solid:
		var body := StaticBody3D.new()
		body.position = at
		body.rotation = rot
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size
		cs.shape = sh
		body.add_child(cs)
		_house.add_child(body)
	return mi


func _winter_house() -> void:
	var e := pos.size() - 1
	_house = Node3D.new()
	_house.position = pos[e] + Vector3(fwd[e].x, 0.0, fwd[e].z).normalized() * 1.0
	_house.rotation.y = heading[e]
	add_child(_house)
	var hw := HOUSE_HW
	var d := HOUSE_D
	var top := STOREY * 2.0
	var iron := Color(0.1, 0.24, 0.17)
	var wood := Color(0.45, 0.28, 0.15)
	var glass := _glass()
	# Floors: stone apron in front, then a wooden floor, and the gallery floor over the back half.
	_hbox(Vector3(hw * 2.0 + 6.0, 1.0, d + 4.0), Vector3(0, -0.5, -d * 0.5), Color(0.5, 0.48, 0.46))
	_hbox(Vector3(hw * 2.0 - 0.4, 0.06, d - 0.4), Vector3(0, 0.03, -d * 0.5), wood.darkened(0.1), false)
	var gd := d + GALLERY_Z
	_hbox(Vector3(hw * 2.0, 0.3, gd), Vector3(0, STOREY, GALLERY_Z - gd * 0.5), wood)
	# Glass walls with an iron frame; the front has a wide doorway.
	for side: float in [-1.0, 1.0]:
		_hbox(Vector3(0.1, top, d), Vector3(side * hw, top * 0.5, -d * 0.5), glass)
	_hbox(Vector3(hw * 2.0, top, 0.1), Vector3(0, top * 0.5, -d), glass)
	var door_hw := 3.5
	var door_h := 4.2
	for side: float in [-1.0, 1.0]:
		var w := hw - door_hw
		_hbox(Vector3(w, top, 0.1), Vector3(side * (door_hw + w * 0.5), top * 0.5, 0), glass)
	_hbox(Vector3(door_hw * 2.0, top - door_h, 0.1), Vector3(0, door_h + (top - door_h) * 0.5, 0), glass)
	# Frame: posts round the walls, rails at each storey, a header over the door.
	var x := -hw
	while x <= hw + 0.01:
		for z in [0.0, -d]:
			_hbox(Vector3(0.25, top, 0.25), Vector3(x, top * 0.5, z), iron, false)
		x += 3.0
	var z := 0.0
	while z >= -d - 0.01:
		for side: float in [-1.0, 1.0]:
			_hbox(Vector3(0.25, top, 0.25), Vector3(side * hw, top * 0.5, z), iron, false)
		z -= 3.0
	for y in [STOREY, top]:
		for zz in [0.0, -d]:
			_hbox(Vector3(hw * 2.0, 0.25, 0.25), Vector3(0, y, zz), iron, false)
		for side: float in [-1.0, 1.0]:
			_hbox(Vector3(0.25, 0.25, d), Vector3(side * hw, y, -d * 0.5), iron, false)
	_hbox(Vector3(door_hw * 2.0 + 0.5, 0.3, 0.3), Vector3(0, door_h, 0), iron, false)
	# Pitched glass roof, ridge running front to back, with iron ribs.
	var rise := 4.0
	var slope := atan2(rise, hw)
	var run := sqrt(hw * hw + rise * rise)
	for side: float in [-1.0, 1.0]:
		var at := Vector3(side * hw * 0.5, top + rise * 0.5, -d * 0.5)
		_hbox(Vector3(run, 0.1, d), at, glass, true, Vector3(0, 0, -side * slope))
		var k := 0.0
		while k <= d + 0.01:
			_hbox(Vector3(run, 0.18, 0.18), Vector3(at.x, at.y + 0.05, -k), iron, false, Vector3(0, 0, -side * slope))
			k += 3.0
	for zz in [0.0, -d]:
		for side: float in [-1.0, 1.0]:
			_gable(Vector3(0, top, zz), side * hw, rise)
	_hbox(Vector3(0.3, 0.3, d), Vector3(0, top + rise, -d * 0.5), iron, false)
	_hbox(Vector3(1.0, 1.2, 0.3), Vector3(0, top + rise + 0.4, 0), Color(0.85, 0.65, 0.2), false, Vector3.ZERO, 0.4)
	# Stairs up to the gallery along the left wall, and a rail along the gallery edge.
	var sx := -hw + 1.8
	var s_from := -1.5
	var s_to := GALLERY_Z
	var steps := 14
	for k in steps:
		var t0 := float(k) / steps
		var y1 := STOREY * (k + 1) / steps
		var zc := lerpf(s_from, s_to, t0 + 0.5 / steps)
		_hbox(Vector3(3.0, y1, absf(s_to - s_from) / steps + 0.02), Vector3(sx, y1 * 0.5, zc), wood.lightened(0.1))
	_hbox(Vector3(0.12, 1.0, absf(s_to - s_from)), Vector3(sx + 1.5, 0, (s_from + s_to) * 0.5), iron, false, Vector3(-atan2(STOREY, absf(s_to - s_from)), 0, 0))
	_hbox(Vector3(hw * 2.0 - 3.6, 1.1, 0.08), Vector3(1.8, STOREY + 0.7, GALLERY_Z + 0.05), glass)
	_hbox(Vector3(hw * 2.0 - 3.6, 0.12, 0.16), Vector3(1.8, STOREY + 1.25, GALLERY_Z + 0.05), wood, false)
	# A rug, pendant lamps and the rest of the furniture.
	_hbox(Vector3(9.0, 0.03, 6.0), Vector3(0, 0.08, -17.5), Color(0.55, 0.1, 0.12), false)
	for at in [Vector3(-4, 4.2, -5), Vector3(-4, 8.6, -16), Vector3(5, 8.6, -16)]:
		_pendant(at)
	_fireplace(Vector3(0, 0, -d + 0.6))
	_tree(Vector3(7.6, 0, -5.5))
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	for at in [Vector3(-5.5, 0, -4.0), Vector3(-2.5, 0, -7.5), Vector3(-6.0, 0, -8.5), Vector3(-3.5, 0, -14.5), Vector3(3.5, 0, -14.5)]:
		_cafe_table(at, rng)
	for at in [Vector3(-7.0, STOREY + 0.15, -15.0), Vector3(-2.0, STOREY + 0.15, -18.0), Vector3(3.0, STOREY + 0.15, -14.0), Vector3(7.5, STOREY + 0.15, -18.0)]:
		_cafe_table(at, rng)
	# Sofas by the fire.
	for side: float in [-1.0, 1.0]:
		var c := Vector3(side * 3.6, 0, -18.5)
		_hbox(Vector3(1.0, 0.5, 2.6), c + Vector3(0, 0.25, 0), Color(0.5, 0.08, 0.1))
		_hbox(Vector3(0.3, 0.9, 2.6), c + Vector3(side * 0.5, 0.75, 0), Color(0.45, 0.07, 0.09), false)
	# Two armchairs pulled up to the fire.
	_armchair(Vector3(-1.5, 0, -17.6), -20.0)
	_armchair(Vector3(1.5, 0, -17.6), 20.0)
	_board(Vector3(-1.2, STOREY + 3.6, GALLERY_Z + 0.2))
	_leds(rise)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.8, 0.55)
	l.light_energy = 1.0
	l.omni_range = 16.0
	l.position = Vector3(0, 3.5, -8.0)
	_house.add_child(l)


# The triangle of glass above the wall at each end, between the wall top and the roof.
func _gable(base: Vector3, edge: float, rise: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in [base, base + Vector3(edge, 0, 0), base + Vector3(0, rise, 0)]:
		st.add_vertex(v)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _glass()
	_house.add_child(mi)


func _pendant(at: Vector3) -> void:
	_hbox(Vector3(0.04, 1.6, 0.04), at + Vector3(0, 0.8, 0), Color(0.1, 0.1, 0.1), false)
	var shade := MeshInstance3D.new()
	shade.mesh = ModelBuilder.cyl(0.12, 0.4, 0.45)
	shade.position = at
	shade.material_override = ModelBuilder.mat(Color(0.1, 0.24, 0.17))
	_house.add_child(shade)
	var bulb := MeshInstance3D.new()
	bulb.mesh = ModelBuilder.sphere(0.15)
	bulb.position = at + Vector3.DOWN * 0.22
	bulb.material_override = ModelBuilder.mat(Color(1.0, 0.85, 0.55), 4.0)
	_house.add_child(bulb)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.8, 0.5)
	l.light_energy = 0.9
	l.omni_range = 8.0
	l.position = at + Vector3.DOWN * 0.6
	_house.add_child(l)


# Brick fireplace on the back wall with a crackling fire, and a chimney stack outside with smoke.
func _fireplace(at: Vector3) -> void:
	var brick := Color(0.55, 0.23, 0.16)
	var stone := Color(0.7, 0.68, 0.64)
	_hbox(Vector3(4.2, 3.4, 1.2), at + Vector3(0, 1.7, -0.1), brick)
	_hbox(Vector3(2.2, 1.6, 0.4), at + Vector3(0, 0.85, 0.42), Color(0.06, 0.05, 0.05), false)
	_hbox(Vector3(4.6, 0.25, 1.5), at + Vector3(0, 2.6, 0.1), stone, false)
	_hbox(Vector3(4.6, 0.2, 1.8), at + Vector3(0, 0.1, 0.3), stone, false)
	for k in 3:
		_hbox(Vector3(1.4, 0.22, 0.22), at + Vector3(-0.3 + k * 0.3, 0.35, 0.5 + k * 0.1), Color(0.35, 0.2, 0.1), false, Vector3(0, 0.4 * (k - 1), 0))
	var flames := CPUParticles3D.new()
	var fm := QuadMesh.new()
	fm.size = Vector2(0.35, 0.5)
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	fmat.vertex_color_use_as_albedo = true
	fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fm.material = fmat
	flames.mesh = fm
	flames.amount = 40
	flames.lifetime = 0.7
	flames.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	flames.emission_box_extents = Vector3(0.6, 0.05, 0.15)
	flames.direction = Vector3.UP
	flames.spread = 10.0
	flames.gravity = Vector3(0, 1.5, 0)
	flames.initial_velocity_min = 0.5
	flames.initial_velocity_max = 1.1
	flames.scale_amount_min = 0.6
	flames.scale_amount_max = 1.2
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.85, 0.3, 0.9))
	ramp.set_color(1, Color(0.9, 0.2, 0.0, 0.0))
	flames.color_ramp = ramp
	flames.position = at + Vector3(0, 0.45, 0.55)
	_house.add_child(flames)
	var fire := OmniLight3D.new()
	fire.light_color = Color(1.0, 0.55, 0.2)
	fire.light_energy = 2.2
	fire.omni_range = 9.0
	fire.position = at + Vector3(0, 1.0, 1.4)
	_house.add_child(fire)
	var tw := fire.create_tween().set_loops()
	tw.tween_property(fire, "light_energy", 1.6, 0.13)
	tw.tween_property(fire, "light_energy", 2.5, 0.09)
	tw.tween_property(fire, "light_energy", 1.9, 0.17)
	tw.tween_property(fire, "light_energy", 2.3, 0.11)
	# The chimney climbs the outside of the back wall and through the roof line.
	var stack_h := STOREY * 2.0 + 7.0
	_hbox(Vector3(2.0, stack_h, 1.6), at + Vector3(0, stack_h * 0.5, -1.6), brick)
	_hbox(Vector3(2.4, 0.4, 2.0), at + Vector3(0, stack_h, -1.6), stone, false)
	for k in 2:
		_hbox(Vector3(0.45, 0.7, 0.45), at + Vector3(-0.45 + k * 0.9, stack_h + 0.5, -1.6), Color(0.6, 0.3, 0.2), false)
	var smoke := CPUParticles3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.5
	sm.height = 1.0
	sm.radial_segments = 8
	sm.rings = 4
	var smat := StandardMaterial3D.new()
	smat.vertex_color_use_as_albedo = true
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.roughness = 1.0
	sm.material = smat
	smoke.mesh = sm
	smoke.amount = 36
	smoke.lifetime = 6.0
	smoke.preprocess = 6.0
	smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	smoke.emission_sphere_radius = 0.3
	smoke.direction = Vector3(0.3, 1, 0)
	smoke.spread = 12.0
	smoke.gravity = Vector3(0.5, 0.35, 0.2)
	smoke.initial_velocity_min = 1.0
	smoke.initial_velocity_max = 1.6
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.5))
	curve.add_point(Vector2(1, 3.2))
	smoke.scale_amount_curve = curve
	var sramp := Gradient.new()
	sramp.set_color(0, Color(0.75, 0.75, 0.78, 0.6))
	sramp.set_color(1, Color(0.85, 0.85, 0.9, 0.0))
	smoke.color_ramp = sramp
	smoke.position = at + Vector3(0, stack_h + 1.0, -1.6)
	_house.add_child(smoke)


func _tree(at: Vector3) -> void:
	var t := Node3D.new()
	t.position = at
	_house.add_child(t)
	ModelBuilder.part(t, ModelBuilder.cyl(0.45, 1.6), Vector3(0, 0.8, 0), Color(0.3, 0.18, 0.08))
	ModelBuilder.part(t, ModelBuilder.cyl(1.3, 0.8, 1.1), Vector3(0, 0.4, 0), Color(0.6, 0.1, 0.1))
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 1.4
	sh.height = 12.0
	cs.shape = sh
	cs.position.y = 6.0
	var body := StaticBody3D.new()
	body.add_child(cs)
	t.add_child(body)
	for k in 5:
		var r := 3.4 - k * 0.65
		ModelBuilder.part(t, ModelBuilder.cyl(r, 3.0, 0.15), Vector3(0, 2.6 + k * 1.95, 0), Color(0.05, 0.3, 0.13).lightened(k * 0.03))
	ModelBuilder.part(t, ModelBuilder.sphere(0.5), Vector3(0, 12.6, 0), Color(1.0, 0.85, 0.2), Vector3.ZERO, Vector3.ONE, 4.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 25
	var cols := [Color(1.0, 0.2, 0.15), Color(1.0, 0.8, 0.2), Color(0.3, 0.5, 1.0), Color(0.9, 0.9, 1.0)]
	var balls := [[], [], [], []]
	for k in 90:
		var y := rng.randf_range(1.6, 11.6)
		var r := lerpf(3.2, 0.4, (y - 1.6) / 10.0) * 0.9
		var ang := rng.randf() * TAU
		balls[k % 4].append(Transform3D(Basis(), _hx(at + Vector3(sin(ang) * r, y, cos(ang) * r))))
	var ball := ModelBuilder.sphere(0.17)
	for c in 4:
		var xf: Array[Transform3D] = []
		xf.assign(balls[c])
		_multimesh(ball, ModelBuilder.mat(cols[c], 2.0), xf, Transform3D())
	# Presents piled round the foot of the tree.
	var paper := [Color(0.8, 0.1, 0.12), Color(0.1, 0.45, 0.2), Color(0.15, 0.3, 0.75), Color(0.9, 0.75, 0.2), Color(0.95, 0.95, 0.95), Color(0.55, 0.2, 0.6)]
	for k in 16:
		var ang := TAU * k / 16.0 + rng.randf_range(-0.15, 0.15)
		var r := rng.randf_range(2.2, 3.6)
		var s := Vector3(rng.randf_range(0.5, 1.0), rng.randf_range(0.4, 0.9), rng.randf_range(0.5, 1.0))
		var p := Node3D.new()
		p.position = Vector3(sin(ang) * r, s.y * 0.5, cos(ang) * r)
		p.rotation.y = rng.randf() * TAU
		t.add_child(p)
		var c: Color = paper[k % paper.size()]
		var ribbon: Color = Color(0.95, 0.85, 0.3) if c.r < 0.85 or c.g < 0.7 else Color(0.8, 0.1, 0.12)
		ModelBuilder.part(p, ModelBuilder.box(s), Vector3.ZERO, c)
		ModelBuilder.part(p, ModelBuilder.box(Vector3(s.x + 0.02, s.y + 0.02, 0.1)), Vector3.ZERO, ribbon)
		ModelBuilder.part(p, ModelBuilder.box(Vector3(0.1, s.y + 0.02, s.z + 0.02)), Vector3.ZERO, ribbon)
		ModelBuilder.part(p, ModelBuilder.sphere(0.1), Vector3(0, s.y * 0.5 + 0.05, 0), ribbon)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.85, 0.6)
	l.light_energy = 1.4
	l.omni_range = 10.0
	l.position = Vector3(0, 5.0, 3.5)
	t.add_child(l)


# A round café table with chairs, a pot of tea, cups of tea and mugs of hot chocolate.
func _cafe_table(at: Vector3, rng: RandomNumberGenerator) -> void:
	var t := Node3D.new()
	t.position = at
	_house.add_child(t)
	var dark := Color(0.12, 0.1, 0.1)
	ModelBuilder.part(t, ModelBuilder.cyl(0.08, 0.9), Vector3(0, 0.45, 0), dark)
	ModelBuilder.part(t, ModelBuilder.cyl(0.35, 0.05), Vector3(0, 0.03, 0), dark)
	ModelBuilder.part(t, ModelBuilder.cyl(0.75, 0.06), Vector3(0, 0.92, 0), Color(0.93, 0.92, 0.88))
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 0.75
	sh.height = 0.95
	cs.shape = sh
	cs.position.y = 0.475
	body.add_child(cs)
	t.add_child(body)
	var chairs := rng.randi_range(2, 3)
	var a0 := rng.randf() * TAU
	for k in chairs:
		var ang := a0 + TAU * k / chairs
		var c := Node3D.new()
		c.position = Vector3(sin(ang), 0, cos(ang)) * 1.15
		c.rotation.y = ang
		t.add_child(c)
		ModelBuilder.part(c, ModelBuilder.box(Vector3(0.5, 0.06, 0.5)), Vector3(0, 0.5, 0), Color(0.45, 0.28, 0.15))
		ModelBuilder.part(c, ModelBuilder.box(Vector3(0.5, 0.6, 0.06)), Vector3(0, 0.82, 0.24), Color(0.45, 0.28, 0.15))
		for lx in [-0.2, 0.2]:
			for lz in [-0.2, 0.2]:
				ModelBuilder.part(c, ModelBuilder.box(Vector3(0.04, 0.5, 0.04)), Vector3(lx, 0.25, lz), dark)
		# Something to drink at each place: tea in a cup and saucer, or hot chocolate with cream.
		var cup := Vector3(sin(ang), 0, cos(ang)) * 0.45 + Vector3(0, 0.95, 0)
		if rng.randf() < 0.5:
			ModelBuilder.part(t, ModelBuilder.cyl(0.15, 0.02), cup, Color(0.97, 0.97, 0.97))
			ModelBuilder.part(t, ModelBuilder.cyl(0.08, 0.09, 0.1), cup + Vector3(0, 0.055, 0), Color(0.97, 0.97, 0.97))
			ModelBuilder.part(t, ModelBuilder.cyl(0.092, 0.01), cup + Vector3(0, 0.1, 0), Color(0.6, 0.32, 0.1))
		else:
			ModelBuilder.part(t, ModelBuilder.cyl(0.09, 0.16), cup + Vector3(0, 0.08, 0), [Color(0.75, 0.1, 0.12), Color(0.1, 0.4, 0.22), Color(0.95, 0.95, 0.95)][rng.randi() % 3])
			ModelBuilder.part(t, ModelBuilder.cyl(0.082, 0.01), cup + Vector3(0, 0.16, 0), Color(0.3, 0.16, 0.08))
			ModelBuilder.part(t, ModelBuilder.sphere(0.075), cup + Vector3(0, 0.18, 0), Color(0.98, 0.96, 0.9), Vector3.ZERO, Vector3(1, 0.6, 1))
	# Teapot in the middle.
	ModelBuilder.part(t, ModelBuilder.sphere(0.15), Vector3(0, 1.08, 0), Color(0.95, 0.95, 0.97), Vector3.ZERO, Vector3(1, 0.85, 1))
	ModelBuilder.part(t, ModelBuilder.cyl(0.025, 0.18, 0.015), Vector3(0.17, 1.12, 0), Color(0.95, 0.95, 0.97), Vector3(0, 0, -50))
	ModelBuilder.part(t, ModelBuilder.sphere(0.04), Vector3(0, 1.21, 0), Color(0.95, 0.95, 0.97))


# The leaderboard hung from the gallery rail, facing the door: finish order and fish score.
func _board(at: Vector3) -> void:
	_hbox(Vector3(11.0, 4.6, 0.2), at, Color(0.18, 0.12, 0.08), false)
	_hbox(Vector3(10.4, 4.0, 0.05), at + Vector3(0, 0, 0.12), Color(0.08, 0.16, 0.12), false)
	for side: float in [-1.0, 1.0]:
		_hbox(Vector3(0.06, 1.2, 0.06), at + Vector3(side * 5.0, 2.9, 0), Color(0.1, 0.1, 0.1), false)
	var title := Label3D.new()
	title.text = "PENGUIN RUN"
	title.font_size = 72
	title.pixel_size = 0.01
	title.outline_size = 12
	title.modulate = Color(1.0, 0.85, 0.35)
	title.position = at + Vector3(0, 1.6, 0.16)
	_house.add_child(title)
	_board_order = _board_label(at + Vector3(-2.8, -0.3, 0.16), "FINISH ORDER\nResults after the race")
	_board_fish = _board_label(at + Vector3(2.8, -0.3, 0.16), "FISH SCORE\n")


func _board_label(at: Vector3, text: String) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = 40
	l.pixel_size = 0.01
	l.outline_size = 8
	l.line_spacing = 2.0
	l.width = 480.0
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.position = at
	_house.add_child(l)
	return l


# LED strings along the eaves, the roof ridge, the gable edges, the gallery storey line and round
# the door, in four colours that twinkle in turn.
func _leds(rise: float) -> void:
	var hw := HOUSE_HW
	var d := HOUSE_D
	var top := STOREY * 2.0
	var segs: Array = []
	for side: float in [-1.0, 1.0]:
		segs.append([Vector3(side * (hw + 0.15), top + 0.1, 0.2), Vector3(side * (hw + 0.15), top + 0.1, -d - 0.2)])
		segs.append([Vector3(side * (hw + 0.15), STOREY, 0.2), Vector3(side * (hw + 0.15), STOREY, -d - 0.2)])
		for z in [0.2, -d - 0.2]:
			segs.append([Vector3(side * (hw + 0.15), top + 0.1, z), Vector3(0, top + rise + 0.2, z)])
	segs.append([Vector3(0, top + rise + 0.3, 0.2), Vector3(0, top + rise + 0.3, -d - 0.2)])
	segs.append([Vector3(-hw, STOREY, 0.2), Vector3(hw, STOREY, 0.2)])
	segs.append([Vector3(-hw, top + 0.1, 0.2), Vector3(hw, top + 0.1, 0.2)])
	segs.append([Vector3(-3.6, 0.2, 0.25), Vector3(-3.6, 4.35, 0.25)])
	segs.append([Vector3(3.6, 0.2, 0.25), Vector3(3.6, 4.35, 0.25)])
	segs.append([Vector3(-3.6, 4.35, 0.25), Vector3(3.6, 4.35, 0.25)])
	var groups := [[], [], [], []]
	var n := 0
	for sg in segs:
		var a: Vector3 = sg[0]
		var b: Vector3 = sg[1]
		var count := maxi(2, int(a.distance_to(b) / 0.45))
		for k in count + 1:
			groups[n % 4].append(Transform3D(Basis(), _hx(a.lerp(b, float(k) / count))))
			n += 1
	var cols := [Color(1.0, 0.15, 0.2), Color(0.15, 1.0, 0.35), Color(0.25, 0.5, 1.0), Color(1.0, 0.8, 0.25)]
	var bulb := ModelBuilder.sphere(0.07)
	bulb.radial_segments = 6
	bulb.rings = 3
	for c in 4:
		var m := StandardMaterial3D.new()
		m.albedo_color = cols[c]
		m.emission_enabled = true
		m.emission = cols[c]
		m.emission_energy_multiplier = 3.0
		var xf: Array[Transform3D] = []
		xf.assign(groups[c])
		_multimesh(bulb, m, xf, Transform3D())
		# Twinkle: each colour dims and brightens a quarter-cycle after the last.
		var tw := _house.create_tween().set_loops()
		tw.tween_interval(c * 0.4)
		tw.tween_property(m, "emission_energy_multiplier", 0.6, 0.8)
		tw.tween_property(m, "emission_energy_multiplier", 3.0, 0.8)
		tw.tween_interval((3 - c) * 0.4)


# A wingback armchair facing the fire (local -Z). yaw in degrees, turned in towards the hearth.
func _armchair(at: Vector3, yaw: float) -> void:
	var c := StaticBody3D.new()
	c.position = at
	c.rotation_degrees.y = yaw
	_house.add_child(c)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = Vector3(1.2, 1.0, 1.1)
	cs.shape = sh
	cs.position.y = 0.5
	c.add_child(cs)
	var cloth := Color(0.16, 0.32, 0.22)
	var wood := Color(0.3, 0.18, 0.1)
	ModelBuilder.part(c, ModelBuilder.box(Vector3(1.0, 0.4, 0.95)), Vector3(0, 0.35, 0), cloth)
	ModelBuilder.part(c, ModelBuilder.box(Vector3(0.9, 0.14, 0.8)), Vector3(0, 0.62, -0.05), cloth.lightened(0.15))
	ModelBuilder.part(c, ModelBuilder.box(Vector3(1.2, 1.25, 0.25)), Vector3(0, 0.85, 0.48), cloth)
	for side: float in [-1.0, 1.0]:
		ModelBuilder.part(c, ModelBuilder.box(Vector3(0.2, 0.42, 0.95)), Vector3(side * 0.55, 0.72, 0), cloth.darkened(0.1))
		ModelBuilder.part(c, ModelBuilder.box(Vector3(0.22, 0.6, 0.3)), Vector3(side * 0.55, 1.2, 0.35), cloth)
		for z in [-0.38, 0.38]:
			ModelBuilder.part(c, ModelBuilder.box(Vector3(0.08, 0.16, 0.08)), Vector3(side * 0.45, 0.08, z), wood)
	# A cushion and a mug on the arm.
	ModelBuilder.part(c, ModelBuilder.box(Vector3(0.45, 0.4, 0.12)), Vector3(0, 0.95, 0.3), Color(0.7, 0.12, 0.12), Vector3(-12, 0, 0))
	ModelBuilder.part(c, ModelBuilder.cyl(0.07, 0.12), Vector3(0.55, 1.0, -0.2), Color(0.95, 0.95, 0.95))
	ModelBuilder.part(c, ModelBuilder.cyl(0.062, 0.01), Vector3(0.55, 1.06, -0.2), Color(0.3, 0.16, 0.08))
