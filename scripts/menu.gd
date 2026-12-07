extends Control

const CONTROLS := """Keyboard left:  WASD move, mouse look, left click / F fire, Space jump, Q / wheel / 1-3 weapon, E interact
Keyboard right: IJKL move, arrow keys look, Enter / Numpad 0 / slash fire, H jump, U weapon, O interact
Gamepad:        left stick move, right stick look, RT / RB fire, A jump, Y / LB weapon, X interact, Start pause
Esc pauses. Santa + Reindeer on the same team: stand close and press interact to form the sleigh."""

var rows: Array = []
var status_label: Label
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
	title.text = "PROJECT SANTA - Present Heist"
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
	v.add_child(start)
	status_label = Label.new()
	status_label.add_theme_color_override("font_color", Color(1, 0.6, 0.5))
	v.add_child(status_label)
	var help := Label.new()
	help.text = CONTROLS
	help.add_theme_font_size_override("font_size", 16)
	v.add_child(help)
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
	Game.start_match(configs)
