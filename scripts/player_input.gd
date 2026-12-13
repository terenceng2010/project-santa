class_name PlayerInput
extends RefCounted

enum Kind { KB_LEFT, KB_RIGHT, PAD, TOUCH, NET }

const MOUSE_SENS := 0.0025
const KEY_TURN := 2.6
const PAD_TURN := 3.2
const DEADZONE := 0.2

var kind: Kind
var joy := -1
var _prev := {}
var _edge := {}
# Lets tests hold buttons without a real device.
var forced := {}
# TOUCH: written by the on-screen controls. Look is accumulated radians.
var touch_held := {}
var touch_move := Vector2.ZERO
var touch_look := Vector2.ZERO
# Thumbs are busy enough on a phone, so zoom is a tap toggle there.
var touch_zoom_on := false
# NET: the latest packet from a remote client. Presses are latched until the next poll.
var net_move := Vector2.ZERO
var net_yaw := 0.0
var net_pitch := 0.0
var net_has_aim := false
var _net_held := {}
var _net_pressed := {}
var _net_frame := {}
# NET on the host: commands queued in arrival order, one used per physics tick so the host moves
# the player exactly as the client predicted. last_seq goes back to the client in snapshots.
var net_cmds: Array = []
var last_seq := -1
var view_ms := 0
const MAX_BACKLOG := 8


static func for_slot(slot: int, joy_id: int) -> PlayerInput:
	var pi := PlayerInput.new()
	match slot:
		0: pi.kind = Kind.KB_LEFT
		1: pi.kind = Kind.KB_RIGHT
		_:
			pi.kind = Kind.PAD
			pi.joy = joy_id
	return pi


func poll() -> void:
	if kind == Kind.NET:
		_take_cmd()
		for a in Net.BUTTONS:
			_net_frame[a] = _net_held.get(a, false) or _net_pressed.get(a, false)
		_net_pressed.clear()
	for a in ["jump", "switch", "interact", "drop", "melee", "w1", "w2", "w3", "w4", "zoom", "left", "right", "up", "down", "confirm", "leave", "info", "class"]:
		var now := _held(a)
		_edge[a] = now and not _prev.get(a, false)
		_prev[a] = now


func held(action: String) -> bool:
	return _prev.get(action, false)


func just(action: String) -> bool:
	return _edge.get(action, false)


func drop_key_name() -> String:
	match kind:
		Kind.TOUCH, Kind.NET: return "Drop"
		Kind.KB_LEFT: return "G"
		Kind.KB_RIGHT: return "Y"
		_: return "B"


func class_key_name() -> String:
	match kind:
		Kind.TOUCH, Kind.NET: return "CLASS"
		Kind.KB_LEFT: return "B"
		Kind.KB_RIGHT: return ","
		_: return "D-pad down"


func picker_keys_hint() -> String:
	match kind:
		Kind.TOUCH, Kind.NET: return "Tap a class to pick it, CLASS to close"
		Kind.KB_LEFT: return "A / D to choose, Space to confirm, B to close"
		Kind.KB_RIGHT: return "J / L to choose, H to confirm, comma to close"
		_: return "D-pad to choose, A to confirm, B to close"


func zoom_key_name() -> String:
	match kind:
		Kind.TOUCH, Kind.NET: return "Zoom"
		Kind.KB_LEFT: return "Right mouse"
		Kind.KB_RIGHT: return "M"
		_: return "LT"


func interact_key_name() -> String:
	match kind:
		Kind.TOUCH, Kind.NET: return "Use"
		Kind.KB_LEFT: return "E"
		Kind.KB_RIGHT: return "O"
		_: return "X"


# Camera view toggle (race: chase camera / first person). Purely local, so it reads this device
# directly rather than going through the networked buttons.
var _view_prev := false


func view_toggled() -> bool:
	var now := false
	match kind:
		Kind.KB_LEFT: now = _key(KEY_T)
		Kind.KB_RIGHT: now = _key(KEY_P)
		Kind.PAD: now = joy >= 0 and Input.is_joy_button_pressed(joy, JOY_BUTTON_DPAD_UP)
		Kind.TOUCH: now = touch_held.get("view", false)
	var edge := now and not _view_prev
	_view_prev = now
	return edge


func view_key_name() -> String:
	match kind:
		Kind.KB_LEFT: return "T"
		Kind.KB_RIGHT: return "P"
		Kind.PAD: return "D-pad up"
	return "VIEW"


func _key(k: Key) -> bool:
	return Input.is_physical_key_pressed(k)


