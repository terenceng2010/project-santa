extends Node

const PICKUP_RADIUS := 1.8
const CAPTURE_RADIUS := 5.0
const SLEIGH_FORM_RADIUS := 3.5

var world: Arena
# Set on race maps (Penguin Run); null for Present Heist.
var race: RaceMode
var tv_cam: Camera3D
var extra_cam: Camera3D
var players: Array[Player] = []
var huds: Array[Hud] = []
var presents: Array[Present] = []
var bells: Array[AmmoBell] = []
var time_left := Game.MATCH_SECONDS
var match_over := false
var result_text := ""
var pause_layer: CanvasLayer
var end_timer := 0.0
var arena: Node3D
var _fx_mats := {}
var _unit_box := ModelBuilder.box(Vector3.ONE)
var _unit_sphere := ModelBuilder.sphere(0.5)
var by_slot := {}
var projectiles: Array[Projectile] = []
var _next_proj_id := 0
var _net_events: Array = []
var _snapshot_t := 0.0
var split_view: Control
var tv_view: Control
var tv_label: Label
var tv_messages: Array[String] = []
var own_player: Player
var client_input: PlayerInput
var _proj_visuals := {}
# Client prediction: commands sent but not yet confirmed by a snapshot, as [seq, move, yaw, pitch, held, pressed].
var pending_cmds: Array = []
var last_correction := 0.0
# Dedicated server: how long the match has had nobody connected.
var _empty_t := 0.0
# Before anyone moves, every client finishes loading the map (or LOAD_TIMEOUT runs out), then the
# 3-2-1. Race maps use the race's own countdown; the heist uses start_clock. Clients get all of
# this in snapshots.
const LOAD_TIMEOUT := 30.0
const HEIST_COUNTDOWN := 3.0
var loading := true
# Names of players still loading, and seconds left before the host starts without them.
var load_wait: Array = []
var load_left := LOAD_TIMEOUT
var start_clock := -HEIST_COUNTDOWN


func _ready() -> void:
	randomize()
	add_to_group("match")
	process_mode = Node.PROCESS_MODE_ALWAYS
	arena = Node3D.new()
	arena.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(arena)
	world = RaceTrack.new() if Game.is_race() else World.new()
	arena.add_child(world)
	world.build()
	if world is RaceTrack:
		race = RaceMode.new()
		add_child(race)
		race.setup(self, world)

	var configs: Array = Game.player_configs
	if configs.is_empty():
		configs = [
			{"slot": 0, "team": 0, "character": "santa", "joy": -1},
			{"slot": 1, "team": 1, "character": "penguin", "joy": -1},
		]
	if Net.is_client():
		_build_client_view(configs)
	else:
		_build_viewports(configs)
		Sfx.listener_source = _listener_positions
	for p in players:
		by_slot[p.slot] = p
		p.frozen = true
		if race:
			race.add_racer(p)
	if not race:
		_spawn_presents()
		# Split-screen alone loads everyone at once and starts straight away, as before; the
		# 3-2-1 is for matches with phones or online players.
		if not configs.any(func(c): return c.has("peer")):
			start_clock = 2.0
	_spawn_bells()
	_build_pause_menu()
	_warm_up_effects()
	if race:
		_warm_up_world()
	Sfx.play("start")
	if _has_mouse_player():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if Net.is_client():
		_report_loaded()


# Client: tell the host once the map is built and a few frames have been drawn (the warm-up
# shapes in front of the camera build their shaders on the first draw).
func _report_loaded() -> void:
	for i in 4:
		await get_tree().process_frame
		if not is_inside_tree():
			return
	Net.report_loaded()


# Host: hold everyone still until all clients have loaded, or until LOAD_TIMEOUT.
func _update_loading(delta: float) -> void:
	load_wait = Net.loading_names()
	load_left = maxf(0.0, load_left - delta)
	if not load_wait.is_empty() and load_left > 0.0:
		return
	if not load_wait.is_empty():
		Net.log_line("Starting without %s (still loading after %d s)" % [", ".join(load_wait), int(LOAD_TIMEOUT)])
		announce("Starting without %s (still loading)" % ", ".join(load_wait))
		Net.stop_waiting_for_load()
	loading = false
	load_wait = []
	if not race and start_clock >= 0.0:
		for p in players:
			p.frozen = false


# Heist only: a 3-2-1 after loading, everyone frozen until GO. Returns true while still counting.
func _update_start_clock(delta: float) -> bool:
	if start_clock >= 2.0:
		return false
	var was := start_clock
	start_clock += delta
	if start_clock < 0.0:
		if ceili(was) != ceili(start_clock):
			Sfx.play("hit", 1.5, -2.0)
		return true
	if was < 0.0:
		for p in players:
			p.frozen = false
		Sfx.play("start")
		announce("GO!")
	return false


