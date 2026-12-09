extends Control

# Character select on a phone (or a --client copy): pick a character and team, then ready up.
# The host starts the match once everyone, local and remote, is ready.

var status: Label
var map_label: Label
var name_label: Label
var tagline: Label
var stats_label: Label
var team_buttons: Array[Button] = []
var ready_button: Button
var players_label: Label
var retry: Button
var preview_root: Node3D
var _model: Node3D
var _model_key := ""
var _t := 0.0


func _ready() -> void:
	name = "ClientLobby"
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_ui()
	Net.lobby_changed.connect(_refresh)
	Net.joined.connect(_refresh)
	Net.connection_lost.connect(_refresh)
	if not Net.is_client():
		_connect()
	_refresh()


func _connect() -> void:
	var addr := Net.client_address_from_cmdline()
	if addr == "":
		addr = Net.web_host_address()
	Net.join(addr)


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.07, 0.16)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var root := HBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 30)
	root.offset_left = 40
	root.offset_right = -40
	root.offset_top = 30
	root.offset_bottom = -30
	add_child(root)

	var holder := SubViewportContainer.new()
	holder.stretch = true
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.size_flags_stretch_ratio = 0.9
	root.add_child(holder)
	var sv := SubViewport.new()
	sv.own_world_3d = true
	sv.transparent_bg = true
	holder.add_child(sv)
	preview_root = Node3D.new()
	sv.add_child(preview_root)
	var cam := Camera3D.new()
	cam.fov = 35.0
	sv.add_child(cam)
	cam.look_at_from_position(Vector3(0, 1.6, 5.2), Vector3(0, 1.0, 0), Vector3.UP)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-40, 30, 0)
	sv.add_child(light)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.6, 0.65, 0.8)
	sv.add_child(env)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 14)
	root.add_child(col)

	var title := Label.new()
	title.text = "PROJECT SANTA"
	title.add_theme_font_size_override("font_size", 54)
	title.add_theme_color_override("font_color", Color(1, 0.85, 0.3))
	col.add_child(title)
	map_label = Label.new()
	map_label.add_theme_font_size_override("font_size", 22)
	map_label.add_theme_color_override("font_color", Color(0.6, 0.95, 1.0))
	map_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(map_label)
	status = Label.new()
	status.add_theme_font_size_override("font_size", 22)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(status)
	retry = _button("Try again", 28)
	retry.pressed.connect(_connect)
	col.add_child(retry)

	var pick := HBoxContainer.new()
	pick.add_theme_constant_override("separation", 12)
	col.add_child(pick)
	var prev := _button("<", 44)
	prev.custom_minimum_size = Vector2(110, 100)
	prev.pressed.connect(_cycle.bind(-1))
	pick.add_child(prev)
	name_label = Label.new()
	name_label.add_theme_font_size_override("font_size", 50)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pick.add_child(name_label)
	var nxt := _button(">", 44)
	nxt.custom_minimum_size = Vector2(110, 100)
	nxt.pressed.connect(_cycle.bind(1))
	pick.add_child(nxt)

	tagline = Label.new()
	tagline.add_theme_font_size_override("font_size", 22)
	tagline.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(tagline)
	stats_label = Label.new()
	stats_label.add_theme_font_size_override("font_size", 19)
	stats_label.add_theme_color_override("font_color", Color(0.75, 0.8, 0.9))
	stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(stats_label)

	var teams := HBoxContainer.new()
	teams.add_theme_constant_override("separation", 12)
	col.add_child(teams)
	for t in 2:
		var b := _button("%s TEAM" % Game.TEAM_NAMES[t].to_upper(), 30)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 90
		b.pressed.connect(_set_team.bind(t))
		teams.add_child(b)
		team_buttons.append(b)

	ready_button = _button("READY", 40)
	ready_button.custom_minimum_size.y = 110
	ready_button.pressed.connect(_toggle_ready)
	col.add_child(ready_button)

	players_label = Label.new()
	players_label.add_theme_font_size_override("font_size", 18)
	players_label.add_theme_color_override("font_color", Color(0.7, 0.75, 0.9))
	players_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(players_label)


