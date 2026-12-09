extends Control

# Player-facing character select. Each player uses their own keyboard half or gamepad.

const COUNTDOWN := 3.0
const DEVICE_LABELS: Array[String] = ["Keyboard left", "Keyboard right", "Gamepad 1", "Gamepad 2"]

var inputs: Array[PlayerInput] = []
var slots: Array = []
var cards: Array = []
var footer: Label
var phones_label: Label
var countdown_label: Label
var countdown := -1.0
var _t := 0.0
var sub_label: Label
var map_button: Button
var tags_button: Button


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Game.menu_scene = "res://scenes/lobby.tscn"
	Net.host()
	BuildInfo.add_build_label(self)
	_build_background()
	_build_layout()
	_refresh_pads()
	Input.joy_connection_changed.connect(func(_d, _c): _refresh_pads())
	for i in 4:
		_update_card(i)


func _default_slot(i: int) -> Dictionary:
	return {"joined": false, "team": i % 2, "character": Characters.ORDER[i % Characters.ORDER.size()], "ready": false}


func _refresh_pads() -> void:
	var pads := Input.get_connected_joypads()
	inputs.clear()
	for i in 4:
		var joy := -1
		if i >= 2 and pads.size() > i - 2:
			joy = pads[i - 2]
		inputs.append(PlayerInput.for_slot(i, joy))
	for i in slots.size():
		_update_card(i)


func _build_background() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	var sh := ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = """shader_type canvas_item;
void fragment() {
	vec3 top = vec3(0.02, 0.04, 0.12);
	vec3 bottom = vec3(0.10, 0.14, 0.30);
	COLOR = vec4(mix(top, bottom, UV.y), 1.0);
}"""
	sh.shader = shader
	bg.material = sh
	add_child(bg)
	var snow := CPUParticles2D.new()
	snow.amount = 220
	snow.lifetime = 12.0
	snow.preprocess = 12.0
	snow.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	snow.emission_rect_extents = Vector2(1000, 10)
	snow.position = Vector2(800, -20)
	snow.direction = Vector2(0.15, 1)
	snow.spread = 12.0
	snow.gravity = Vector2(0, 8)
	snow.initial_velocity_min = 30.0
	snow.initial_velocity_max = 70.0
	snow.scale_amount_min = 1.5
	snow.scale_amount_max = 4.0
	snow.color = Color(1, 1, 1, 0.8)
	add_child(snow)


func _build_layout() -> void:
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 40
	v.offset_right = -40
	v.offset_top = 24
	v.offset_bottom = -20
	v.add_theme_constant_override("separation", 8)
	add_child(v)

	var title := Label.new()
	title.text = "PROJECT SANTA"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 52)
	title.add_theme_color_override("font_color", Color(1, 0.86, 0.45))
	title.add_theme_color_override("font_outline_color", Color(0.5, 0.05, 0.05))
	title.add_theme_constant_override("outline_size", 10)
	v.add_child(title)
	# Map picker: Tab, a gamepad's Back/Select button, or click it.
	map_button = Button.new()
	map_button.flat = true
	map_button.focus_mode = Control.FOCUS_NONE
	map_button.add_theme_font_size_override("font_size", 26)
	map_button.add_theme_color_override("font_color", Color(0.6, 0.95, 1.0))
	map_button.add_theme_color_override("font_hover_color", Color(0.8, 1.0, 1.0))
	map_button.pressed.connect(_cycle_map)
	# Map and name tags share one line to leave room for the player cards.
	var options := HBoxContainer.new()
	options.alignment = BoxContainer.ALIGNMENT_CENTER
	options.add_theme_constant_override("separation", 36)
	v.add_child(options)
	options.add_child(map_button)
	tags_button = Button.new()
	tags_button.flat = true
	tags_button.focus_mode = Control.FOCUS_NONE
	tags_button.add_theme_font_size_override("font_size", 20)
	tags_button.add_theme_color_override("font_color", Color(0.8, 0.86, 1))
	tags_button.pressed.connect(_toggle_tags)
	options.add_child(tags_button)
	sub_label = Label.new()
	sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_label.add_theme_font_size_override("font_size", 20)
	sub_label.add_theme_color_override("font_color", Color(0.8, 0.86, 1))
	v.add_child(sub_label)
	_refresh_map()

	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 18)
	v.add_child(row)
	for i in 4:
		slots.append(Game.lobby_state.get(i, _default_slot(i)).duplicate())
		slots[i].ready = false
		var card := _build_card(i)
		row.add_child(card.root)
		cards.append(card)

	phones_label = Label.new()
	phones_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	phones_label.add_theme_font_size_override("font_size", 19)
	phones_label.add_theme_color_override("font_color", Color(0.8, 0.85, 1.0))
	v.add_child(phones_label)
	footer = Label.new()
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.add_theme_font_size_override("font_size", 22)
	v.add_child(footer)
	# Tucked in the bottom-right corner rather than taking a row of its own.
	var debug := Button.new()
	debug.text = "Debug setup (F1)"
	debug.flat = true
	debug.add_theme_color_override("font_color", Color(0.5, 0.55, 0.7))
	debug.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	debug.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	debug.grow_vertical = Control.GROW_DIRECTION_BEGIN
	debug.offset_right = -12
	debug.offset_bottom = -6
	debug.pressed.connect(_open_debug)
	add_child(debug)

	countdown_label = Label.new()
	countdown_label.set_anchors_preset(Control.PRESET_CENTER)
	countdown_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	countdown_label.grow_vertical = Control.GROW_DIRECTION_BOTH
	countdown_label.add_theme_font_size_override("font_size", 160)
	countdown_label.add_theme_color_override("font_color", Color(1, 0.9, 0.5))
	countdown_label.add_theme_color_override("font_outline_color", Color.BLACK)
	countdown_label.add_theme_constant_override("outline_size", 16)
	countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(countdown_label)


