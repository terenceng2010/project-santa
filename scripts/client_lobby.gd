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
var name_edit: LineEdit
var code_row: HBoxContainer
var code_edit: LineEdit
var start_button: Button
var build_label: Label
var leader_row: HBoxContainer
var map_cycle: Button
var tags_button: Button
var preview_root: Node3D
var _model: Node3D
var _model_key := ""
var _t := 0.0
# Sends the name shortly after typing stops, so nobody has to press Enter.
var _name_t := -1.0


func _ready() -> void:
	name = "ClientLobby"
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_build_ui()
	build_label = BuildInfo.add_build_label(self)
	Net.lobby_changed.connect(_refresh)
	Net.joined.connect(_refresh)
	Net.connection_lost.connect(_refresh)
	if not Net.is_client():
		_connect()
	_refresh()


func _connect() -> void:
	if Net.refused_kind == "version" and OS.has_feature("web"):
		JavaScriptBridge.eval("location.reload()", true)
		return
	if code_edit and code_edit.text.strip_edges() != "":
		Net.join_code = code_edit.text.strip_edges().to_upper()
		Net.save_setting("code", Net.join_code)
	Net.join(Net.default_server_url())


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

	# The right-hand column scrolls, so nothing falls off the bottom of a short window or a phone.
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 14)
	scroll.add_child(col)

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

	# Online friends type a name (and the join code, if the server has one).
	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 10)
	col.add_child(name_row)
	var nl := Label.new()
	nl.text = "Name"
	nl.add_theme_font_size_override("font_size", 24)
	name_row.add_child(nl)
	name_edit = _line_edit(Net.my_name, "Your name", Net.NAME_MAX)
	name_edit.text_submitted.connect(func(_t): name_edit.release_focus())
	name_edit.focus_exited.connect(_name_changed)
	name_edit.text_changed.connect(func(_t): _name_t = 0.6)
	name_edit.gui_input.connect(_prompt_on_touch.bind(name_edit, "Your name"))
	name_row.add_child(name_edit)
	code_row = HBoxContainer.new()
	code_row.add_theme_constant_override("separation", 10)
	code_row.visible = false
	col.add_child(code_row)
	var cl := Label.new()
	cl.text = "Join code"
	cl.add_theme_font_size_override("font_size", 24)
	code_row.add_child(cl)
	code_edit = _line_edit(Net.join_code, "From the host", 12)
	code_edit.text_submitted.connect(func(_t): _connect())
	code_edit.gui_input.connect(_prompt_on_touch.bind(code_edit, "Join code"))
	code_row.add_child(code_edit)
	var join_btn := _button("Join", 26)
	join_btn.pressed.connect(_connect)
	code_row.add_child(join_btn)

	var pick := HBoxContainer.new()
	pick.add_theme_constant_override("separation", 12)
	col.add_child(pick)
	var prev := _button("<", 44)
	prev.custom_minimum_size = Vector2(110, 80)
	prev.pressed.connect(_cycle.bind(-1))
	pick.add_child(prev)
	name_label = Label.new()
	name_label.add_theme_font_size_override("font_size", 50)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pick.add_child(name_label)
	var nxt := _button(">", 44)
	nxt.custom_minimum_size = Vector2(110, 80)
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
		b.custom_minimum_size.y = 70
		b.pressed.connect(_set_team.bind(t))
		teams.add_child(b)
		team_buttons.append(b)

	ready_button = _button("READY", 40)
	ready_button.custom_minimum_size.y = 80
	ready_button.pressed.connect(_toggle_ready)
	col.add_child(ready_button)
	# Room leader controls (dedicated server), right under READY in one row: map / mode, name tags, start.
	leader_row = HBoxContainer.new()
	leader_row.add_theme_constant_override("separation", 12)
	leader_row.visible = false
	col.add_child(leader_row)
	map_cycle = _button("MAP / MODE", 20)
	map_cycle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_cycle.size_flags_stretch_ratio = 1.3
	map_cycle.custom_minimum_size.y = 64
	map_cycle.pressed.connect(Net.request_map.bind(1))
	leader_row.add_child(map_cycle)
	tags_button = _button("NAME TAGS: ON", 20)
	tags_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tags_button.size_flags_stretch_ratio = 0.7
	tags_button.custom_minimum_size.y = 64
	tags_button.pressed.connect(func(): Net.request_tags(not bool(Net.lobby_info.get("tags", true))))
	leader_row.add_child(tags_button)
	start_button = _button("START", 24)
	start_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	start_button.size_flags_stretch_ratio = 1.3
	start_button.custom_minimum_size.y = 64
	start_button.pressed.connect(Net.request_start)
	start_button.visible = false
	leader_row.add_child(start_button)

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


func _line_edit(text: String, placeholder: String, max_len: int) -> LineEdit:
	var e := LineEdit.new()
	e.text = text
	e.placeholder_text = placeholder
	e.max_length = max_len
	e.custom_minimum_size = Vector2(320, 56)
	e.add_theme_font_size_override("font_size", 26)
	e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return e


# Phone browsers don't raise their keyboard for the game canvas, so a tap asks with the browser's own box.
func _prompt_on_touch(event: InputEvent, edit: LineEdit, question: String) -> void:
	if not (OS.has_feature("web") and event is InputEventScreenTouch and event.pressed):
		return
	var v = JavaScriptBridge.eval("prompt(%s, %s)" % [JSON.stringify(question), JSON.stringify(edit.text)], true)
	if v is String:
		edit.text = v.substr(0, edit.max_length)
		edit.release_focus()
		if edit == name_edit:
			_name_changed()
		else:
			_connect()


