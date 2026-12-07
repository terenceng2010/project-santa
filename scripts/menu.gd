extends Control

const CONTROLS := """Keyboard left:  WASD move, mouse look, left click / F fire, Space jump, Q / wheel / 1-4 weapon, V / middle click melee, E interact, G drop present
Keyboard right: IJKL move, arrow keys look, Enter / Numpad 0 / slash fire, H jump, U weapon, N melee, O interact, Y drop present
Gamepad:        left stick move, right stick look, RT / RB fire, A jump, Y / LB weapon, R3 melee, X interact, B drop present, Start pause
Esc pauses. Santa + Reindeer on the same team: stand close and press interact to form the sleigh."""

var rows: Array = []
var status_label: Label
var stats_page: Control
var _pad_prev := {}


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var bg := ColorRect.new()
	bg.color = Color(0.04, 0.07, 0.16)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	add_child(margin)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	margin.add_child(v)

	var title := Label.new()
	title.text = "PROJECT SANTA - Debug setup"
	title.add_theme_font_size_override("font_size", 48)
	title.add_theme_color_override("font_color", Color(1, 0.85, 0.4))
	v.add_child(title)
	var sub := Label.new()
	sub.text = "Grab presents from under the Christmas tree and carry them home. You can raid the other team's home too. Most presents at home after 5 minutes wins."
	sub.add_theme_font_size_override("font_size", 20)
	v.add_child(sub)

	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 10)
	v.add_child(grid)
	for h in ["Join", "Player / controls", "Team", "Character", "About"]:
		var l := Label.new()
		l.text = h
		l.add_theme_color_override("font_color", Color(0.7, 0.8, 1))
		grid.add_child(l)

	var defaults := [[true, 0, "santa"], [true, 1, "penguin"], [false, 0, "reindeer"], [false, 1, "snowman"]]
	for slot in 4:
		var join := CheckBox.new()
		join.button_pressed = defaults[slot][0]
		grid.add_child(join)
		var dev := Label.new()
		dev.text = "P%d  %s" % [slot + 1, Game.DEVICE_NAMES[slot]]
		grid.add_child(dev)
		var team := OptionButton.new()
		for t in Game.TEAM_NAMES:
			team.add_item(t)
		team.selected = defaults[slot][1]
		grid.add_child(team)
		var ch := OptionButton.new()
		for id in Characters.ORDER:
			ch.add_item(Characters.CLASSES[id].name)
		ch.selected = Characters.ORDER.find(defaults[slot][2])
		grid.add_child(ch)
		var about := Label.new()
		about.custom_minimum_size.x = 520
		about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		grid.add_child(about)
		var row := {"join": join, "team": team, "char": ch, "about": about, "dev": dev}
		rows.append(row)
		ch.item_selected.connect(func(_i): _refresh())
		join.toggled.connect(func(_b): _refresh())

	var start := Button.new()
	start.text = "  START MATCH  "
	start.add_theme_font_size_override("font_size", 28)
	start.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	start.pressed.connect(_start)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 20)
	v.add_child(buttons)
	buttons.add_child(start)
	var stats_btn := Button.new()
	stats_btn.text = "  Weapons & characters  "
	stats_btn.add_theme_font_size_override("font_size", 22)
	stats_btn.pressed.connect(func(): stats_page.visible = true)
	buttons.add_child(stats_btn)
	var lobby_btn := Button.new()
	lobby_btn.text = "  Back to character select  "
	lobby_btn.add_theme_font_size_override("font_size", 22)
	lobby_btn.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/lobby.tscn"))
	buttons.add_child(lobby_btn)
	status_label = Label.new()
	status_label.add_theme_color_override("font_color", Color(1, 0.6, 0.5))
	v.add_child(status_label)
	var help := Label.new()
	help.text = CONTROLS
	help.add_theme_font_size_override("font_size", 16)
	v.add_child(help)
	stats_page = _build_stats_page()
	add_child(stats_page)
	_refresh()


func _refresh() -> void:
	var pads := Input.get_connected_joypads()
	for slot in 4:
		var r: Dictionary = rows[slot]
		var id: String = Characters.ORDER[r.char.selected]
		var c: Dictionary = Characters.CLASSES[id]
		var wnames: Array = c.weapons.map(func(w): return Characters.WEAPONS[w].name)
		r.about.text = "%s  |  HP %d, speed %.1f  |  %s" % [c.blurb, int(c.hp), c.speed, ", ".join(wnames)]
		if slot >= 2:
			var connected := pads.size() > slot - 2
			r.dev.text = "P%d  %s%s" % [slot + 1, Game.DEVICE_NAMES[slot], "" if connected else " (not connected)"]


func _process(_delta: float) -> void:
	# Gamepads can join (A) and start (Start) without touching the mouse.
	var pads := Input.get_connected_joypads()
	for i in mini(pads.size(), 2):
		var joy: int = pads[i]
		var a := Input.is_joy_button_pressed(joy, JOY_BUTTON_A)
		var st := Input.is_joy_button_pressed(joy, JOY_BUTTON_START)
		var y := Input.is_joy_button_pressed(joy, JOY_BUTTON_Y)
		var row: Dictionary = rows[i + 2]
		if a and not _pad_prev.get(str(joy) + "a", false):
			row.join.button_pressed = not row.join.button_pressed
		if y and not _pad_prev.get(str(joy) + "y", false):
			row.char.selected = (row.char.selected + 1) % Characters.ORDER.size()
			_refresh()
		if st and not _pad_prev.get(str(joy) + "s", false):
			_start()
		_pad_prev[str(joy) + "a"] = a
		_pad_prev[str(joy) + "y"] = y
		_pad_prev[str(joy) + "s"] = st


