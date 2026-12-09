extends Node

const MATCH_SECONDS := 300.0
const CENTER_PRESENTS := 12
const TEAM_COLORS: Array[Color] = [Color(0.9, 0.12, 0.12), Color(0.15, 0.4, 1.0)]
const TEAM_NAMES: Array[String] = ["Red", "Blue"]
const DEVICE_NAMES: Array[String] = [
	"Keyboard left (WASD + mouse)",
	"Keyboard right (IJKL + arrows)",
	"Gamepad 1",
	"Gamepad 2",
]

# Maps the host can pick in character select. mode "heist" is the team game, "race" is free-for-all.
const MAPS := {
	"lake": {"name": "Frozen Lake", "mode": "heist", "blurb": "Grab the presents under the tree. Bring them home. Most presents in 5 minutes wins."},
	"penguin_run": {"name": "Penguin Run", "mode": "race", "blurb": "Downhill race to the village. First to the finish wins, and the most fish wins too. Anything goes."},
}
const MAP_ORDER: Array[String] = ["lake", "penguin_run"]

# Each entry: {slot:int, team:int, character:String, joy:int}
var player_configs: Array = []
# Character-select choices kept between matches: slot -> {joined, team, character}.
var lobby_state := {}
var menu_scene := "res://scenes/lobby.tscn"
var map_id := "lake"
# Names floating over everyone's heads. The host sets it in the lobby; it rides in the match configs.
var name_tags := true
var mouse_delta := Vector2.ZERO
var wheel_steps := 0


func map_info() -> Dictionary:
	return MAPS.get(map_id, MAPS.lake)


func is_race() -> bool:
	return map_info().mode == "race"


func cycle_map(dir := 1) -> void:
	var i := MAP_ORDER.find(map_id)
	map_id = MAP_ORDER[posmod(i + dir, MAP_ORDER.size())]


func start_match(configs: Array) -> void:
	player_configs = configs
	if not configs.is_empty():
		name_tags = bool(configs[0].get("tags", true))
	get_tree().change_scene_to_file("res://scenes/match.tscn")


func back_to_menu() -> void:
	get_tree().paused = false
	if Net.is_host():
		Net.end_remote_match()
	elif Net.is_client():
		Net.leave()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file(menu_scene)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		mouse_delta += event.relative
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			wheel_steps += 1


func take_mouse_delta() -> Vector2:
	var d := mouse_delta
	mouse_delta = Vector2.ZERO
	return d


func take_wheel() -> int:
	var w := wheel_steps
	wheel_steps = 0
	return w
