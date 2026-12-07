extends Node

const PICKUP_RADIUS := 1.8
const CAPTURE_RADIUS := 5.0
const SLEIGH_FORM_RADIUS := 3.5

var world: World
var players: Array[Player] = []
var huds: Array[Hud] = []
var presents: Array[Present] = []
var time_left := Game.MATCH_SECONDS
var match_over := false
var result_text := ""
var pause_layer: CanvasLayer
var end_timer := 0.0
var arena: Node3D
var _fx_mats := {}
var _unit_box := ModelBuilder.box(Vector3.ONE)
var _unit_sphere := ModelBuilder.sphere(0.5)


func _ready() -> void:
	randomize()
	process_mode = Node.PROCESS_MODE_ALWAYS
	arena = Node3D.new()
	arena.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(arena)
	world = World.new()
	arena.add_child(world)
	world.build()

	var configs: Array = Game.player_configs
	if configs.is_empty():
		configs = [
			{"slot": 0, "team": 0, "character": "santa", "joy": -1},
			{"slot": 1, "team": 1, "character": "penguin", "joy": -1},
		]
	_build_viewports(configs)
	_spawn_presents()
	_build_pause_menu()
	_warm_up_effects()
	Sfx.play("start")
	for c in configs:
		if c.slot == 0:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _build_viewports(configs: Array) -> void:
	var grid := GridContainer.new()
	grid.set_anchors_preset(Control.PRESET_FULL_RECT)
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	grid.columns = 1 if configs.size() == 1 else 2
	add_child(grid)

	for c in configs:
		var container := _viewport_cell(grid)
		var sv: SubViewport = container.get_child(0)
		var cam := Camera3D.new()
		cam.fov = 80.0
		cam.far = 300.0
		sv.add_child(cam)
		cam.current = true

		var p := Player.new()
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

	if configs.size() == 3:
		var container := _viewport_cell(grid)
		var sv: SubViewport = container.get_child(0)
		var cam := Camera3D.new()
		cam.fov = 60.0
		cam.cull_mask = 0xFFFFF & ~Player.ALL_VIEW_BITS
		sv.add_child(cam)
		cam.current = true
		cam.look_at_from_position(Vector3(0, 62, 46), Vector3(0, 0, 4), Vector3.UP)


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
	if get_tree().paused:
		return
	if match_over:
		end_timer -= delta
		if end_timer <= 0.0:
			Game.back_to_menu()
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
							announce("P%d grabbed a present from the tree" % (p.slot + 1))
						else:
							announce("P%d stole a %s present!" % [p.slot + 1, Game.TEAM_NAMES[pr.pile_team]])
						break
			Present.State.CARRIED:
				var c := pr.carrier
				if not is_instance_valid(c) or c.dead:
					_drop(pr)
				elif _flat_dist(c.global_position, world.base_center(c.team)) < CAPTURE_RADIUS:
					c.carrying = null
					_send_home(pr, c.team)
					Sfx.play("capture")
					announce("P%d captured a present for %s!" % [c.slot + 1, Game.TEAM_NAMES[c.team]])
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
				announce("P%d returned a present" % (p.slot + 1))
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
	pos.y = maxf(pos.y, World.WATER_Y)
	pr.state = Present.State.DROPPED
	pr.carrier = null
	pr.drop_timer = Present.DROP_RETURN_TIME
	Sfx.play("drop")
	pr.global_position = pos


func on_player_died(p: Player, killer: Player) -> void:
	if p.carrying:
		_drop(p.carrying)
	if killer:
		announce("P%d %s splatted P%d %s" % [killer.slot + 1, killer.stats.name, p.slot + 1, p.stats.name])
	else:
		announce("P%d %s had an accident" % [p.slot + 1, p.stats.name])


func announce(text: String) -> void:
	for h in huds:
		h.push_message(text)


func find_sleigh_partner(p: Player) -> Player:
	if p.dead or p.sleigh_partner or not (p.char_id == "santa" or p.char_id == "reindeer"):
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


func splash(pos: Vector3, radius: float, damage: float, attacker: Player) -> void:
	for p in players:
		if p.dead or p.is_passenger or p.team == attacker.team:
			continue
		var d := p.center().distance_to(pos)
		if d < radius + p.stats.radius:
			p.take_damage(damage * (1.0 - clampf(d / radius, 0.0, 1.0) * 0.6), attacker)


func spawn_tracer(from: Vector3, to: Vector3, color: Color) -> void:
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
	var paused := not get_tree().paused
	get_tree().paused = paused
	pause_layer.visible = paused
	if paused:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif _has_mouse_player():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _has_mouse_player() -> bool:
	for p in players:
		if p.slot == 0:
			return true
	return false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		_toggle_pause()
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START:
		_toggle_pause()
	elif event is InputEventMouseButton and event.pressed and not get_tree().paused:
		if _has_mouse_player() and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