func _held(action: String) -> bool:
	if forced.has(action):
		return forced[action]
	if kind == Kind.NET:
		return _net_frame.get(action, false)
	if kind == Kind.TOUCH:
		if action == "zoom":
			return touch_zoom_on
		return touch_held.get(action, false)
	var menu := _menu_held(action)
	if menu >= 0:
		return menu == 1
	match kind:
		Kind.KB_LEFT:
			match action:
				"jump": return _key(KEY_SPACE)
				"switch": return _key(KEY_Q)
				"interact": return _key(KEY_E)
				"drop": return _key(KEY_G)
				"w1": return _key(KEY_1)
				"w2": return _key(KEY_2)
				"w3": return _key(KEY_3)
				"w4": return _key(KEY_4)
				"melee": return _key(KEY_V) or Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE)
				"zoom": return Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) or _key(KEY_C)
				"class": return _key(KEY_B)
		Kind.KB_RIGHT:
			match action:
				"jump": return _key(KEY_H)
				"switch": return _key(KEY_U)
				"interact": return _key(KEY_O)
				"drop": return _key(KEY_Y)
				"melee": return _key(KEY_N) or _key(KEY_KP_1)
				"zoom": return _key(KEY_M) or _key(KEY_KP_2)
				"class": return _key(KEY_COMMA) or _key(KEY_KP_3)
		Kind.PAD:
			if joy < 0:
				return false
			match action:
				"jump": return Input.is_joy_button_pressed(joy, JOY_BUTTON_A)
				"switch": return Input.is_joy_button_pressed(joy, JOY_BUTTON_Y) or Input.is_joy_button_pressed(joy, JOY_BUTTON_LEFT_SHOULDER)
				"interact": return Input.is_joy_button_pressed(joy, JOY_BUTTON_X)
				"drop": return Input.is_joy_button_pressed(joy, JOY_BUTTON_B)
				"melee": return Input.is_joy_button_pressed(joy, JOY_BUTTON_RIGHT_STICK)
				"zoom": return Input.get_joy_axis(joy, JOY_AXIS_TRIGGER_LEFT) > 0.4
				"class": return Input.is_joy_button_pressed(joy, JOY_BUTTON_DPAD_DOWN)
	return false


# Character-select controls. Returns 1/0 for menu actions, -1 for anything else.
func _menu_held(action: String) -> int:
	if not action in ["left", "right", "up", "down", "confirm", "leave", "info"]:
		return -1
	match kind:
		Kind.KB_LEFT:
			match action:
				"left": return int(_key(KEY_A))
				"right": return int(_key(KEY_D))
				"up": return int(_key(KEY_W))
				"down": return int(_key(KEY_S))
				"confirm": return int(_key(KEY_SPACE))
				"leave": return int(_key(KEY_Q))
				"info": return int(_key(KEY_E))
		Kind.KB_RIGHT:
			match action:
				"left": return int(_key(KEY_J))
				"right": return int(_key(KEY_L))
				"up": return int(_key(KEY_I))
				"down": return int(_key(KEY_K))
				"confirm": return int(_key(KEY_H))
				"leave": return int(_key(KEY_U))
				"info": return int(_key(KEY_O))
		Kind.PAD:
			if joy < 0:
				return 0
			var lx := Input.get_joy_axis(joy, JOY_AXIS_LEFT_X)
			var ly := Input.get_joy_axis(joy, JOY_AXIS_LEFT_Y)
			match action:
				"left": return int(lx < -0.6 or Input.is_joy_button_pressed(joy, JOY_BUTTON_DPAD_LEFT))
				"right": return int(lx > 0.6 or Input.is_joy_button_pressed(joy, JOY_BUTTON_DPAD_RIGHT))
				"up": return int(ly < -0.6 or Input.is_joy_button_pressed(joy, JOY_BUTTON_DPAD_UP))
				"down": return int(ly > 0.6 or Input.is_joy_button_pressed(joy, JOY_BUTTON_DPAD_DOWN))
				"confirm": return int(Input.is_joy_button_pressed(joy, JOY_BUTTON_A) or Input.is_joy_button_pressed(joy, JOY_BUTTON_START))
				"leave": return int(Input.is_joy_button_pressed(joy, JOY_BUTTON_B))
				"info": return int(Input.is_joy_button_pressed(joy, JOY_BUTTON_Y))
	return 0


func info_key_name() -> String:
	match kind:
		Kind.TOUCH, Kind.NET: return "Info"
		Kind.KB_LEFT: return "E"
		Kind.KB_RIGHT: return "O"
		_: return "Y"


func confirm_key_name() -> String:
	match kind:
		Kind.TOUCH, Kind.NET: return "Ready"
		Kind.KB_LEFT: return "Space"
		Kind.KB_RIGHT: return "H"
		_: return "A"


func fire() -> bool:
	if forced.has("fire"):
		return forced.fire
	match kind:
		Kind.NET:
			return _net_frame.get("fire", false)
		Kind.TOUCH:
			return touch_held.get("fire", false)
		Kind.KB_LEFT:
			return Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or _key(KEY_F)
		Kind.KB_RIGHT:
			return _key(KEY_ENTER) or _key(KEY_KP_0) or _key(KEY_SLASH)
		Kind.PAD:
			if joy < 0:
				return false
			return Input.get_joy_axis(joy, JOY_AXIS_TRIGGER_RIGHT) > 0.4 or Input.is_joy_button_pressed(joy, JOY_BUTTON_RIGHT_SHOULDER)
	return false