func _name_changed() -> void:
	var n := Net.clean_name(name_edit.text)
	name_edit.text = n
	if n == Net.my_name:
		return
	Net.my_name = n
	Net.save_setting("name", n)
	Net.send_choice()


func _cycle(dir: int) -> void:
	_name_changed()
	if Net.my_choice.ready:
		return
	var i := Characters.ORDER.find(Net.my_choice.character)
	Net.my_choice.character = Characters.ORDER[posmod(i + dir, Characters.ORDER.size())]
	Net.send_choice()
	_refresh()


func _set_team(t: int) -> void:
	_name_changed()
	if Net.my_choice.ready:
		return
	Net.my_choice.team = t
	Net.send_choice()
	_refresh()


func _toggle_ready() -> void:
	_name_changed()
	Net.my_choice.ready = not Net.my_choice.ready
	Net.send_choice()
	_refresh()


func _connected() -> bool:
	return Net.is_client() and multiplayer.multiplayer_peer != null \
		and multiplayer.multiplayer_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


func _refresh() -> void:
	# A lobby update can land after this screen has been swapped out for the match.
	if not is_inside_tree():
		return
	var c: Dictionary = Characters.CLASSES[Net.my_choice.character]
	var ready: bool = Net.my_choice.ready
	name_label.text = c.name
	tagline.text = c.tagline
	var names: Array = c.weapons.map(func(w): return Characters.WEAPONS[w].name)
	stats_label.text = "HP %d    Speed %.1f\n%s" % [int(c.hp), c.speed, ", ".join(names)]
	var mi := Game.map_info()
	map_label.text = "Map: %s (%s). %s\nName tags over players: %s" % [mi.name, "Downhill Race" if mi.mode == "race" else "Present Heist", mi.blurb, "on" if Net.lobby_info.get("tags", true) else "off"]
	for t in 2:
		var b := team_buttons[t]
		b.text = ("%s COLOUR" if mi.mode == "race" else "%s TEAM") % Game.TEAM_NAMES[t].to_upper()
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
	retry.visible = not Net.is_client() and not Net.reconnecting() and (not Net.refused or Net.refused_kind == "version")
	retry.text = "Reload page" if Net.refused_kind == "version" and OS.has_feature("web") else "Try again"
	code_row.visible = Net.refused and Net.refused_kind == "code"
	var info: Dictionary = Net.lobby_info
	var host_build: String = info.get("build", "") if connected else ""
	build_label.text = "this page: %s%s" % [BuildInfo.label(), "\nhost: %s" % host_build if host_build != "" else ""]
	var my_entry: Dictionary = Net.remote_players.get(multiplayer.get_unique_id(), {}) if connected else {}
	var leading: bool = connected and my_entry.get("leader", false) and not info.get("in_match", false)
	start_button.visible = leading
	start_button.disabled = not info.get("teams_ok", true)
	start_button.text = "START THE MATCH" if not start_button.disabled else "START: needs both teams"
	var cur := Game.map_info()
	map_cycle.text = "MAP / MODE: %s (%s)" % [cur.name, "Race" if cur.mode == "race" else "Heist"]
	leader_row.visible = leading
	tags_button.text = "NAME TAGS: %s" % ("ON" if info.get("tags", true) else "OFF")
	var leader_name := ""
	for id in Net.remote_players:
		if Net.remote_players[id].get("leader", false):
			leader_name = Net.remote_players[id].name
	if connected:
		if info.get("in_match", false):
			status.text = "A match is running. You'll join the next one."
		elif int(info.get("countdown", -1)) > 0:
			status.text = "Starting in %d..." % int(info.countdown)
		elif leading and not info.get("teams_ok", true):
			status.text = "The heist needs someone on each team before you can start."
		elif leading:
			status.text = "You run the room: press START when everyone's set."
		elif info.get("dedicated", false) and leader_name != "":
			status.text = "Waiting for %s to start the match%s" % [leader_name, "" if ready else ". Pick your character and team."]
		elif ready:
			status.text = "Connected. Waiting for everyone to be ready..."
		else:
			status.text = "Connected. Pick your character and team."
	else:
		status.text = Net.status_text
	var lines: Array[String] = []
	for id in Net.remote_players:
		var p: Dictionary = Net.remote_players[id]
		var me: bool = id == multiplayer.get_unique_id()
		var ping: int = p.get("ping", -1)
		lines.append("%s%s%s: %s, %s%s%s" % ["* " if p.get("leader", false) else "", p.name, " (you)" if me else "", Characters.CLASSES[p.character].name, Game.TEAM_NAMES[p.team], "  READY" if p.ready else "", "  %d ms" % ping if ping >= 0 else ""])
	var heading := "In the lobby (* runs the room):" if info.get("dedicated", false) else "Joined from other devices:"
	players_label.text = heading + "\n" + "\n".join(lines) if not lines.is_empty() else ""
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
	if _name_t > 0.0:
		_name_t -= delta
		if _name_t <= 0.0:
			_name_changed()
	if _model:
		_model.rotation.y = _t * 0.7
	status.modulate.a = 1.0 if _connected() else 0.6 + 0.4 * absf(sin(_t * 3.0))