func loading_text() -> String:
	if load_wait.is_empty():
		return "Loading..."
	return "Waiting for players to load\n%s\nStarting anyway in %d" % [", ".join(load_wait), ceili(load_left)]





# Race: the TV overview (and the spare split-screen cell) chase whoever is in front.
func _follow_leader() -> void:
	var track := world as RaceTrack
	var lead: Player = null
	for slot in race.standings():
		var p: Player = by_slot.get(slot)
		if p and not p.dead and race.racers[slot].finish < 0.0:
			lead = p
			break
	if lead == null and not players.is_empty():
		lead = by_slot.get(race.standings()[0]) if not race.racers.is_empty() else players[0]
	if lead == null:
		return
	var i := maxi(0, track.sample_near(lead.global_position))
	var f := track.fwd[i]
	var want := lead.global_position - Vector3(f.x, 0, f.z).normalized() * 13.0 + Vector3.UP * 7.0
	for cam: Camera3D in [tv_cam, extra_cam]:
		if cam == null:
			continue
		var k := 1.0 - exp(-get_process_delta_time() * 3.0)
		var p := cam.global_position.lerp(want, k) if cam.global_position.distance_to(want) < 60.0 else want
		cam.look_at_from_position(p, lead.global_position + Vector3.UP * 1.5, Vector3.UP)


func race_tv_lines() -> Array[String]:
	var lines: Array[String] = []
	if match_over:
		lines.append(result_text)
		return lines
	if loading:
		lines.append("PENGUIN RUN  " + loading_text().replace("\n", "   "))
	elif race.clock < 0.0:
		lines.append("PENGUIN RUN starts in %d" % ceili(-race.clock))
	else:
		lines.append("PENGUIN RUN   %s" % RaceMode.time_text(race.clock))
	var k := 1
	for slot in race.standings().slice(0, 5):
		var r: Dictionary = race.racers[slot]
		lines.append("%d. %s  %s  fish %d" % [k, r.name, RaceMode.time_text(r.finish) if r.finish >= 0.0 else "%d%%" % int((world as RaceTrack).progress_fraction(r.progress) * 100.0), r.fish])
		k += 1
	lines.append_array(tv_messages)
	var url := Net.join_url()
	if url != "":
		lines.append("Phones: %s" % url)
	return lines


func _exit_tree() -> void:
	Sfx.listener_source = Callable()


func _listener_positions() -> Array:
	var out := []
	for p in players:
		if is_instance_valid(p) and p.input and p.input.kind != PlayerInput.Kind.NET:
			out.append(p.global_position)
	return out


func _build_viewports(configs: Array) -> void:
	var local: Array = configs.filter(func(c): return not c.has("peer"))
	var grid := GridContainer.new()
	grid.set_anchors_preset(Control.PRESET_FULL_RECT)
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	grid.columns = 1 if local.size() <= 1 else 2
	add_child(grid)
	split_view = grid
	_build_tv_view()

	for c in configs:
		if c.has("peer"):
			var inp: PlayerInput = Net.remote_inputs.get(c.peer)
			if inp == null:
				inp = PlayerInput.new()
				inp.kind = PlayerInput.Kind.NET
			var rp := Player.new()
			rp.display_name = c.get("name", "")
			rp.setup(c.slot, c.team, c.character, inp, self, world)
			arena.add_child(rp)
			rp.place_at_spawn()
			players.append(rp)
			continue
		var container := _viewport_cell(grid)
		var sv: SubViewport = container.get_child(0)
		var cam := Camera3D.new()
		cam.fov = 80.0
		cam.far = 300.0
		sv.add_child(cam)
		cam.current = true

		var p := Player.new()
		p.view_index = c.slot
		p.display_name = c.get("name", "")
		p.setup(c.slot, c.team, c.character, PlayerInput.for_slot(c.slot, c.joy), self, world)
		p.camera = cam
		arena.add_child(p)
		p.place_at_spawn()
		players.append(p)

		var hud := Hud.new()
		hud.player = p
		hud.game_match = self
		sv.add_child(hud)
		huds.append(hud)

	_set_tv_mode(local.is_empty())
	if local.size() == 3:
		var container := _viewport_cell(grid)
		var sv: SubViewport = container.get_child(0)
		var cam := Camera3D.new()
		cam.fov = 60.0
		cam.cull_mask = 0xFFFFF & ~Player.ALL_VIEW_BITS
		sv.add_child(cam)
		cam.current = true
		cam.look_at_from_position(Vector3(0, 62, 46), Vector3(0, 0, 4), Vector3.UP)
		extra_cam = cam