func _build_card(i: int) -> Dictionary:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.set_corner_radius_all(18)
	style.set_border_width_all(4)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 12
	style.content_margin_bottom = 14
	panel.add_theme_stylebox_override("panel", style)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	panel.add_child(v)
	var header := Label.new()
	header.add_theme_font_size_override("font_size", 20)
	header.add_theme_color_override("font_color", Color(0.85, 0.9, 1))
	v.add_child(header)
	# Optional name: click the box and type. While it has focus, the lobby controls are paused.
	var name_edit := LineEdit.new()
	name_edit.placeholder_text = "Name (optional): click to type"
	name_edit.max_length = Net.NAME_MAX
	name_edit.text = Net.load_setting("local_name_%d" % i, "")
	name_edit.add_theme_font_size_override("font_size", 18)
	name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_edit.text_submitted.connect(func(_t): name_edit.release_focus())
	name_edit.focus_exited.connect(func():
		name_edit.text = Net.clean_name(name_edit.text)
		Net.save_setting("local_name_%d" % i, name_edit.text))
	v.add_child(name_edit)

	var holder := SubViewportContainer.new()
	holder.stretch = true
	holder.custom_minimum_size = Vector2(0, 230)
	holder.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(holder)
	var sv := SubViewport.new()
	sv.own_world_3d = true
	sv.transparent_bg = true
	sv.msaa_3d = Viewport.MSAA_4X
	holder.add_child(sv)
	var stage := Node3D.new()
	sv.add_child(stage)
	var cam := Camera3D.new()
	cam.fov = 35.0
	sv.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.5, 5.4), Vector3(0, 1.0, 0), Vector3.UP)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-35, 30, 0)
	light.light_energy = 1.2
	sv.add_child(light)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.65, 0.8)
	env.environment.ambient_light_energy = 0.8
	sv.add_child(env)
	var floor_disc := MeshInstance3D.new()
	floor_disc.visible = false
	floor_disc.mesh = ModelBuilder.cyl(1.2, 0.08)
	floor_disc.material_override = ModelBuilder.mat(Color(0.9, 0.93, 1.0))
	sv.add_child(floor_disc)

	var name_label := Label.new()
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.add_theme_font_size_override("font_size", 34)
	v.add_child(name_label)
	var tagline := Label.new()
	tagline.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tagline.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tagline.custom_minimum_size = Vector2(0, 48)
	tagline.add_theme_font_size_override("font_size", 17)
	tagline.add_theme_color_override("font_color", Color(0.85, 0.88, 0.95))
	v.add_child(tagline)
	var info := Label.new()
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size = Vector2(0, 44)
	info.add_theme_font_size_override("font_size", 15)
	info.add_theme_color_override("font_color", Color(0.75, 0.8, 0.9))
	v.add_child(info)
	var team_label := Label.new()
	team_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	team_label.add_theme_font_size_override("font_size", 24)
	v.add_child(team_label)
	var status := Label.new()
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_font_size_override("font_size", 18)
	v.add_child(status)

	return {"root": panel, "style": style, "header": header, "name_edit": name_edit, "stage": stage, "info": info,
		"name": name_label, "tagline": tagline, "team": team_label, "status": status, "model_key": "", "floor": floor_disc}


