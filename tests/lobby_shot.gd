extends Node

# Renders the character-select screen with some players joined: godot --path . res://tests/lobby_shot.tscn -- out.png


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var lobby = load("res://scenes/lobby.tscn").instantiate()
	get_tree().root.add_child(lobby)
	await get_tree().process_frame
	lobby.slots[0] = {"joined": true, "team": 0, "character": "santa", "ready": true}
	lobby.slots[1] = {"joined": true, "team": 1, "character": "penguin", "ready": false}
	lobby.slots[2] = {"joined": true, "team": 0, "character": "snowman", "ready": false}
	# A busy evening: LAN and online join links plus two friends in, to check everything fits.
	if OS.get_cmdline_user_args().has("busy"):
		Net.public_url = "https://game.example.com/?code=ABCD"
		Net.remote_players = {
			1001: {"name": "Alice", "team": 0, "character": "elf", "ready": true},
			1002: {"name": "Bob", "team": 1, "character": "reindeer", "ready": false},
		}
	await get_tree().create_timer(1.2).timeout
	var out := OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://lobby.png"
	get_viewport().get_texture().get_image().save_png(out)
	get_tree().quit()
