class_name Hud
extends Control

var player: Player
var game_match: Node

var top_label: Label
var hp_label: Label
var weapon_label: Label
var center_label: Label
var prompt_label: Label
var feed_label: Label
var hp_bar: ProgressBar
var net_label: Label
var picker_label: Label
var _feed: Array = []


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_label = _label(Control.PRESET_CENTER_TOP, 26, HORIZONTAL_ALIGNMENT_CENTER)
	top_label.position.y = 8
	hp_label = _label(Control.PRESET_BOTTOM_LEFT, 24, HORIZONTAL_ALIGNMENT_LEFT)
	weapon_label = _label(Control.PRESET_BOTTOM_RIGHT, 22, HORIZONTAL_ALIGNMENT_RIGHT)
	center_label = _label(Control.PRESET_CENTER, 28, HORIZONTAL_ALIGNMENT_CENTER)
	center_label.position.y += 60
	prompt_label = _label(Control.PRESET_CENTER_BOTTOM, 20, HORIZONTAL_ALIGNMENT_CENTER)
	prompt_label.position.y -= 44
	feed_label = _label(Control.PRESET_TOP_RIGHT, 16, HORIZONTAL_ALIGNMENT_RIGHT)
	picker_label = _label(Control.PRESET_CENTER, 24, HORIZONTAL_ALIGNMENT_CENTER)
	picker_label.position.y -= 150
	if Net.is_client():
		net_label = _label(Control.PRESET_TOP_LEFT, 15, HORIZONTAL_ALIGNMENT_LEFT)
		net_label.modulate = Color(1, 1, 1, 0.75)
	hp_bar = ProgressBar.new()
	hp_bar.show_percentage = false
	hp_bar.custom_minimum_size = Vector2(220, 14)
	add_child(hp_bar)


func _label(preset: int, font_size: int, align: HorizontalAlignment) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	l.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, 12)
	match preset:
		Control.PRESET_CENTER_TOP, Control.PRESET_CENTER:
			l.grow_horizontal = Control.GROW_DIRECTION_BOTH
		Control.PRESET_CENTER_BOTTOM:
			l.grow_horizontal = Control.GROW_DIRECTION_BOTH
			l.grow_vertical = Control.GROW_DIRECTION_BEGIN
		Control.PRESET_TOP_RIGHT:
			l.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		Control.PRESET_BOTTOM_RIGHT:
			l.grow_horizontal = Control.GROW_DIRECTION_BEGIN
			l.grow_vertical = Control.GROW_DIRECTION_BEGIN
		Control.PRESET_BOTTOM_LEFT:
			l.grow_vertical = Control.GROW_DIRECTION_BEGIN
	return l


func push_message(text: String) -> void:
	_feed.append({"t": 5.0, "text": text})
	if _feed.size() > 5:
		_feed.pop_front()