# The TV can show everyone's split views or one overview camera; the host toggles with Tab or Back.
func _build_tv_view() -> void:
	var holder := SubViewportContainer.new()
	holder.stretch = true
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	var sv := SubViewport.new()
	sv.msaa_3d = Viewport.MSAA_2X
	holder.add_child(sv)
	add_child(holder)
	var cam := Camera3D.new()
	cam.fov = 55.0
	cam.far = 300.0
	cam.cull_mask = 0xFFFFF & ~Player.ALL_VIEW_BITS
	sv.add_child(cam)
	cam.current = true
	var ov: Array = world.overview_view()
	cam.look_at_from_position(ov[0], ov[1], Vector3.UP)
	tv_cam = cam
	tv_label = Label.new()
	tv_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	tv_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tv_label.add_theme_font_size_override("font_size", 30)
	tv_label.add_theme_constant_override("outline_size", 8)
	tv_label.add_theme_color_override("font_outline_color", Color.BLACK)
	holder.add_child(tv_label)
	tv_view = holder


func _set_tv_mode(overview: bool) -> void:
	if tv_view == null:
		return
	var has_split := split_view.get_child_count() > 0
	overview = overview or not has_split
	tv_view.visible = overview
	split_view.visible = not overview
	(tv_view.get_child(0) as SubViewport).render_target_update_mode = SubViewport.UPDATE_ALWAYS if overview else SubViewport.UPDATE_DISABLED
	for cell in split_view.get_children():
		(cell.get_child(0) as SubViewport).render_target_update_mode = SubViewport.UPDATE_DISABLED if overview else SubViewport.UPDATE_ALWAYS


func toggle_tv_mode() -> void:
	if tv_view:
		_set_tv_mode(not tv_view.visible)


func _update_tv_label() -> void:
	if tv_label == null or not tv_view.visible:
		return
	if race:
		tv_label.text = "\n".join(race_tv_lines())
		return
	var s := scores()
	var t := maxi(0, int(ceil(time_left)))
	var lines := ["RED %d     %d:%02d     %d BLUE" % [s[0], t / 60, t % 60, s[1]]]
	if loading:
		lines.append(loading_text().replace("\n", "   "))
	elif start_clock < 0.0:
		lines.append("Starting in %d" % ceili(-start_clock))
	if match_over:
		lines.append(result_text)
	lines.append_array(tv_messages)
	var url := Net.join_url()
	if url != "" and not match_over:
		lines.append("Phones: %s" % url)
	if Net.public_url != "" and not match_over:
		lines.append("Online: %s" % Net.public_url)
	tv_label.text = "\n".join(lines)


# Client: one full-screen view of my own player; every player is a puppet driven by host snapshots.
func _build_client_view(configs: Array) -> void:
	var grid := GridContainer.new()
	grid.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(grid)
	split_view = grid
	client_input = PlayerInput.new()
	client_input.kind = PlayerInput.Kind.TOUCH if TouchControls.wanted() else PlayerInput.Kind.KB_LEFT
	for c in configs:
		var p := Player.new()
		var mine: bool = c.slot == Net.my_slot
		var inp := client_input
		if not mine:
			inp = PlayerInput.new()
			inp.kind = PlayerInput.Kind.NET
		else:
			p.view_index = 0
		p.display_name = c.get("name", "")
		p.setup(c.slot, c.team, c.character, inp, self, world)
		p.puppet = true
		p.collision_layer = 0
		p.collision_mask = 0
		if mine:
			# My own player walks into the world locally (prediction), so it needs the world's collision.
			p.predicted = true
			p.collision_mask = 1
			p.pred_input = PlayerInput.new()
			p.pred_input.kind = PlayerInput.Kind.NET
		arena.add_child(p)
		p.place_at_spawn()
		p.net_target = p.global_position
		players.append(p)
		if mine:
			own_player = p
			var container := _viewport_cell(grid)
			var sv: SubViewport = container.get_child(0)
			var cam := Camera3D.new()
			cam.fov = 80.0
			cam.far = 300.0
			sv.add_child(cam)
			cam.current = true
			p.camera = cam
			var hud := Hud.new()
			hud.player = p
			hud.game_match = self
			sv.add_child(hud)
			huds.append(hud)
	if client_input.kind == PlayerInput.Kind.TOUCH:
		_add_touch_controls()


