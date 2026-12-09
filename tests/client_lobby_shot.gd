extends Node

# Renders the browser/desktop client's lobby (no server needed): godot --path . res://tests/client_lobby_shot.tscn -- out.png

func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://client_lobby.png"
	var stand_in := Node.new()
	get_tree().root.add_child(stand_in)
	get_tree().current_scene = stand_in
	get_tree().change_scene_to_file("res://scenes/client_lobby.tscn")
	await get_tree().create_timer(1.5).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out)
	get_tree().quit()