func _button(text: String, font_size: int) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", font_size)
	b.focus_mode = Control.FOCUS_NONE
	return b


func _cycle(dir: int) -> void:
	if Net.my_choice.ready:
		return
	var i := Characters.ORDER.find(Net.my_choice.character)
	Net.my_choice.character = Characters.ORDER[posmod(i + dir, Characters.ORDER.size())]
	Net.send_choice()
	_refresh()


func _set_team(t: int) -> void:
	if Net.my_choice.ready:
		return
	Net.my_choice.team = t
	Net.send_choice()
	_refresh()


func _toggle_ready() -> void:
	Net.my_choice.ready = not Net.my_choice.ready
	Net.send_choice()
	_refresh()


func _connected() -> bool:
	return Net.is_client() and multiplayer.multiplayer_peer != null \
		and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func _refresh() -> void:
	var c: Dictionary = Characters.CLASSES[Net.my_choice.character]
	var ready: bool = Net.my_choice.ready
	name_label.text = c.name
	tagline.text = c.tagline
	var names: Array = c.weapons.map(func(w): return Characters.WEAPONS[w].name)
	stats_label.text = "HP %d    Speed %.1f\n%s" % [int(c.hp), c.speed, ", ".join(names)]
	var info := Game.map_info()
	map_label.text = "Map: %s (%s). %s" % [info.name, "Downhill Race" if info.mode == "race" else "Present Heist", info.blurb]
	for t in 2:
		var b := team_buttons[t]
		b.text = ("%s COLOUR" if info.mode == "race" else "%s TEAM") % Game.TEAM_NAMES[t].to_upper()
		var tc: Color = Game.TEAM_COLORS[t]
		var on: bool = Net.my_choice.team == t
		var sb := StyleBoxFlat.new()
		sb.bg_color = tc if on else tc.darkened(0.7)
		sb.set_corner_radius_all(10)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", sb)
		b.add_theme_stylebox_override("pressed", sb)
	ready_button.text = "READY!  (tap to change)" if ready else "READY"
	ready_button.modulate = Color(0.5, 1, 0.6) if ready else Color.WHITE
	var connected := _connected()
	retry.visible = not Net.is_client() and not Net.reconnecting()
	if connected:
		status.text = "Connected. Waiting for everyone to be ready..." if ready else "Connected to the host. Pick your character and team."
	else:
		status.text = Net.status_text
	var lines: Array[String] = []
	for id in Net.remote_players:
		var p: Dictionary = Net.remote_players[id]
		var me: bool = id == multiplayer.get_unique_id()
		lines.append("%s%s: %s, %s%s" % [p.name, " (you)" if me else "", Characters.CLASSES[p.character].name, Game.TEAM_NAMES[p.team], "  READY" if p.ready else ""])
	players_label.text = "Phones in the lobby:\n" + "\n".join(lines) if not lines.is_empty() else ""
	if _iphone_in_browser():
		players_label.text += "\n\nTip: for full screen on iPhone, tap Share, then Add to Home Screen, and open the game from there."
	var key: String = Net.my_choice.character + str(Net.my_choice.team)
	if key != _model_key:
		_model_key = key
		if _model:
			_model.queue_free()
		_model = ModelBuilder.build(Net.my_choice.character, Game.TEAM_COLORS[Net.my_choice.team])
		preview_root.add_child(_model)


func _iphone_in_browser() -> bool:
	if not OS.has_feature("web_ios"):
		return false
	return JavaScriptBridge.eval("navigator.standalone === true", true) != true


func _process(delta: float) -> void:
	_t += delta
	if _model:
		_model.rotation.y = _t * 0.7
	status.modulate.a = 1.0 if _connected() else 0.6 + 0.4 * absf(sin(_t * 3.0))