func _add_touch_controls() -> void:
	client_input.kind = PlayerInput.Kind.TOUCH
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	var tc := TouchControls.new()
	tc.input = client_input
	tc.game_match = self
	layer.add_child(tc)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _client_tick(delta: float) -> void:
	if own_player == null:
		return
	if own_player.dead:
		client_input.touch_zoom_on = false
	client_input.poll()
	own_player.picker_tick(client_input)
	var lk := client_input.look(delta) / maxf(own_player.zoom_level, 1.0)
	own_player.yaw = wrapf(own_player.yaw + lk.x, -PI, PI)
	own_player.pitch = clampf(own_player.pitch + lk.y, deg_to_rad(-85), deg_to_rad(85))
	var masks := client_input.button_masks()
	if client_input.wheel_switch():
		masks.y |= 1 << Net.BUTTONS.find("switch")
	Net.input_seq += 1
	var view_ms := int(Net.host_now_ms() - Net.interp_delay_ms()) if Net.clock_ready() else 0
	var cmd := [Net.input_seq, client_input.move(), own_player.yaw, own_player.pitch, masks.x, masks.y]
	Net.send_input(cmd[0], cmd[1], cmd[2], cmd[3], cmd[4], cmd[5], view_ms)
	# Move my own player now instead of waiting for the host; snapshots correct it later.
	own_player.apply_pending_reconcile()
	if own_player.can_predict() and own_player._pred_active:
		feed_prediction(cmd)
		own_player.predict_step(delta, false)
		pending_cmds.append(cmd)
		if pending_cmds.size() > 180:
			pending_cmds.pop_front()


func feed_prediction(cmd: Array) -> void:
	own_player.pred_input.net_apply(cmd[1], cmd[2], cmd[3], cmd[4], cmd[5])


func build_snapshot() -> Array:
	var ps := []
	for p in players:
		ps.append(p.net_state())
	var prs := []
	for pr in presents:
		prs.append([pr.state, pr.pile_team, pr.carrier.slot if is_instance_valid(pr.carrier) else -1, pr.global_position])
	var projs := []
	projectiles = projectiles.filter(func(x): return is_instance_valid(x))
	for pj in projectiles:
		projs.append([pj.net_id, pj.global_position, pj.velocity, pj.weapon.color, float(pj.weapon.get("size", 0.15)), pj.weapon.get("shape", ""), float(pj.weapon.get("gravity", 0.0))])
	# Index 8: the host's clock, so clients can play other players back on a steady timeline.
	var snap := [time_left, match_over, result_text, ps, prs, projs, _net_events, bells.map(func(b): return b.active), Time.get_ticks_msec()]
	# Race data rides at index 9, the loading wait and heist countdown at 10.
	snap.append(race.net_state() if race else null)
	snap.append([loading, load_wait, load_left, start_clock])
	_net_events = []
	return snap


func apply_snapshot(snap: Array) -> void:
	if not Net.is_client():
		return
	if Net.show_stats:
		Net.count_snapshot_bytes(var_to_bytes(snap).size())
	var host_ms: int = snap[8] if snap.size() > 8 else 0
	time_left = snap[0]
	match_over = snap[1]
	result_text = snap[2]
	for packed in snap[3]:
		var st: Array = Player.decode_state(packed) if packed is PackedFloat32Array else packed
		var p: Player = by_slot.get(int(st[0]))
		if p:
			p.net_apply_state(st, p == own_player, by_slot, host_ms)
	var prs: Array = snap[4]
	for i in mini(prs.size(), presents.size()):
		var pr := presents[i]
		var d: Array = prs[i]
		var team: int = d[1]
		if team != pr.pile_team:
			pr.pile_team = team
			pr.refresh_color()
		pr.state = d[0]
		var carrier: Player = by_slot.get(int(d[2]))
		if pr.carrier and pr.carrier != carrier:
			pr.carrier.carrying = null
		pr.carrier = carrier
		if carrier:
			carrier.carrying = pr
		else:
			pr.global_position = d[3]
			if pr.state == Present.State.HOME:
				pr.rotation = Vector3.ZERO
	_apply_projectiles(snap[5])
	if race and snap.size() > 9 and snap[9] is Array:
		race.net_apply(snap[9])
	if snap.size() > 10 and snap[10] is Array:
		loading = snap[10][0]
		load_wait = snap[10][1]
		load_left = snap[10][2]
		start_clock = snap[10][3]
	var bell_states: Array = snap[7]
	for i in mini(bell_states.size(), bells.size()):
		var b := bells[i]
		if b.active and not bell_states[i] and own_player and own_player.global_position.distance_to(b.global_position) < 3.0:
			Sfx.play("jingle", 1.2, -4.0)
		b.active = bell_states[i]
	for ev in snap[6]:
		match ev[0]:
			"tracer": spawn_tracer(ev[1], ev[2], ev[3])
			"puff": spawn_puff(ev[1], ev[2], ev[3])
			"msg": announce(ev[1])


func _apply_projectiles(list: Array) -> void:
	var seen := {}
	for d in list:
		var id: int = d[0]
		seen[id] = true
		var mi: MeshInstance3D = _proj_visuals.get(id)
		if mi == null:
			mi = MeshInstance3D.new()
			mi.mesh = _unit_sphere
			mi.material_override = fx_mat("projectile", d[3])
			mi.scale = Vector3.ONE * float(d[4]) * 2.0
			if d[5] == "arrow":
				mi.scale = Vector3(0.05, 0.05, 0.8)
			arena.add_child(mi)
			_proj_visuals[id] = mi
		mi.global_position = d[1]
		var v: Vector3 = d[2]
		mi.set_meta("vel", v)
		mi.set_meta("grav", float(d[6]) if d.size() > 6 else 0.0)
		if v.length_squared() > 0.01 and absf(v.normalized().y) < 0.999:
			mi.look_at(mi.global_position + v, Vector3.UP)
	for id in _proj_visuals.keys():
		if not seen.has(id):
			_proj_visuals[id].queue_free()
			_proj_visuals.erase(id)


