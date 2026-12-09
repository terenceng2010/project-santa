extends Node

# Picks the first screen: a dedicated server runs the headless lobby, browsers and --client copies
# join a host, and everything else hosts on this PC.


func _ready() -> void:
	_go.call_deferred()


func _go() -> void:
	if Net.dedicated:
		# Nothing is drawn, so don't spin the CPU faster than the physics ticks.
		Engine.max_fps = 60
		Game.menu_scene = "res://scenes/server_lobby.tscn"
	elif Net.wants_client():
		Game.menu_scene = "res://scenes/client_lobby.tscn"
	get_tree().change_scene_to_file(Game.menu_scene)
