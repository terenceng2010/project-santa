class_name TouchControls
extends Control

# On-screen controls for phones: a floating move stick on the left, drag anywhere on the right to
# aim, and buttons on the right. Dragging while holding Fire also aims.

const LOOK_SENS := 0.0045
const STICK_RADIUS := 110.0

var input: PlayerInput
var game_match: Node
var _drawn_picker := -2
var _touches := {}
var _stick_origin := Vector2.ZERO
var _stick_pos := Vector2.ZERO
var _stick_index := -1
var _drawn_zoom := false


static func wanted() -> bool:
	if OS.has_feature("web_android") or OS.has_feature("web_ios"):
		return true
	if OS.has_feature("web"):
		# A touchscreen laptop still has a mouse as its main pointer, so it gets mouse and keyboard.
		# Phones and tablets report a coarse main pointer. A first tap still switches to touch.
		return bool(JavaScriptBridge.eval("!!(window.matchMedia && matchMedia('(pointer: coarse)').matches)", true))
	return DisplayServer.is_touchscreen_available()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fit()
	get_viewport().size_changed.connect(_fit)


func _process(_delta: float) -> void:
	if input != null and input.touch_zoom_on != _drawn_zoom:
		_drawn_zoom = input.touch_zoom_on
		queue_redraw()
	var me := _me()
	var pk := (me.picker_index if me.picker_open else -1) if me else -2
	if pk != _drawn_picker or (me and _class_button_shown() != _drawn_class) or _lobby_button_shown() != _drawn_lobby:
		_drawn_picker = pk
		queue_redraw()


func _me() -> Player:
	return game_match.own_player if game_match else null


# The CLASS button shows in the heist while a change is possible: splatted or at the home base.
var _drawn_class := false


func _class_button_shown() -> bool:
	var me := _me()
	return me != null and game_match.class_change_allowed() and (me.dead or me.at_home() or me.picker_open)


# Picker: one big round button per class across the middle of the screen.
func _picker_buttons() -> Array:
	var out := []
	var n := Characters.ORDER.size()
	var gap := minf(170.0, size.x / (n + 0.5))
	for i in n:
		out.append([i, Characters.CLASSES[Characters.ORDER[i]].name, Vector2(size.x * 0.5 + (i - (n - 1) * 0.5) * gap, size.y * 0.42), minf(70.0, gap * 0.45)])
	return out


# LOBBY: a wide button at the bottom middle, only for the room leader once the race is over.
const LOBBY_SIZE := Vector2(300, 84)
var _drawn_lobby := false


func _lobby_button_shown() -> bool:
	return game_match != null and game_match.has_method("can_lead_back_to_lobby") and game_match.can_lead_back_to_lobby()


func _lobby_rect() -> Rect2:
	return Rect2(Vector2(size.x * 0.5 - LOBBY_SIZE.x * 0.5, size.y - LOBBY_SIZE.y - 24), LOBBY_SIZE)


func _fit() -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	queue_redraw()


func _buttons() -> Array:
	var w := size.x
	var h := size.y
	return [
		["fire", "FIRE", Vector2(w - 180, h - 210), 100.0],
		["jump", "JUMP", Vector2(w - 360, h - 110), 70.0],
		["melee", "MELEE", Vector2(w - 370, h - 290), 58.0],
		["zoom", "ZOOM", Vector2(w - 120, h - 420), 58.0],
		["switch", "SWAP", Vector2(w - 520, h - 90), 52.0],
		["interact", "USE", Vector2(w - 270, 120), 52.0],
		["drop", "DROP", Vector2(w - 120, 120), 52.0],
	] + ([["view", "VIEW", Vector2(w - 420, 120), 52.0]] if Game.is_race() else []) \
		+ ([["class", "CLASS", Vector2(w - 420, 120), 52.0]] if _class_button_shown() else [])


func _button_at(pos: Vector2) -> String:
	for b in _buttons():
		if pos.distance_to(b[2]) <= b[3] * 1.15:
			return b[0]
	return ""