# Client: projectiles keep flying between snapshots instead of hopping 30 times a second.
func _process(delta: float) -> void:
	if race:
		_follow_leader()
	if not Net.is_client():
		return
	for id in _proj_visuals:
		var mi: MeshInstance3D = _proj_visuals[id]
		var v: Vector3 = mi.get_meta("vel", Vector3.ZERO)
		v.y -= float(mi.get_meta("grav", 0.0)) * delta
		mi.set_meta("vel", v)
		mi.global_position += v * delta


func _net_event(ev: Array) -> void:
	if Net.is_host() and Net.peer_count() > 0:
		_net_events.append(ev)


func _viewport_cell(grid: GridContainer) -> SubViewportContainer:
	var container := SubViewportContainer.new()
	container.stretch = true
	container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sv := SubViewport.new()
	sv.msaa_3d = Viewport.MSAA_2X
	container.add_child(sv)
	grid.add_child(container)
	return container


func _spawn_bells() -> void:
	for pos in world.bell_spots():
		var b := AmmoBell.new()
		arena.add_child(b)
		b.global_position = pos
		bells.append(b)


func _update_bells(delta: float) -> void:
	for b in bells:
		var p := b.tick(delta, players)
		if p:
			p._sfx("jingle", 1.2, -4.0)


func _spawn_presents() -> void:
	for i in Game.CENTER_PRESENTS:
		var p := Present.new()
		p.pile_team = Present.CENTER
		arena.add_child(p)
		p.build(i)
		_send_home(p, Present.CENTER)
		presents.append(p)


func _slot_position(team: int, slot: int) -> Vector3:
	if team == Present.CENTER:
		var ring := slot / 12
		var a := (slot % 12) * TAU / 12.0 + ring * 0.26
		return Vector3(cos(a), 0, sin(a)) * (3.5 + ring * 1.1)
	var c := world.base_center(team)
	return c + Vector3((slot % 5 - 2) * 1.1, 0.0, (slot / 5 - 0.5) * 1.1)


func _send_home(p: Present, team: int) -> void:
	var used := {}
	for other in presents:
		if other != p and other.state == Present.State.HOME and other.pile_team == team:
			used[other.slot] = true
	var s := 0
	while used.has(s):
		s += 1
	p.slot = s
	p.pile_team = team
	p.state = Present.State.HOME
	p.carrier = null
	p.global_position = _slot_position(team, s)
	p.rotation = Vector3.ZERO
	p.refresh_color()


func scores() -> Array:
	var s := [0, 0]
	for p in presents:
		if p.pile_team != Present.CENTER:
			s[p.pile_team] += 1
	return s


func presents_at_tree() -> int:
	var n := 0
	for p in presents:
		if p.pile_team == Present.CENTER:
			n += 1
	return n


func _physics_process(delta: float) -> void:
	if Net.is_client():
		_client_tick(delta)
		return
	if get_tree().paused:
		return
	if Net.dedicated:
		_empty_t = _empty_t + delta if multiplayer.get_peers().is_empty() else 0.0
		if _empty_t > 30.0:
			Net.log_line("Everyone left the match")
			Game.back_to_menu()
			return
	_snapshot_t -= delta
	if _snapshot_t <= 0.0 and Net.is_host() and Net.peer_count() > 0:
		_snapshot_t = 1.0 / Net.SNAPSHOT_RATE
		Net.send_snapshot(build_snapshot())
	_update_tv_label()
	if match_over:
		end_timer -= delta
		if end_timer <= 0.0:
			Game.back_to_menu()
		return
	if loading:
		_update_loading(delta)
		return
	if not race and _update_start_clock(delta):
		return
	_update_bells(delta)
	if race:
		race.tick(delta)
		return
	time_left -= delta
	_update_presents(delta)
	var s := scores()
	if time_left <= 0.0 or s[0] == presents.size() or s[1] == presents.size():
		_end_match()


