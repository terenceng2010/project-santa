class_name PlayerInput
extends RefCounted

enum Kind { KB_LEFT, KB_RIGHT, PAD }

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
	for a in ["jump", "switch", "interact", "drop", "w1", "w2", "w3"]:
		var now := _held(a)
		_edge[a] = now and not _prev.get(a, false)
		_prev[a] = now


func held(action: String) -> bool:
	return _prev.get(action, false)


func just(action: String) -> bool:
	return _edge.get(action, false)


func drop_key_name() -> String:
	match kind:
		Kind.KB_LEFT: return "G"
		Kind.KB_RIGHT: return "Y"
		_: return "B"


func interact_key_name() -> String:
	match kind:
		Kind.KB_LEFT: return "E"
		Kind.KB_RIGHT: return "O"
		_: return "X"


func _key(k: Key) -> bool:
	return Input.is_physical_key_pressed(k)


func _held(action: String) -> bool:
	if forced.has(action):
		return forced[action]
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
		Kind.KB_RIGHT:
			match action:
				"jump": return _key(KEY_H)
				"switch": return _key(KEY_U)
				"interact": return _key(KEY_O)
				"drop": return _key(KEY_Y)
		Kind.PAD:
			if joy < 0:
				return false
			match action:
				"jump": return Input.is_joy_button_pressed(joy, JOY_BUTTON_A)
				"switch": return Input.is_joy_button_pressed(joy, JOY_BUTTON_Y) or Input.is_joy_button_pressed(joy, JOY_BUTTON_LEFT_SHOULDER)
				"interact": return Input.is_joy_button_pressed(joy, JOY_BUTTON_X)
				"drop": return Input.is_joy_button_pressed(joy, JOY_BUTTON_B)
	return false


func fire() -> bool:
	match kind:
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
	return Vector2.ZERO


func _stick(ax: JoyAxis, ay: JoyAxis) -> Vector2:
	var v := Vector2(Input.get_joy_axis(joy, ax), Input.get_joy_axis(joy, ay))
	if v.length() < DEADZONE:
		return Vector2.ZERO
	return v.normalized() * inverse_lerp(DEADZONE, 1.0, minf(v.length(), 1.0))