func _process(delta: float) -> void:
	if player == null:
		return
	for f in _feed:
		f.t -= delta
	_feed = _feed.filter(func(f): return f.t > 0.0)
	feed_label.text = "\n".join(_feed.map(func(f): return f.text))

	if net_label:
		net_label.text = _net_text()

	if game_match.race:
		top_label.text = _race_top()
	else:
		var secs := int(ceil(game_match.time_left))
		var scores: Array = game_match.scores()
		top_label.text = "RED %d   %d:%02d   %d BLUE\nunder the tree: %d" % [scores[0], secs / 60, secs % 60, scores[1], game_match.presents_at_tree()]
	var tc: Color = Game.TEAM_COLORS[player.team]
	hp_label.text = "%s  HP %d" % [player.label() if player.display_name == "" else "%s (%s)" % [player.display_name, player.stats.name], maxi(0, int(ceil(player.hp)))]
	hp_label.add_theme_color_override("font_color", tc.lightened(0.4))
	hp_bar.max_value = player.stats.hp
	hp_bar.value = player.hp
	hp_bar.position = Vector2(12, size.y - 70)

	var ws: Array = player.weapons()
	var parts: Array[String] = []
	for i in ws.size():
		var wn: String = Characters.WEAPONS[ws[i]].name
		wn += player.ammo_text(ws[i])
		parts.append(("[%s]" % wn) if i == player.weapon_index else wn)
	weapon_label.text = "  ".join(parts)
	if not player.can_fire() and not player.dead:
		weapon_label.text = "Weapons stowed" + (" (driving)" if player.is_driver else "")

	var race: RaceMode = game_match.race
	var mine: Dictionary = race.racers.get(player.slot, {}) if race else {}
	var counting: bool = (race.clock < 1.5) if race else (game_match.start_clock < 1.5)
	center_label.add_theme_font_size_override("font_size", 110 if counting and not game_match.loading and not game_match.match_over else 28)
	if game_match.match_over:
		center_label.text = game_match.result_text
	elif game_match.loading:
		center_label.text = game_match.loading_text()
	elif not race and game_match.start_clock < 0.0:
		center_label.text = "%d" % ceili(-game_match.start_clock)
	elif not race and game_match.start_clock < 1.5:
		center_label.text = "GO!"
	elif race and race.results_showing():
		center_label.text = game_match.result_text
	elif race and race.lounging():
		center_label.text = ""
	elif race and race.clock < 0.0:
		center_label.text = "%d" % ceili(-race.clock) if race.clock < -1.0 else "Get set..."
	elif race and race.clock < 1.5 and race.clock >= 0.0:
		center_label.text = "GO!"
	elif race and not mine.is_empty() and mine.finish >= 0.0:
		var left := RaceMode.FINISH_GRACE - (race.clock - race.first_finish)
		center_label.text = "FINISHED %s!  %s\nFish: %d\nWaiting for the others... %d" % [RaceMode.ordinal(race.place_of(player.slot)), RaceMode.time_text(mine.finish), mine.fish, maxi(0, ceili(left))]
	elif race and player.dead:
		center_label.text = "Splatted! Back at the last checkpoint in %d" % maxi(1, ceili(player.respawn_timer))
	elif player.dead:
		center_label.text = "Splatted! Back in %d" % int(ceil(player.respawn_timer))
		if player.pending_class != "":
			center_label.text += "\nRespawning as a %s" % Characters.CLASSES[player.pending_class].name
		if game_match.class_change_allowed() and not player.picker_open:
			center_label.text += "\n%s: change class" % player.input.class_key_name()
	elif player.out_of_ammo() and player.can_fire():
		center_label.text = "OUT OF AMMO\nRefill at your home base, or switch weapon"
	elif player.carrying:
		center_label.text = "CARRYING A PRESENT\nGet it home!  (%s: drop it)" % player.input.drop_key_name()
	else:
		center_label.text = ""

	var prompt := ""
	var key := player.input.interact_key_name()
	var view_src: PlayerInput = game_match.client_input if Net.is_client() and game_match.client_input else player.input
	if race and race.clock < 0.0:
		prompt = "%s: switch between the chase camera and first person" % view_src.view_key_name()
	elif player.sleigh_partner:
		prompt = "%s: leave sleigh" % key
	elif game_match.find_sleigh_partner(player) != null:
		prompt = "%s: form the sleigh!" % key
	elif player.protection > 0.0:
		prompt = "Spawn protection %.0f s (ends if you shoot)" % ceil(player.protection)
	elif player.at_home() and player.ammo_needs_refill():
		prompt = "Refilling ammo"
	elif player.gliding:
		prompt = "Flap-gliding!" if player.char_id == "penguin" else "Gliding"
	elif race and race.racing() and player.char_id == "penguin" and not player.swimming and player.velocity.y < -3.0:
		prompt = "Hold jump to flap-glide"
	elif player.swimming:
		prompt = "Swimming" + (" (fast!)" if player.char_id == "penguin" else "")
	if game_match.class_change_allowed() and not player.dead and not player.picker_open and player.at_home() \
			and not player.carrying and not player.sleigh_partner:
		var swap := "%s: change class" % player.input.class_key_name() if player.class_cooldown <= 0.0 \
			else "Class change ready in %d s" % ceili(player.class_cooldown)
		prompt = swap if prompt == "" else prompt + "\n" + swap
	prompt_label.text = prompt
	picker_label.text = _picker_text()
	queue_redraw()