func _update_card(i: int) -> void:
	if i >= cards.size() or i >= inputs.size():
		return
	var s: Dictionary = slots[i]
	var card: Dictionary = cards[i]
	var inp: PlayerInput = inputs[i]
	var connected := inp.kind != PlayerInput.Kind.PAD or inp.joy >= 0
	var tc: Color = Game.TEAM_COLORS[s.team]
	var style: StyleBoxFlat = card.style
	card.header.text = "P%d   %s" % [i + 1, DEVICE_LABELS[i]]

	card.floor.visible = s.joined
	if not s.joined:
		style.bg_color = Color(0.08, 0.1, 0.18, 0.75)
		style.border_color = Color(0.25, 0.3, 0.45)
		card.name.text = ""
		card.tagline.text = ""
		card.team.text = ""
		card.info.text = ""
		_set_model(i, "")
		if connected:
			card.status.text = "Press %s to join" % inp.confirm_key_name()
			card.status.add_theme_color_override("font_color", Color(1, 1, 1, 0.55 + 0.45 * absf(sin(_t * 2.5))))
		else:
			card.status.text = "Connect a gamepad to join"
			card.status.add_theme_color_override("font_color", Color(0.6, 0.65, 0.8))
		return

	var c: Dictionary = Characters.CLASSES[s.character]
	style.bg_color = tc.darkened(0.72)
	style.border_color = Color(0.4, 1.0, 0.5) if s.ready else tc
	card.name.text = "<   %s   >" % c.name if not s.ready else c.name
	card.tagline.text = c.tagline
	card.team.text = ("^  %s TEAM  v" if not s.ready else "%s TEAM") % Game.TEAM_NAMES[s.team].to_upper()
	if Game.is_race():
		card.team.text = ("^  %s colour  v" if not s.ready else "%s colour") % Game.TEAM_NAMES[s.team]
	card.team.add_theme_color_override("font_color", tc.lightened(0.35))
	if s.ready:
		card.status.text = "READY!"
		card.status.add_theme_color_override("font_color", Color(0.5, 1, 0.6))
	else:
		card.status.text = "%s: ready" % inp.confirm_key_name()
		card.status.add_theme_color_override("font_color", Color(1, 1, 1, 0.8))
	_set_model(i, s.character + str(s.team))
	card.info.text = _info_text(s.character)


func _info_text(id: String) -> String:
	var c: Dictionary = Characters.CLASSES[id]
	var names: Array = c.weapons.map(func(w): return Characters.WEAPONS[w].name)
	return "HP %d    Speed %.1f\n%s" % [int(c.hp), c.speed, ", ".join(names)]


func _set_model(i: int, key: String) -> void:
	var card: Dictionary = cards[i]
	if card.model_key == key:
		return
	card.model_key = key
	var stage: Node3D = card.stage
	for ch in stage.get_children():
		ch.queue_free()
	if key == "":
		return
	var s: Dictionary = slots[i]
	var model := ModelBuilder.build(s.character, Game.TEAM_COLORS[s.team])
	var h: float = Characters.CLASSES[s.character].height
	model.scale = Vector3.ONE * clampf(1.9 / h, 0.9, 1.6)
	stage.add_child(model)


func _process(delta: float) -> void:
	_t += delta
	var typing := get_viewport().gui_get_focus_owner() is LineEdit
	for i in 4:
		var inp: PlayerInput = inputs[i]
		inp.poll()
		if not typing:
			_handle_input(i, inp)
		_update_card(i)
		var stage: Node3D = cards[i].stage
		stage.rotation.y += delta * 0.8
	_update_start(delta)


func _handle_input(i: int, inp: PlayerInput) -> void:
	if inp.kind == PlayerInput.Kind.PAD and inp.joy < 0:
		return
	var s: Dictionary = slots[i]
	if not s.joined:
		if inp.just("confirm"):
			s.joined = true
			Sfx.play("pickup")
		return
	if s.ready:
		if inp.just("leave") or inp.just("confirm"):
			s.ready = false
			Sfx.play("drop")
		return
	var n := Characters.ORDER.size()
	var idx := Characters.ORDER.find(s.character)
	if inp.just("left"):
		s.character = Characters.ORDER[(idx - 1 + n) % n]
		Sfx.play("hit", 0.8, -6.0)
	elif inp.just("right"):
		s.character = Characters.ORDER[(idx + 1) % n]
		Sfx.play("hit", 0.8, -6.0)
	elif inp.just("up") or inp.just("down"):
		s.team = 1 - s.team
		Sfx.play("hit", 1.2, -6.0)
	elif inp.just("confirm"):
		s.ready = true
		Sfx.play("capture", 1.2, -4.0)
	elif inp.just("leave"):
		s.joined = false
		Sfx.play("drop")