func _update_presents(delta: float) -> void:
	for pr in presents:
		match pr.state:
			Present.State.HOME:
				for p in players:
					if _can_grab(p) and p.team != pr.pile_team and _near(p, pr.global_position):
						_pick_up(p, pr)
						if pr.pile_team == Present.CENTER:
							announce("%s grabbed a present from the tree" % p.label())
						else:
							announce("%s stole a %s present!" % [p.label(), Game.TEAM_NAMES[pr.pile_team]])
						break
			Present.State.CARRIED:
				var c := pr.carrier
				if not is_instance_valid(c) or c.dead:
					_drop(pr)
				elif _flat_dist(c.global_position, world.base_center(c.team)) < CAPTURE_RADIUS:
					c.carrying = null
					_send_home(pr, c.team)
					Sfx.play("capture")
					announce("%s captured a present for %s!" % [c.label(), Game.TEAM_NAMES[c.team]])
			Present.State.DROPPED:
				pr.drop_timer -= delta
				if pr.drop_timer <= 0.0:
					_send_home(pr, pr.pile_team)
				else:
					_try_collect_dropped(pr)


func _try_collect_dropped(pr: Present) -> void:
	for p in players:
		if _can_grab(p) and _near(p, pr.global_position):
			if p.team == pr.pile_team:
				_send_home(pr, pr.pile_team)
				announce("%s returned a present" % p.label())
			else:
				_pick_up(p, pr)
			break


func _can_grab(p: Player) -> bool:
	return not p.dead and p.carrying == null and not p.is_driver and p.regrab_cooldown <= 0.0


func drop_carried(p: Player) -> void:
	if p.carrying:
		_drop(p.carrying)
		p.regrab_cooldown = 1.0


func _near(p: Player, pos: Vector3) -> bool:
	return _flat_dist(p.global_position, pos) < PICKUP_RADIUS + p.stats.radius and absf(p.global_position.y - pos.y) < 2.5


func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _pick_up(p: Player, pr: Present) -> void:
	pr.state = Present.State.CARRIED
	pr.carrier = p
	p.carrying = pr
	Sfx.play("pickup")


func _drop(pr: Present) -> void:
	var pos := pr.global_position
	if is_instance_valid(pr.carrier):
		pos = pr.carrier.global_position
		pr.carrier.carrying = null
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP, pos + Vector3.DOWN * 40.0, 1)
	var hit := world.get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		pos = hit.position
	pos.y = maxf(pos.y, world.water_y(pos))
	pr.state = Present.State.DROPPED
	pr.carrier = null
	pr.drop_timer = Present.DROP_RETURN_TIME
	Sfx.play("drop")
	pr.global_position = pos


func on_player_died(p: Player, killer: Player) -> void:
	if p.carrying:
		_drop(p.carrying)
	if killer:
		announce("%s splatted %s" % [_feed_name(killer), _feed_name(p)])
	else:
		announce("%s had an accident" % _feed_name(p))


func _feed_name(p: Player) -> String:
	return p.full_label()


func announce(text: String) -> void:
	_net_event(["msg", text])
	tv_messages.append(text)
	if tv_messages.size() > 3:
		tv_messages.pop_front()
	get_tree().create_timer(4.0).timeout.connect(func(): tv_messages.erase(text))
	for h in huds:
		h.push_message(text)


# Heist only: players may change class while splatted or at their home base.
func class_change_allowed() -> bool:
	return race == null and not match_over and world.has_bases()


func request_class(p: Player, id: String) -> void:
	if Net.is_client():
		if p.dead:
			p.pending_class = "" if id == p.char_id else id
		Net.request_class(id)
	else:
		p.try_change_class(id)


# Host: a client asked to change class; find the player its input drives.
func remote_class_request(inp: PlayerInput, id: String) -> void:
	for p in players:
		if p.input == inp:
			p.try_change_class(id)
			return


func free_for_all() -> bool:
	return race != null


func find_sleigh_partner(p: Player) -> Player:
	if race or p.dead or p.sleigh_partner or not (p.char_id == "santa" or p.char_id == "reindeer"):
		return null
	var want := "reindeer" if p.char_id == "santa" else "santa"
	for o in players:
		if o != p and o.team == p.team and o.char_id == want and not o.dead and o.sleigh_partner == null:
			if o.global_position.distance_to(p.global_position) < SLEIGH_FORM_RADIUS:
				return o
	return null


func try_form_sleigh(p: Player) -> void:
	var o := find_sleigh_partner(p)
	if o == null:
		return
	var santa := p if p.char_id == "santa" else o
	var deer := o if santa == p else p
	if deer.carrying:
		_drop(deer.carrying)
	deer.enter_sleigh(santa, true)
	santa.enter_sleigh(deer, false)
	announce("%s team's sleigh takes off!" % Game.TEAM_NAMES[p.team])
	Sfx.play("jingle")


func split_sleigh(p: Player) -> void:
	var o := p.sleigh_partner
	p.leave_sleigh()
	if is_instance_valid(o):
		o.leave_sleigh()


func spawn_projectile(shooter: Player, pos: Vector3, vel: Vector3, w: Dictionary) -> void:
	var pr := Projectile.new()
	arena.add_child(pr)
	pr.setup(shooter, pos, vel, w, self)
	pr.net_id = _next_proj_id
	_next_proj_id += 1
	projectiles.append(pr)