func _start() -> void:
	var pads := Input.get_connected_joypads()
	var configs: Array = []
	for slot in 4:
		var r: Dictionary = rows[slot]
		if not r.join.button_pressed:
			continue
		var joy := -1
		if slot >= 2:
			if pads.size() <= slot - 2:
				status_label.text = "P%d needs gamepad %d connected (or untick Join)." % [slot + 1, slot - 1]
				return
			joy = pads[slot - 2]
		configs.append({"slot": slot, "team": r.team.selected, "character": Characters.ORDER[r.char.selected], "joy": joy})
	var teams := {}
	for c in configs:
		teams[c.team] = true
	if teams.size() < 2:
		status_label.text = "Both teams need at least one player."
		return
	Game.menu_scene = "res://scenes/menu.tscn"
	Game.start_match(configs)


func _build_stats_page() -> Control:
	var page := PanelContainer.new()
	page.set_anchors_preset(Control.PRESET_FULL_RECT)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.05, 0.12, 1.0)
	page.add_theme_stylebox_override("panel", style)
	page.visible = false
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	page.add_child(margin)
	var scroll := ScrollContainer.new()
	margin.add_child(scroll)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 12)
	scroll.add_child(v)

	var back := Button.new()
	back.text = "  Back  "
	back.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	back.pressed.connect(func(): page.visible = false)
	v.add_child(back)

	v.add_child(_heading("Characters"))
	var crow: Array = []
	for id in Characters.ORDER:
		var c: Dictionary = Characters.CLASSES[id]
		var extras: Array[String] = []
		if c.get("double_jump", false):
			extras.append("double jump")
		if c.get("glide", false):
			extras.append("glides (hold jump in air)")
		if c.get("ice_slide", false):
			extras.append("belly-slides on ice")
		var mw: Dictionary = {}
		for wid in c.weapons:
			if Characters.WEAPONS[wid].get("melee", false):
				mw = Characters.WEAPONS[wid]
		crow.append([c.name, str(int(c.hp)), "%.1f" % c.speed, "%.1f" % c.jump, "%.2fx" % c.swim,
			"%.2f x %.1f m" % [c.radius * 2.0, c.height], "%s %d" % [mw.get("name", "-"), int(mw.get("damage", 0))], ", ".join(extras)])
	v.add_child(_table(["Character", "HP", "Speed m/s", "Jump", "Swim", "Hitbox (w x h)", "Melee", "Special"], crow))

	v.add_child(_heading("Weapons"))
	var wrow: Array = []
	for id in Characters.WEAPONS:
		var w: Dictionary = Characters.WEAPONS[id]
		var users: Array[String] = []
		for cid in Characters.ORDER:
			if id in Characters.CLASSES[cid].weapons:
				users.append(Characters.CLASSES[cid].name)
		var rate := 1.0 / float(w.interval)
		var per_shot := float(w.damage) * int(w.pellets)
		var kind := "Projectile" if w.projectile else "Hitscan"
		if w.get("melee", false):
			kind = "Melee"
		if w.get("splash", 0.0) > 0.0:
			kind += ", splash %.1f m" % w.splash
		if w.get("heal", false):
			kind += ", heals team"
		var reach := ("%d m" % int(w.range)) if w.has("range") else ("%d m/s" % int(w.speed))
		if w.has("falloff"):
			reach = "weaker past %d m" % int(w.falloff[0])
		var ammo_s := str(w.ammo) if w.has("ammo") else "unlimited"
		var dmg := ("%d x %d" % [int(w.damage), int(w.pellets)]) if int(w.pellets) > 1 else str(int(w.damage))
		var z := Characters.zoom_of(id)
		var zoom_s := "-" if z <= 1.0 else ("%.1fx%s" % [z, " scope" if z >= Characters.SCOPE_ZOOM else ""])
		wrow.append([w.name, w.get("role", ""), ", ".join(users), dmg, "%.1f/s" % rate, str(int(per_shot * rate)), kind, reach, ammo_s, zoom_s])
	v.add_child(_table(["Weapon", "Role", "Used by", "Damage", "Fire rate", "DPS", "Type", "Range / speed", "Ammo", "Zoom"], wrow))

	var note := Label.new()
	note.text = "Every weapon has a small ammo pool that refills while you stand in your home base, and fully on respawn. Firing an empty weapon switches to one that's loaded. Melee (quick-melee button) is always available; a present carrier's melee also shoves the enemy back. Hold the zoom button to zoom in: the rifle and crossbow get a sniper scope, other guns a lighter zoom. Zooming slows you down and tightens your aim. Tune numbers in scripts/characters.gd."
	note.add_theme_color_override("font_color", Color(0.7, 0.8, 1))
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size.x = 1100
	v.add_child(note)
	return page


func _heading(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 30)
	l.add_theme_color_override("font_color", Color(1, 0.85, 0.4))
	return l


func _table(headers: Array, rows_data: Array) -> GridContainer:
	var g := GridContainer.new()
	g.columns = headers.size()
	g.add_theme_constant_override("h_separation", 26)
	g.add_theme_constant_override("v_separation", 6)
	for h in headers:
		var l := Label.new()
		l.text = h
		l.add_theme_color_override("font_color", Color(0.7, 0.8, 1))
		g.add_child(l)
	for r in rows_data:
		for cell in r:
			var l := Label.new()
			l.text = str(cell)
			g.add_child(l)
	return g