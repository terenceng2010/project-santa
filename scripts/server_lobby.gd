extends Node

# Headless dedicated server: no screen and no local players. Everyone joins over WebSocket.
# The room leader (the earliest arrival still here) picks the map, turns name tags on or off and
# presses Start. The match never starts by itself.

const LEADER_COUNTDOWN := 3.0

var countdown := -1.0
var _forced := false


func _ready() -> void:
	name = "ServerLobby"
	Game.menu_scene = "res://scenes/server_lobby.tscn"
	Net.host()
	if not Net.force_start_requested.is_connected(_on_force_start):
		Net.force_start_requested.connect(_on_force_start)
	Net.set_lobby_info("countdown", -1)


func _on_force_start() -> void:
	_forced = true


func _process(delta: float) -> void:
	var players: Array = Net.remote_players.values()
	var teams := {}
	for p in players:
		teams[p.team] = true
	# The heist needs someone on each team; the race is every penguin for themselves.
	var teams_ok := teams.size() == 2 or Game.is_race()
	Net.set_lobby_info("teams_ok", teams_ok)
	if _forced and teams_ok and not players.is_empty():
		if countdown < 0.0:
			countdown = LEADER_COUNTDOWN
			Net.log_line("Starting in %d s" % int(countdown))
		countdown -= delta
		Net.set_lobby_info("countdown", maxi(1, ceili(countdown)))
		if countdown <= 0.0:
			_start()
	else:
		_forced = false
		countdown = -1.0
		Net.set_lobby_info("countdown", -1)


func _start() -> void:
	set_process(false)
	var ids: Array = Net.remote_players.keys()
	ids.sort_custom(func(a, b): return Net.remote_players[a].get("order", 0) < Net.remote_players[b].get("order", 0))
	var configs: Array = []
	for i in ids.size():
		var p: Dictionary = Net.remote_players[ids[i]]
		configs.append({"slot": i, "team": p.team, "character": p.character, "joy": -1, "peer": ids[i], "name": p.name, "map": Game.map_id, "tags": Game.name_tags})
	Net.start_remote_match(configs)
	Game.start_match(configs)