func _picker_text() -> String:
	if not player.picker_open:
		return ""
	var names: Array[String] = []
	for i in Characters.ORDER.size():
		var c: Dictionary = Characters.CLASSES[Characters.ORDER[i]]
		names.append(("[%s]" % c.name) if i == player.picker_index else c.name)
	var id: String = Characters.ORDER[player.picker_index]
	var pick: Dictionary = Characters.CLASSES[id]
	var status := ""
	if player.dead:
		status = "Respawn as a %s" % pick.name
	elif id == player.char_id:
		status = "You're already a %s" % pick.name
	else:
		status = player.class_block_reason()
		if status == "":
			status = "Switch now (you keep your share of HP)"
	var lines := ["CHANGE CLASS", "  ".join(names), pick.tagline, status]
	if player.input.kind != PlayerInput.Kind.TOUCH:
		lines.append(player.input.picker_keys_hint())
	return "\n".join(lines)


func _race_top() -> String:
	var race: RaceMode = game_match.race
	var r: Dictionary = race.racers.get(player.slot, {})
	if race.lounging():
		var touch: bool = game_match.client_input != null and game_match.client_input.kind == PlayerInput.Kind.TOUCH
		if touch and game_match.can_lead_back_to_lobby():
			return "Winter house\nBACK TO LOBBY button: take everyone back to the lobby"
		if Net.i_lead():
			return "Winter house\nEnter: take everyone back to the lobby"
		if Net.is_client():
			return "Winter house\nThe host takes everyone back to the lobby"
		return "Winter house\nEnter (or pause menu > Quit to menu): back to the lobby"
	if r.is_empty():
		return ""
	var track := game_match.world as RaceTrack
	var place := race.place_of(player.slot)
	var combo := RaceMode.combo_mult(r.combo) if race.clock - r.combo_t < RaceMode.COMBO_WINDOW else 1
	var fish := "Fish %d" % r.fish + ("  x%d!" % combo if combo > 1 else "")
	var t := RaceMode.time_text(r.finish if r.finish >= 0.0 else maxf(race.clock, 0.0))
	return "%s / %d     %s     %s\n%s" % [RaceMode.ordinal(place), race.racers.size(), fish, t, track.section_name(r.progress)]


# Race: a strip under the top line with a dot per racer, yours bigger.
func _draw_race_bar() -> void:
	var race: RaceMode = game_match.race
	var track := game_match.world as RaceTrack
	var w := minf(size.x * 0.5, 520.0)
	var x0 := (size.x - w) * 0.5
	var y := 84.0
	draw_rect(Rect2(x0, y - 2, w, 4), Color(1, 1, 1, 0.45))
	draw_rect(Rect2(x0 + w - 2, y - 8, 4, 16), Color(1, 0.2, 0.2, 0.9))
	for slot in race.racers:
		var r: Dictionary = race.racers[slot]
		var p: Player = game_match.by_slot.get(slot)
		var c: Color = Game.TEAM_COLORS[p.team] if p else Color.WHITE
		var fx := x0 + w * track.progress_fraction(r.progress)
		var me: bool = slot == player.slot
		draw_circle(Vector2(fx, y), 7.0 if me else 4.5, Color.WHITE if me else c.lightened(0.2))
		if me:
			draw_circle(Vector2(fx, y), 4.5, c)


