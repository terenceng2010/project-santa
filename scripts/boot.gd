extends Node

# Picks the first screen: phones and --client copies join a host, everything else hosts.


func _ready() -> void:
	_go.call_deferred()


func _go() -> void:
	if Net.wants_client():
		Game.menu_scene = "res://scenes/client_lobby.tscn"
	get_tree().change_scene_to_file(Game.menu_scene)