func splash(pos: Vector3, radius: float, damage: float, attacker: Player) -> void:
	for p in players:
		if p.dead or p.is_passenger or not attacker.is_foe(p):
			continue
		var d := p.center().distance_to(pos)
		if d < radius + p.stats.radius:
			p.take_damage(damage * (1.0 - clampf(d / radius, 0.0, 1.0) * 0.6), attacker)


func spawn_tracer(from: Vector3, to: Vector3, color: Color) -> void:
	_net_event(["tracer", from, to, color])
	var len := from.distance_to(to)
	if len < 0.1:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = _unit_box
	mi.material_override = fx_mat("tracer", color)
	arena.add_child(mi)
	mi.global_position = (from + to) * 0.5
	if absf((to - from).normalized().dot(Vector3.UP)) < 0.99:
		mi.look_at(to, Vector3.UP)
	mi.scale = Vector3(0.025, 0.025, len)
	get_tree().create_timer(0.05).timeout.connect(mi.queue_free)


func spawn_puff(pos: Vector3, color: Color, size: float) -> void:
	_net_event(["puff", pos, color, size])
	var mi := MeshInstance3D.new()
	mi.mesh = _unit_sphere
	mi.material_override = fx_mat("puff", color)
	arena.add_child(mi)
	mi.global_position = pos
	mi.scale = Vector3.ONE * size
	var tw := create_tween()
	tw.tween_property(mi, "scale", Vector3.ONE * size * 1.8, 0.25)
	tw.tween_callback(mi.queue_free)


# Effect materials are cached and kept alive: freeing the last material of a shader
# variant makes the renderer recompile it on the next shot, which caused big hitches.
func fx_mat(kind: String, color: Color) -> StandardMaterial3D:
	var key := kind + color.to_html()
	if _fx_mats.has(key):
		return _fx_mats[key]
	var m: StandardMaterial3D
	match kind:
		"tracer":
			m = ModelBuilder.mat(color, 2.0)
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		"puff":
			m = ModelBuilder.mat(color, 0.5)
			m.albedo_color.a = 0.55
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_:
			m = ModelBuilder.mat(color, 0.3)
	_fx_mats[key] = m
	return m


func _warm_up_effects() -> void:
	# Draw every effect material once in front of each camera so shaders compile during load.
	var holder := Node3D.new()
	arena.add_child(holder)
	for p in players:
		var xf := p.camera_transform()
		var i := 0
		for w in Characters.WEAPONS.values():
			for kind in ["tracer", "puff", "projectile"]:
				var mi := MeshInstance3D.new()
				mi.mesh = _unit_sphere
				mi.material_override = fx_mat(kind, w.color)
				holder.add_child(mi)
				mi.global_position = xf * Vector3((i % 10 - 5) * 0.05, 0, -1.0)
				mi.scale = Vector3.ONE * 0.01
				i += 1
	get_tree().create_timer(0.3).timeout.connect(holder.queue_free)

# The race track has far more kinds of surface than the heist map, and most are out of sight
# from the start (ice, water, the cave crystals, the village, the winter house's glass, fire and
# smoke). Each kind is drawn once, tiny, in front of every camera during the countdown so the
# graphics driver builds its shaders then rather than with a hitch the first time one comes
# into view mid-race.
func _warm_up_world() -> void:
	var seen := {}
	var samples: Array[Node3D] = []
	var sphere := SphereMesh.new()
	sphere.radius = 0.5
	sphere.height = 1.0
	sphere.radial_segments = 6
	sphere.rings = 3
	for g in world.find_children("*", "GeometryInstance3D", true, false):
		var mats: Array[Material] = []
		var kind := "mesh"
		if g is CPUParticles3D:
			kind = "particles"
			if g.mesh:
				for k in g.mesh.get_surface_count():
					if g.mesh.surface_get_material(k):
						mats.append(g.mesh.surface_get_material(k))
		elif g is MultiMeshInstance3D:
			kind = "multi"
		if g.material_override:
			mats.append(g.material_override)
		elif g is MeshInstance3D and g.mesh:
			for k in g.mesh.get_surface_count():
				var mt: Material = g.get_active_material(k)
				if mt:
					mats.append(mt)
		for mt in mats:
			var key := kind + _variant_key(mt)
			if seen.has(key):
				continue
			seen[key] = true
			var n: Node3D
			match kind:
				"particles":
					var cp: CPUParticles3D = g.duplicate()
					cp.local_coords = true
					cp.amount = 2
					n = cp
				"multi":
					var mmi := MultiMeshInstance3D.new()
					var mm := MultiMesh.new()
					mm.transform_format = MultiMesh.TRANSFORM_3D
					mm.use_colors = (g as MultiMeshInstance3D).multimesh.use_colors
					mm.mesh = sphere
					mm.instance_count = 1
					mmi.multimesh = mm
					mmi.material_override = mt
					n = mmi
				_:
					var mi := MeshInstance3D.new()
					mi.mesh = sphere
					mi.material_override = mt
					n = mi
			samples.append(n)
	var holder := Node3D.new()
	arena.add_child(holder)
	for p in players:
		if p.camera == null and p != own_player:
			continue
		# Just under the road a few metres ahead: inside the view, so they get drawn and their
		# shaders built, but hidden by the snow, so nobody sees them (and they don't glow).
		var xf := p.camera_transform()
		var ahead := -xf.basis.z
		ahead.y = 0.0
		ahead = ahead.normalized()
		var spot := p.global_position + ahead * 6.0 + Vector3.DOWN * 1.2
		var i := 0
		for src in samples:
			var n: Node3D = src.duplicate()
			holder.add_child(n)
			n.global_transform = Transform3D(Basis().scaled(Vector3.ONE * 0.1), spot + xf.basis.x * ((i % 10 - 5) * 0.12) + Vector3.DOWN * (i / 10) * 0.12)
			i += 1
	for src in samples:
		src.free()
	var t := get_tree().create_timer(RaceMode.COUNTDOWN - 0.5)
	t.timeout.connect(holder.queue_free)