func _input(event: InputEvent) -> void:
	if input == null:
		return
	if event is InputEventScreenTouch:
		var pos: Vector2 = event.position
		var me := _me()
		if event.pressed and me and me.picker_open:
			for pb in _picker_buttons():
				if pos.distance_to(pb[2]) <= pb[3] * 1.1:
					me.picker_choose(pb[0])
					queue_redraw()
					get_viewport().set_input_as_handled()
					return
		if event.pressed and _lobby_button_shown() and _lobby_rect().grow(12).has_point(pos):
			get_viewport().set_input_as_handled()
			game_match.back_to_lobby_after_race()
			return
		if event.pressed:
			var b := _button_at(pos)
			if b == "zoom":
				input.touch_zoom_on = not input.touch_zoom_on
			elif b != "":
				_touches[event.index] = {"role": b, "last": pos}
				input.touch_held[b] = true
				if b == "switch" or b == "melee":
					input.touch_zoom_on = false
			elif pos.x < size.x * 0.4 and _stick_index < 0:
				_touches[event.index] = {"role": "stick", "last": pos}
				_stick_index = event.index
				_stick_origin = pos
				_stick_pos = pos
			else:
				_touches[event.index] = {"role": "look", "last": pos}
		elif _touches.has(event.index):
			var role: String = _touches[event.index].role
			if role == "stick":
				_stick_index = -1
				input.touch_move = Vector2.ZERO
			elif role != "look":
				input.touch_held[role] = false
			_touches.erase(event.index)
		queue_redraw()
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag and _touches.has(event.index):
		var t: Dictionary = _touches[event.index]
		var pos: Vector2 = event.position
		if t.role == "stick":
			var off := (pos - _stick_origin).limit_length(STICK_RADIUS)
			_stick_pos = _stick_origin + off
			input.touch_move = Vector2(off.x, -off.y) / STICK_RADIUS
		elif t.role == "look" or t.role == "fire":
			var d: Vector2 = pos - t.last
			input.touch_look += Vector2(-d.x, -d.y) * LOOK_SENS
		t.last = pos
		queue_redraw()
		get_viewport().set_input_as_handled()


func _draw() -> void:
	var font := ThemeDB.fallback_font
	_drawn_class = _class_button_shown()
	_drawn_lobby = _lobby_button_shown()
	if _drawn_lobby:
		var r := _lobby_rect()
		draw_rect(r, Color(1, 0.85, 0.3, 0.9))
		draw_rect(r, Color(0, 0, 0, 0.8), false, 3.0)
		var label := "BACK TO LOBBY"
		var lw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_CENTER, -1, 28).x
		draw_string(font, r.get_center() + Vector2(-lw * 0.5, 10), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color(0, 0, 0, 0.95))
	var me := _me()
	if me and me.picker_open:
		for pb in _picker_buttons():
			var cur: bool = Characters.ORDER[pb[0]] == me.char_id
			var sel: bool = pb[0] == me.picker_index
			draw_circle(pb[2], pb[3], Color(1, 0.9, 0.4, 0.9) if sel else Color(1, 1, 1, 0.7 if cur else 0.5))
			draw_arc(pb[2], pb[3], 0, TAU, 40, Color(0, 0, 0, 0.8), 3.0)
			var tw := font.get_string_size(pb[1], HORIZONTAL_ALIGNMENT_CENTER, -1, 20).x
			draw_string(font, pb[2] + Vector2(-tw * 0.5, 7), pb[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(0, 0, 0, 0.95))
	for b in _buttons():
		var held: bool = input != null and (input.touch_held.get(b[0], false) or (b[0] == "zoom" and input.touch_zoom_on))
		draw_circle(b[2], b[3], Color(1, 1, 1, 0.75 if held else 0.45))
		draw_arc(b[2], b[3], 0, TAU, 40, Color(0, 0, 0, 0.7), 3.0)
		var fs := 26 if b[3] > 60.0 else 20
		var tw := font.get_string_size(b[1], HORIZONTAL_ALIGNMENT_CENTER, -1, fs).x
		draw_string(font, b[2] + Vector2(-tw * 0.5, fs * 0.35), b[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.95))
	if _stick_index >= 0:
		draw_circle(_stick_origin, STICK_RADIUS, Color(1, 1, 1, 0.25))
		draw_arc(_stick_origin, STICK_RADIUS, 0, TAU, 48, Color(0, 0, 0, 0.6), 3.0)
		draw_circle(_stick_pos, 45.0, Color(1, 1, 1, 0.7))
		draw_arc(_stick_pos, 45.0, 0, TAU, 32, Color(0, 0, 0, 0.7), 3.0)
	else:
		var hint := Vector2(200, size.y - 200)
		draw_arc(hint, STICK_RADIUS, 0, TAU, 48, Color(0, 0, 0, 0.35), 3.0)
		draw_string(font, hint + Vector2(-40, 8), "MOVE", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0, 0, 0, 0.6))