func wheel_switch() -> bool:
	return kind == Kind.KB_LEFT and Game.take_wheel() > 0


# x = strafe right, y = forward.
func move() -> Vector2:
	if forced.has("move"):
		return forced.move
	var v := Vector2.ZERO
	match kind:
		Kind.KB_LEFT:
			v = Vector2(float(_key(KEY_D)) - float(_key(KEY_A)), float(_key(KEY_W)) - float(_key(KEY_S)))
		Kind.KB_RIGHT:
			v = Vector2(float(_key(KEY_L)) - float(_key(KEY_J)), float(_key(KEY_I)) - float(_key(KEY_K)))
		Kind.PAD:
			if joy >= 0:
				v = _stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y)
				v.y = -v.y
		Kind.TOUCH:
			v = touch_move
		Kind.NET:
			v = net_move
	return v.limit_length(1.0)


# Returns (yaw delta, pitch delta) in radians; positive yaw = turn left, positive pitch = look up.
func look(delta: float) -> Vector2:
	match kind:
		Kind.KB_LEFT:
			var m := Game.take_mouse_delta()
			return Vector2(-m.x, -m.y) * MOUSE_SENS
		Kind.KB_RIGHT:
			var t := float(_key(KEY_LEFT)) - float(_key(KEY_RIGHT))
			var p := float(_key(KEY_UP)) - float(_key(KEY_DOWN))
			return Vector2(t * KEY_TURN, p * KEY_TURN * 0.7) * delta
		Kind.PAD:
			if joy >= 0:
				var s := _stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)
				s = s * s.length()
				return Vector2(-s.x * PAD_TURN, -s.y * PAD_TURN * 0.7) * delta
		Kind.TOUCH:
			var l := touch_look
			touch_look = Vector2.ZERO
			return l
	return Vector2.ZERO


func net_push(seq: int, move_v: Vector2, yaw: float, pitch: float, held_mask: int, pressed_mask: int, p_view_ms: int) -> void:
	net_cmds.append([seq, move_v, yaw, pitch, held_mask, pressed_mask, p_view_ms])


# Commands to run this tick. A long hiccup can bunch many up; past a backlog the oldest are folded
# together (keeping every press) so one tick never runs dozens of steps.
func pending() -> int:
	while net_cmds.size() > MAX_BACKLOG:
		var cmd: Array = net_cmds.pop_front()
		net_cmds[0][5] = int(net_cmds[0][5]) | int(cmd[5])
	return net_cmds.size()


func _take_cmd() -> void:
	if net_cmds.is_empty():
		return
	var cmd: Array = net_cmds.pop_front()
	net_apply(cmd[1], cmd[2], cmd[3], cmd[4], cmd[5])
	last_seq = cmd[0]
	view_ms = cmd[6]


func net_apply(move_v: Vector2, yaw: float, pitch: float, held_mask: int, pressed_mask: int) -> void:
	net_move = move_v.limit_length(1.0)
	net_yaw = yaw
	net_pitch = pitch
	net_has_aim = true
	for i in Net.BUTTONS.size():
		var a: String = Net.BUTTONS[i]
		_net_held[a] = held_mask & (1 << i) != 0
		if pressed_mask & (1 << i):
			_net_pressed[a] = true


# Client replay: make edge detection start from the buttons held in the last command the host used.
func net_reset_prev(held_mask: int) -> void:
	for i in Net.BUTTONS.size():
		_prev[Net.BUTTONS[i]] = held_mask & (1 << i) != 0


func net_clear() -> void:
	net_move = Vector2.ZERO
	net_cmds.clear()
	last_seq = -1
	_net_held.clear()
	_net_pressed.clear()


# Client side: packs this device's buttons for the host.
func button_masks() -> Vector2i:
	var held_mask := 0
	var pressed_mask := 0
	for i in Net.BUTTONS.size():
		var a: String = Net.BUTTONS[i]
		var h := fire() if a == "fire" else _held(a)
		if h:
			held_mask |= 1 << i
		if h and not _prev.get("net_" + a, false):
			pressed_mask |= 1 << i
		_prev["net_" + a] = h
	return Vector2i(held_mask, pressed_mask)


func _stick(ax: JoyAxis, ay: JoyAxis) -> Vector2:
	var v := Vector2(Input.get_joy_axis(joy, ax), Input.get_joy_axis(joy, ay))
	if v.length() < DEADZONE:
		return Vector2.ZERO
	return v.normalized() * inverse_lerp(DEADZONE, 1.0, minf(v.length(), 1.0))