# Ping in the corner on clients; F3 adds the details used when tuning the netcode.
func _net_text() -> String:
	var t := "Ping %d ms" % int(Net.rtt_ms) if Net.rtt_ms >= 0.0 else "Ping ..."
	if Net.fake_lag_ms > 0:
		t += "  (fake lag %d)" % Net.fake_lag_ms
	if Net.show_stats:
		t += "\nSnapshots %.0f/s, %.1f KB each (%.0f KB/s)" % [Net.snapshots_per_sec, Net.snapshot_bytes / 1024.0, Net.snapshots_per_sec * Net.snapshot_bytes / 1024.0]
		t += "\nShown %.0f ms behind, %d inputs unconfirmed" % [Net.interp_delay_ms(), game_match.pending_cmds.size()]
		t += "\nLast correction %.2f m%s" % [game_match.last_correction, "" if player.can_predict() else " (not predicting)"]
	elif player.input.kind != PlayerInput.Kind.TOUCH:
		t += "   F3: details"
	return t


func _draw() -> void:
	if player == null:
		return
	if game_match.race and not game_match.match_over and not game_match.race.lounging():
		_draw_race_bar()
	if game_match.world.is_in_water(player.view_transform().origin):
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.3, 0.55, 0.35))
	if player.hurt_flash > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 0, 0, player.hurt_flash * 0.8))
	if player.picker_open:
		draw_rect(picker_label.get_rect().grow(14), Color(0.03, 0.05, 0.12, 0.6))
	if player.dead or player.is_driver:
		return
	var c := size * 0.5
	# Chase camera: the crosshair sits where a shot from the player's eye would land.
	if player.chase_active() and player.camera and not player.camera.is_position_behind(player.aim_point()):
		c = player.camera.unproject_position(player.aim_point())
	if player.scoped():
		_draw_scope(c)
		return
	var col := Color(1, 1, 1, 0.9)
	var g := 4.0
	var l := 9.0
	draw_line(c + Vector2(-g - l, 0), c + Vector2(-g, 0), col, 2.0)
	draw_line(c + Vector2(g, 0), c + Vector2(g + l, 0), col, 2.0)
	draw_line(c + Vector2(0, -g - l), c + Vector2(0, -g), col, 2.0)
	draw_line(c + Vector2(0, g), c + Vector2(0, g + l), col, 2.0)
	if player.hit_marker > 0.0:
		var hc := Color(1, 0.3, 0.2)
		for s in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			draw_line(c + s * 7.0, c + s * 15.0, hc, 3.0)


func _draw_scope(c: Vector2) -> void:
	var r := minf(size.x, size.y) * 0.46
	var dark := Color(0.02, 0.03, 0.06, 0.92)
	draw_rect(Rect2(0, 0, c.x - r, size.y), dark)
	draw_rect(Rect2(c.x + r, 0, size.x - c.x - r, size.y), dark)
	# Fill the corners between the circle and its bounding square.
	var pts := PackedVector2Array()
	var n := 48
	for i in n + 1:
		var a := PI + PI * i / n
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	pts.append(c + Vector2(r, -r))
	pts.append(c + Vector2(-r, -r))
	draw_colored_polygon(pts, dark)
	pts = PackedVector2Array()
	for i in n + 1:
		var a := PI * i / n
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	pts.append(c + Vector2(-r, r))
	pts.append(c + Vector2(r, r))
	draw_colored_polygon(pts, dark)
	draw_rect(Rect2(c.x - r, 0, r * 2.0, c.y - r), dark)
	draw_rect(Rect2(c.x - r, c.y + r, r * 2.0, size.y - c.y - r), dark)
	draw_arc(c, r, 0, TAU, 64, Color(0, 0, 0), 4.0)
	var col := Color(0.05, 0.05, 0.05, 0.85)
	draw_line(c + Vector2(-r, 0), c + Vector2(-6, 0), col, 2.0)
	draw_line(c + Vector2(6, 0), c + Vector2(r, 0), col, 2.0)
	draw_line(c + Vector2(0, -r), c + Vector2(0, -6), col, 2.0)
	draw_line(c + Vector2(0, 6), c + Vector2(0, r), col, 2.0)
	draw_circle(c, 2.0, Color(1, 0.2, 0.2))
	if player.hit_marker > 0.0:
		draw_arc(c, 14.0, 0, TAU, 24, Color(1, 0.3, 0.2), 3.0)