func _update_phones() -> void:
	var url := Net.join_url()
	var lines: Array[String] = []
	if Net.status_text != "":
		lines.append(Net.status_text)
	elif url == "":
		lines.append("Phones: connect this PC to Wi-Fi to let phones join")
	elif WebServer.find_web_build() == "":
		lines.append("Phones: export the web build first (see README), then open %s" % url)
	else:
		lines.append("Phones join at  %s" % url)
	if Net.public_url != "":
		lines.append("Friends online join at  %s" % Net.public_url)
	# Only an actual mismatch counts: file dates can't tell (git and the editor touch scripts too).
	if Net.stale_page_recently():
		lines.append("A browser with an old copy of the game tried to join. Export the web build again (see README), then reload that page.")
	var parts: Array[String] = []
	for id in Net.remote_players:
		var p: Dictionary = Net.remote_players[id]
		parts.append("%s: %s %s%s" % [p.name, Game.TEAM_NAMES[p.team], Characters.CLASSES[p.character].name, " READY" if p.ready else ""])
	if not parts.is_empty():
		lines.append("    ".join(parts))
	phones_label.text = "
".join(lines)


func _update_start(delta: float) -> void:
	_update_phones()
	var joined := slots.filter(func(s): return s.joined)
	joined.append_array(Net.remote_players.values())
	var teams := {}
	for s in joined:
		teams[s.team] = true
	var all_ready := not joined.is_empty() and joined.all(func(s): return s.ready)
	# The race is every player for themselves, so it doesn't need both teams.
	var teams_ok := teams.size() == 2 or Game.is_race()
	if joined.is_empty():
		footer.text = "Press your join button to jump in"
	elif not teams_ok:
		footer.text = "Both teams need at least one player"
	elif not all_ready:
		footer.text = "Waiting for everyone to get ready"
	else:
		footer.text = "Here we go!"

	if all_ready and teams_ok:
		if countdown < 0.0:
			countdown = COUNTDOWN
		var before := ceili(countdown)
		countdown -= delta
		if ceili(countdown) != before and countdown > 0.0:
			Sfx.play("hit", 1.5, -2.0)
		countdown_label.text = str(maxi(1, ceili(countdown)))
		Net.set_lobby_info("countdown", maxi(1, ceili(countdown)))
		if countdown <= 0.0:
			_start()
	else:
		countdown = -1.0
		countdown_label.text = ""
		Net.set_lobby_info("countdown", -1)


func _start() -> void:
	var configs: Array = []
	for i in 4:
		var s: Dictionary = slots[i]
		Game.lobby_state[i] = {"joined": s.joined, "team": s.team, "character": s.character}
		if s.joined:
			configs.append({"slot": i, "team": s.team, "character": s.character, "joy": inputs[i].joy,
				"name": Net.clean_name(cards[i].name_edit.text)})
	# Phones take the slots no local player is using, phone slots first so local devices keep theirs.
	var used := {}
	for c in configs:
		used[c.slot] = true
	var free: Array[int] = []
	for sl in [4, 5, 6, 7, 0, 1, 2, 3]:
		if not used.has(sl):
			free.append(sl)
	var next_slot := 8
	for id in Net.remote_players:
		if free.is_empty():
			free.append(next_slot)
			next_slot += 1
		var p: Dictionary = Net.remote_players[id]
		configs.append({"slot": free.pop_front(), "team": p.team, "character": p.character, "joy": -1, "peer": id, "name": p.name})
	for c in configs:
		c.map = Game.map_id
		c.tags = Game.name_tags
	set_process(false)
	Net.start_remote_match(configs)
	Game.start_match(configs)


func _cycle_map() -> void:
	if countdown >= 0.0:
		return
	Game.cycle_map()
	Net.set_map(Game.map_id)
	Sfx.play("jingle", 1.1, -6.0)
	_refresh_map()


func _toggle_tags() -> void:
	Net.set_name_tags(not Game.name_tags)
	Sfx.play("jingle", 1.3, -8.0)
	_refresh_map()


func _refresh_map() -> void:
	tags_button.text = "Name tags: %s  (N)" % ("ON" if Game.name_tags else "OFF")
	var info := Game.map_info()
	var mode := "Downhill Race" if info.mode == "race" else "Present Heist"
	map_button.text = "<  Map: %s  (%s)  >   Tab / Select" % [info.name, mode]
	sub_label.text = info.blurb
	for i in cards.size():
		_update_card(i)


func _open_debug() -> void:
	get_tree().change_scene_to_file("res://scenes/menu.tscn")


# Clicking anywhere outside a name box, or Escape, finishes typing.
func _input(event: InputEvent) -> void:
	var f := get_viewport().gui_get_focus_owner()
	if not f is LineEdit:
		return
	if event is InputEventMouseButton and event.pressed and not f.get_global_rect().has_point(event.position):
		f.release_focus()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		f.release_focus()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F1:
		_open_debug()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB:
		_cycle_map()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_N:
		_toggle_tags()
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_BACK:
		_cycle_map()