func _variant_key(mt: Material) -> String:
	if mt is BaseMaterial3D:
		var b := mt as BaseMaterial3D
		return str([b.transparency, b.shading_mode, b.emission_enabled, b.cull_mode, b.billboard_mode, b.vertex_color_use_as_albedo, b.albedo_texture != null, b.normal_enabled, b.blend_mode, b.uv1_triplanar, b.no_depth_test, b.metallic > 0.0])
	return str(mt.get_instance_id()) if mt else "none"


func _end_match() -> void:
	match_over = true
	end_timer = 10.0
	Sfx.play("capture", 0.8)
	var s := scores()
	if s[0] > s[1]:
		result_text = "RED TEAM WINS %d - %d!" % [s[0], s[1]]
	elif s[1] > s[0]:
		result_text = "BLUE TEAM WINS %d - %d!" % [s[1], s[0]]
	else:
		result_text = "DRAW %d - %d" % [s[0], s[1]]
	result_text += "\nBack to menu in 10s"


func _build_pause_menu() -> void:
	pause_layer = CanvasLayer.new()
	pause_layer.layer = 10
	pause_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	pause_layer.visible = false
	add_child(pause_layer)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.6)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	pause_layer.add_child(bg)
	var box := VBoxContainer.new()
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.add_theme_constant_override("separation", 16)
	pause_layer.add_child(box)
	var title := Label.new()
	title.text = "Paused"
	title.add_theme_font_size_override("font_size", 40)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var resume := Button.new()
	resume.text = "Resume"
	resume.pressed.connect(_toggle_pause)
	box.add_child(resume)
	var quit := Button.new()
	quit.text = "Quit to menu"
	quit.pressed.connect(Game.back_to_menu)
	box.add_child(quit)


func _toggle_pause() -> void:
	if Net.is_client():
		pause_layer.visible = not pause_layer.visible
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if pause_layer.visible else (Input.MOUSE_MODE_CAPTURED if _has_mouse_player() else Input.MOUSE_MODE_VISIBLE)
		return
	var paused := not get_tree().paused
	get_tree().paused = paused
	pause_layer.visible = paused
	if paused:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif _has_mouse_player():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _has_mouse_player() -> bool:
	for p in players:
		if p.input.kind == PlayerInput.Kind.KB_LEFT:
			return true
	return false


func _input(event: InputEvent) -> void:
	# A browser that didn't report a touchscreen still gets touch controls on the first tap.
	if event is InputEventScreenTouch and client_input and client_input.kind != PlayerInput.Kind.TOUCH:
		_add_touch_controls()


# After a race (winter house), Enter or the touch LOBBY button takes everyone back to the lobby.
# Only the room leader can do it online; does nothing mid-race.
func can_lead_back_to_lobby() -> bool:
	return race != null and race.lounging() and (not Net.is_client() or Net.i_lead())


func back_to_lobby_after_race() -> void:
	if not can_lead_back_to_lobby():
		return
	if not Net.is_client():
		Game.back_to_menu()
	else:
		Net.request_start()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		_toggle_pause()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		back_to_lobby_after_race()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3:
		Net.show_stats = not Net.show_stats
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB and not Net.is_client():
		toggle_tv_mode()
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_BACK and not Net.is_client():
		toggle_tv_mode()
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START:
		_toggle_pause()
	elif event is InputEventMouseButton and event.pressed and not get_tree().paused:
		if _has_mouse_player() and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
