class_name Player
extends CharacterBody3D

const GRAVITY := 20.0
const SLEIGH_SPEED := 18.0
const SLEIGH_SEAT := Vector3(0, 0.55, 1.2)
const PICKUP_SPEED_MULT := 0.85

var slot := 0
# The player's chosen name (online play); empty means "P1 Santa" style labels.
var display_name := ""
# Which on-screen view on this machine shows this player, or -1 if none. Set before setup().
var view_index := -1
var team := 0
var char_id := "santa"
var stats: Dictionary
var input: PlayerInput
var game_match: Node
var world: Arena
var camera: Camera3D
# Race: a chase camera behind the player (toggle with T / P / D-pad up / VIEW). Local only.
var third_person := false
var _chase_dist := 0.0
var _chase_layers := false
var _lean: Node3D
var _lean_n := Vector3.UP
var _lean_roll := 0.0
var _lean_prev_yaw := 0.0
var _lean_prev_pos := Vector3.ZERO
var hud: Control

var hp := 100.0
var yaw := 0.0
var pitch := 0.0
var weapon_index := 0
var fire_cooldown := 0.0
var carrying: Node3D = null
var dead := false
var respawn_timer := 0.0
var air_jumps := 0
var hurt_flash := 0.0
var hit_marker := 0.0
var swimming := false
var regrab_cooldown := 0.0
var belly := false
var _stroke_t := 0.0
var _step_t := 0.0
var gliding := false
var protection := 0.0
var stagger := 0.0
var _glide_snd := 0.0
var ammo := {}
var _empty_click := 0.0
var _belly_t := 0.0
var _walk_phase := 0.0
var _walk_amp := 0.0
var _melee_anim := 0.0
var _recoil := 0.0
var _anim_t := 0.0
var zooming := false
# Race: held still on the start grid during the countdown, and where to respawn.
var frozen := false
var checkpoint_sample := 0
var zoom_level := 1.0
# Heist class change: the class to respawn as (picked while splatted), and the wait between swaps
# at the home base. The picker itself is local UI on the device that controls this player.
const CLASS_SWAP_COOLDOWN := 20.0
var pending_class := ""
var class_cooldown := 0.0
var picker_open := false
var picker_index := 0
# Network: on clients every player is a puppet driven by host snapshots.
var puppet := false
var net_on_floor := true
var net_target := Vector3.ZERO
var net_target_yaw := 0.0
var net_target_pitch := 0.0
var shot_count := 0
var melee_count := 0
# Client: my own player runs its movement locally (prediction) and the host's snapshots correct it.
var predicted := false
var render_offset := Vector3.ZERO
var _phys_prev := Vector3.ZERO
var _phys_cur := Vector3.ZERO
var _pred_active := false
var pred_input: PlayerInput
var _reconcile_next: Array = []
# Client: recent host positions of a remote player, as [host_ms, pos, yaw, pitch], for smooth playback.
var net_buf: Array = []
# Host: where this player was over the last ~0.6 s, as [msec, pos], to check remote players' shots.
var _hist: Array = []
const HIST_LEN := 40

var sleigh_partner: Player = null
var is_driver := false
var is_passenger := false

var model: Node3D
var sleigh_model: Node3D
var name_tag: Label3D
var col_shape: CollisionShape3D
var capsule: CapsuleShape3D
var sleigh_box: BoxShape3D
var hand_models := {}
var view_root: Node3D
var view_models := {}


func setup(p_slot: int, p_team: int, p_char: String, p_input: PlayerInput, p_match: Node, p_world: Arena) -> void:
	slot = p_slot
	team = p_team
	char_id = p_char
	input = p_input
	game_match = p_match
	world = p_world
	third_person = Game.is_race()
	stats = Characters.CLASSES[char_id]
	hp = stats.hp
	refill_ammo()
	collision_layer = 2
	collision_mask = 3
	floor_snap_length = 0.3

	capsule = CapsuleShape3D.new()
	capsule.radius = stats.radius
	capsule.height = maxf(stats.height, stats.radius * 2.0)
	col_shape = CollisionShape3D.new()
	col_shape.shape = capsule
	col_shape.position.y = capsule.height * 0.5
	add_child(col_shape)
	sleigh_box = BoxShape3D.new()
	sleigh_box.size = Vector3(1.8, 1.6, 4.4)

	var tc: Color = Game.TEAM_COLORS[team]
	model = ModelBuilder.build(char_id, tc)
	# The body sits on a lean node that tips it with the ground and into turns (looks only).
	_lean = Node3D.new()
	_lean.name = "Lean"
	add_child(_lean)
	_lean.add_child(model)
	name_tag = Label3D.new()
	name_tag.text = label()
	name_tag.visible = Game.name_tags
	name_tag.modulate = tc.lightened(0.3)
	name_tag.outline_size = 8
	name_tag.font_size = 48
	name_tag.pixel_size = 0.006
	name_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_tag.no_depth_test = false
	name_tag.position.y = stats.height + 0.45
	add_child(name_tag)
	_build_weapon_models()
	ModelBuilder.set_layers(self, own_layer_bit())
	_build_view_models()


# Layer bits: 0 world, 1-8 bodies of players with a view on this machine (hidden from their own camera),
# 9-16 their first-person props, 17 every other body, 18 first-person props nobody here sees.
# Only on-screen players need their own bits, so the player count isn't limited by Godot's 20 layers.
const MAX_VIEWS := 8
const OTHER_BODY_BIT := 1 << 17
const UNSEEN_VIEW_BIT := 1 << 18
const ALL_VIEW_BITS := (0xFF << 9) | UNSEEN_VIEW_BIT


# Name and class, for boards and the kill feed: "Terence (Penguin)", or "P1 Penguin" with no name.
func full_label() -> String:
	return label() if display_name == "" else "%s (%s)" % [display_name, stats.name]


func label() -> String:
	if display_name != "":
		return display_name
	return "P%d %s" % [slot + 1, stats.name]


func view_layer_bit() -> int:
	return 1 << (view_index + 9) if view_index >= 0 and view_index < MAX_VIEWS else UNSEEN_VIEW_BIT


func _build_weapon_models() -> void:
	var hand: Node3D = (model.get_meta("hand") if model.has_meta("hand") else null)
	if hand == null:
		return
	var scl := clampf(float(stats.height) / 1.9, 0.65, 1.1)
	for id in weapons():
		if id in WeaponModels.BODY_MELEE:
			continue
		var m := WeaponModels.build(id)
		if m == null:
			continue
		m.rotation.x = -PI * 0.5
		m.scale = Vector3.ONE * scl
		m.visible = false
		hand.add_child(m)
		hand_models[id] = m


# First-person props live on a per-player layer that only that player's camera renders.
func _build_view_models() -> void:
	view_root = Node3D.new()
	view_root.name = "ViewModel"
	view_root.top_level = true
	add_child(view_root)
	for id in weapons():
		if id == "antler_butt":
			continue
		var m := WeaponModels.build(id)
		if m == null:
			continue
		m.visible = false
		m.scale = Vector3.ONE * 0.42
		view_root.add_child(m)
		view_models[id] = m
	ModelBuilder.set_layers(view_root, view_layer_bit())
	_no_shadows(view_root)


func _no_shadows(n: Node) -> void:
	if n is GeometryInstance3D:
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in n.get_children():
		_no_shadows(c)


func own_layer_bit() -> int:
	return 1 << (view_index + 1) if view_index >= 0 and view_index < MAX_VIEWS else OTHER_BODY_BIT


func weapons() -> Array:
	return stats.weapons


const AMMO_REFILL_RADIUS := 6.0


func refill_ammo() -> void:
	for id in stats.weapons:
		var w: Dictionary = Characters.WEAPONS[id]
		if w.has("ammo"):
			ammo[id] = float(w.ammo)


func ammo_text(id: String) -> String:
	if not ammo.has(id):
		return ""
	return " %d/%d" % [int(ammo[id]), Characters.WEAPONS[id].ammo]


func ammo_needs_refill() -> bool:
	for id in ammo:
		if ammo[id] < Characters.WEAPONS[id].ammo:
			return true
	return false


func out_of_ammo() -> bool:
	var id: String = weapons()[weapon_index]
	return ammo.has(id) and ammo[id] < 1.0


func at_home() -> bool:
	if not world.has_bases():
		return false
	var c := world.base_center(team)
	return Vector2(global_position.x - c.x, global_position.z - c.z).length() < AMMO_REFILL_RADIUS


# Free-for-all modes (the race) make everyone else a foe, whatever team colour they picked.
func is_foe(other: Player) -> bool:
	# No fighting in the winter house after a race.
	if game_match.race and game_match.race.lounging():
		return false
	return other != self and (game_match.free_for_all() or other.team != team)


func current_weapon() -> Dictionary:
	return Characters.WEAPONS[weapons()[weapon_index]]


func eye_height() -> float:
	return lerpf(stats.height * 0.88, stats.radius * 2.0, _belly_t)


func can_fire() -> bool:
	return not dead and not is_driver


func center() -> Vector3:
	return global_position + Vector3(0, stats.height * 0.5, 0)


func place_at_spawn() -> void:
	var sp: Array = world.spawn_for(self)
	global_position = sp[0]
	yaw = sp[1]
	pitch = 0.0
	velocity = Vector3.ZERO
	rotation.y = yaw


func _physics_process(delta: float) -> void:
	if puppet:
		return
	if input.kind == PlayerInput.Kind.NET:
		# A remote player moves one tick per command they sent, exactly like their own prediction.
		# A late packet means no step this tick and two next tick, rather than a guessed step.
		var n := input.pending()
		if n == 0:
			_idle_tick(delta)
		for i in n:
			input.poll()
			_tick(delta)
	else:
		input.poll()
		_tick(delta)
	_record_history()


# No command from this remote player this tick: only the clocks that don't depend on them run.
func _idle_tick(delta: float) -> void:
	hurt_flash = maxf(0.0, hurt_flash - delta)
	hit_marker = maxf(0.0, hit_marker - delta)
	regrab_cooldown = maxf(0.0, regrab_cooldown - delta)
	protection = maxf(0.0, protection - delta)
	class_cooldown = maxf(0.0, class_cooldown - delta)
	if dead and not game_match.match_over:
		respawn_timer -= delta
		if respawn_timer <= 0.0:
			_respawn()


func _tick(delta: float) -> void:
	hurt_flash = maxf(0.0, hurt_flash - delta)
	hit_marker = maxf(0.0, hit_marker - delta)
	regrab_cooldown = maxf(0.0, regrab_cooldown - delta)
	protection = maxf(0.0, protection - delta)
	stagger = maxf(0.0, stagger - delta)
	class_cooldown = maxf(0.0, class_cooldown - delta)
	picker_tick(input)
	if game_match.match_over:
		return
	if dead:
		respawn_timer -= delta
		if respawn_timer <= 0.0:
			_respawn()
		return

	var target_zoom := Characters.zoom_of(weapons()[weapon_index])
	zooming = input.held("zoom") and can_fire() and not swimming and target_zoom > 1.0 and _melee_anim <= 0.0
	zoom_level = move_toward(zoom_level, target_zoom if zooming else 1.0, delta * 12.0)
	if input.kind == PlayerInput.Kind.NET:
		# Remote clients aim locally and send absolute angles, so aiming never waits on the network.
		if input.net_has_aim:
			yaw = wrapf(input.net_yaw, -PI, PI)
			pitch = clampf(input.net_pitch, deg_to_rad(-85), deg_to_rad(85))
	else:
		var lk := input.look(delta) / zoom_level
		yaw = wrapf(yaw + lk.x, -PI, PI)
		pitch = clampf(pitch + lk.y, deg_to_rad(-85), deg_to_rad(85))

	if frozen:
		velocity = Vector3.ZERO
		rotation.y = yaw
		return

	if input.just("drop") and carrying:
		game_match.drop_carried(self)

	if input.just("interact"):
		if sleigh_partner:
			game_match.split_sleigh(self)
		else:
			game_match.try_form_sleigh(self)

	if is_passenger:
		if sleigh_partner:
			global_position = sleigh_partner.global_transform * SLEIGH_SEAT
			velocity = Vector3.ZERO
		model.rotation.y = yaw - (sleigh_partner.yaw if sleigh_partner else 0.0)
		rotation.y = sleigh_partner.yaw if sleigh_partner else yaw
		_weapons(delta)
		return

	rotation.y = yaw
	if is_driver:
		_drive(delta)
	else:
		_move(delta)
	_weapons(delta)


func _record_history() -> void:
	_hist.append([Time.get_ticks_msec(), global_position])
	if _hist.size() > HIST_LEN:
		_hist.pop_front()


# Host: this player's position at an earlier host time (msec), for lag-compensated hitscan.
func position_at(ms: float) -> Vector3:
	if _hist.is_empty() or ms >= _hist[-1][0]:
		return global_position
	if ms <= _hist[0][0]:
		return _hist[0][1]
	for i in range(_hist.size() - 1, 0, -1):
		var a: Array = _hist[i - 1]
		if a[0] <= ms:
			var b: Array = _hist[i]
			var span := float(b[0] - a[0])
			return a[1].lerp(b[1], (ms - a[0]) / span if span > 0.0 else 1.0)
	return global_position


func can_predict() -> bool:
	return predicted and not dead and sleigh_partner == null and not game_match.match_over


# Client: one tick of my own movement, run ahead of the host. input is fed the same command
# the host will get, so both sides compute the same thing. replay = re-running unacked commands
# after a snapshot moved us, which mustn't touch visual-only state.
func predict_step(delta: float, replay: bool) -> void:
	var own_input := input
	input = pred_input
	input.poll()
	stagger = maxf(0.0, stagger - delta)
	var target_zoom := Characters.zoom_of(weapons()[weapon_index])
	zooming = input.held("zoom") and can_fire() and not swimming and target_zoom > 1.0 and _melee_anim <= 0.0
	if not replay:
		zoom_level = move_toward(zoom_level, target_zoom if zooming else 1.0, delta * 12.0)
		_phys_prev = global_position
	yaw = wrapf(input.net_yaw, -PI, PI)
	pitch = clampf(input.net_pitch, deg_to_rad(-85), deg_to_rad(85))
	rotation.y = yaw
	_move(delta)
	input = own_input
	if not replay:
		_phys_cur = global_position


# Where the camera sits: my predicted player is drawn between physics ticks, plus any correction
# still being smoothed away; everyone else is already smoothed.
func _view_pos() -> Vector3:
	if can_predict():
		return _phys_prev.lerp(_phys_cur, Engine.get_physics_interpolation_fraction()) + render_offset
	return global_position


func _move(delta: float) -> void:
	var mv := input.move()
	var flat_basis := Basis(Vector3.UP, yaw)
	var dir := flat_basis * Vector3(mv.x, 0, -mv.y)
	var speed: float = stats.speed
	if carrying:
		speed *= PICKUP_SPEED_MULT
	if zooming:
		speed *= 0.55 if scoped() else 0.8
	var was_swimming := swimming
	var probe: float = stats.radius if swimming else stats.height * 0.35
	swimming = world.is_in_water(global_position + Vector3(0, probe, 0))
	if swimming != was_swimming:
		_set_swim_body(swimming)
	if swimming and not was_swimming:
		_sfx("splash", 1.0, clampf(-velocity.y * 0.8 - 6.0, -10.0, 2.0))
	elif was_swimming and not swimming and velocity.y > 0.0:
		_sfx("splash", 1.4, -8.0)
	if swimming:
		_stroke_t -= delta
		if _stroke_t <= 0.0 and mv != Vector2.ZERO:
			var fast := char_id == "penguin"
			_sfx("stroke", 1.3 if fast else 0.9, -6.0)
			if randf() < 0.5:
				_sfx("bubble", randf_range(0.8, 1.4), -12.0)
			_stroke_t = 0.35 if fast else 0.7

	if swimming:
		belly = true
		var swim_speed: float = speed * stats.swim
		# Everyone swims where they look, so any character can dive into the channels.
		var look_basis := Basis.from_euler(Vector3(pitch, yaw, 0))
		var target := look_basis * Vector3(mv.x, 0, -mv.y) * swim_speed + world.water_current(global_position)
		velocity = velocity.lerp(target, clampf(5.0 * delta, 0.0, 1.0))
		if mv == Vector2.ZERO:
			var float_y: float = world.water_y(global_position) - stats.radius - 0.3
			velocity.y = lerpf(velocity.y, clampf((float_y - global_position.y) * 3.0, -2.0, 2.0), 3.0 * delta)
		if input.just("jump") and global_position.y > world.water_y(global_position) - stats.radius * 2.0 - 0.6:
			velocity.y = 8.5
			# Downhill, a fast penguin porpoises out of the water.
			if world.downhill() and stats.get("ice_slide", false):
				velocity.y = 10.5
	elif world.downhill():
		_move_downhill(delta, mv, dir, speed)
	else:
		var on_ice := is_on_floor() and world.is_on_ice(global_position)
		var was_belly := belly
		belly = world.is_on_ice(global_position) and global_position.y < 0.4 and stats.get("ice_slide", false)
		if belly and not was_belly:
			_sfx("slide")
		var accel := 45.0 if is_on_floor() else 12.0
		if on_ice:
			if stats.get("ice_slide", false):
				speed *= 1.6
				accel = 10.0
			else:
				accel = 4.0
		if stagger > 0.0:
			accel *= 0.1
		var target := dir * speed
		var h := Vector3(velocity.x, 0, velocity.z).move_toward(target, accel * delta)
		velocity.x = h.x
		velocity.z = h.z
		if is_on_floor():
			gliding = false
			_glide_snd = 0.0
			air_jumps = 1 if stats.get("double_jump", false) else 0
			if input.just("jump"):
				velocity.y = stats.jump
		else:
			velocity.y -= GRAVITY * delta
			gliding = stats.get("glide", false) and input.held("jump") and velocity.y < 0.0
			if gliding:
				velocity.y = maxf(velocity.y, -1.6)
				_glide_snd -= delta
				if _glide_snd <= 0.0:
					_sfx("glide", 1.0, -9.0)
					_glide_snd = 0.7
			if input.just("jump") and air_jumps > 0:
				air_jumps -= 1
				velocity.y = stats.jump * 0.9
	move_and_slide()
	_footsteps(delta)
	if world.out_of_bounds(global_position) and not predicted:
		die(null)


# Downhill maps: momentum physics. Slopes speed you up, each surface has its own grip, you steer
# where you look, and penguins toboggan on their bellies on ice and down snowy slopes, and stand
# up to walk on flat snow, uphill, on the river banks and on the High Street's stone. Movement only: sounds go
# through _sfx and falling off the mountain is handled by the caller.
const DOWNHILL_MAX := {"slide": 32.0, "run": 24.0}
# Snow steeper than this (horizontal part of the floor normal, ~3 degrees) counts as a slope.
const SNOW_SLIDE_SLOPE := 0.05
# A penguin waits this long before standing up, so moguls and seams don't flicker the pose.
const BELLY_STAND_DELAY := 0.25
var _stand_t := 0.0


func _move_downhill(delta: float, mv: Vector2, dir: Vector3, speed: float) -> void:
	var surf: Dictionary = world.surface(global_position)
	var on_floor := is_on_floor()
	var penguin: bool = stats.get("ice_slide", false)
	var hv := Vector3(velocity.x, 0, velocity.z)
	var hs := hv.length()
	var was_belly := belly
	if on_floor:
		var want := false
		if penguin and surf.ice:
			want = true
		elif penguin and surf.snow:
			# Snow: only while heading down a real slope, never on the flat or climbing back up.
			var n := get_floor_normal()
			var down := Vector3(n.x, 0, n.z)
			want = down.length() > SNOW_SLIDE_SLOPE and hs > 1.5 and hv.dot(down.normalized()) > hs * 0.3
		if want:
			belly = true
			_stand_t = 0.0
		elif belly:
			_stand_t += delta
			if _stand_t >= BELLY_STAND_DELAY or not penguin:
				belly = false
	elif not penguin:
		belly = false
	if belly and not was_belly:
		_sfx("slide")
	var sliding: bool = belly or surf.ice
	var control := 0.1 if stagger > 0.0 else 1.0
	if on_floor:
		gliding = false
		_glide_snd = 0.0
		air_jumps = 1 if stats.get("double_jump", false) else 0
		# Gravity along the slope.
		var g := Vector3(0, -GRAVITY, 0).slide(get_floor_normal())
		hv += Vector3(g.x, 0, g.z) * (1.0 if sliding else 0.8) * delta
		var drag: float = surf.slide_drag if sliding else surf.run_drag
		hv *= maxf(0.0, 1.0 - drag * delta)
		var steer := 8.0
		var push := 30.0
		var top := speed
		if belly:
			steer = 1.8 if surf.ice else 2.6
			push = 8.0
			top = speed * 1.6
		elif surf.ice:
			steer = 1.6
			push = 4.0
		if mv != Vector2.ZERO:
			var d := dir.normalized()
			if hs > 0.5:
				var ang := Vector3(hv.x, 0, hv.z).signed_angle_to(d, Vector3.UP)
				var mx := steer * control * delta
				hv = hv.rotated(Vector3.UP, clampf(ang, -mx, mx))
			var along := hv.dot(d)
			if along < top:
				hv += d * minf(push * control * delta, top - along)
			if sliding and mv.y < -0.5:
				hv *= maxf(0.0, 1.0 - 1.5 * delta)
		elif not sliding:
			hv = hv.move_toward(Vector3.ZERO, 20.0 * delta)
		if surf.boost:
			var f: Vector3 = surf.dir
			var fs := hv.dot(f)
			if fs < RaceTrack.BOOST_SPEED:
				hv += f * (RaceTrack.BOOST_SPEED - fs)
		if surf.lip:
			velocity.y = maxf(velocity.y, hv.length() * 0.3)
		if input.just("jump"):
			velocity.y = stats.jump
	else:
		# A little air control, plus each class's own trick.
		if mv != Vector2.ZERO and hs > 0.5:
			var ang := hv.signed_angle_to(dir.normalized(), Vector3.UP)
			var mx := 0.8 * delta
			hv = hv.rotated(Vector3.UP, clampf(ang, -mx, mx))
		velocity.y -= GRAVITY * delta
		var flap := penguin and input.held("jump") and velocity.y < 0.0
		gliding = (stats.get("glide", false) and input.held("jump") and velocity.y < 0.0) or flap
		if gliding:
			# Penguins can't fly. They flap-glide: a slow fall with a little forward push.
			velocity.y = maxf(velocity.y, -3.2 if flap else -1.6)
			if flap and hs < 26.0:
				hv += Basis(Vector3.UP, yaw) * Vector3.FORWARD * 3.0 * delta
			_glide_snd -= delta
			if _glide_snd <= 0.0:
				_sfx("glide", 1.3 if flap else 1.0, -9.0)
				_glide_snd = 0.45 if flap else 0.7
		if input.just("jump") and air_jumps > 0:
			air_jumps -= 1
			velocity.y = stats.jump * 0.9
	var cap: float = DOWNHILL_MAX.slide if belly else DOWNHILL_MAX.run
	if hv.length() > cap:
		hv = hv.normalized() * cap
	velocity.x = hv.x
	velocity.z = hv.z


# Swimmers get a short body so even the Snowman fits through the underwater channels.
func _set_swim_body(on: bool) -> void:
	if is_driver:
		return
	capsule.height = stats.radius * 2.0 + 0.1 if on else maxf(stats.height, stats.radius * 2.0)
	col_shape.position.y = capsule.height * 0.5


func _footsteps(delta: float) -> void:
	var hspeed := Vector2(velocity.x, velocity.z).length()
	if swimming or belly or not is_on_floor() or hspeed < 1.0:
		_step_t = minf(_step_t, 0.1)
		return
	_step_t -= delta
	if _step_t <= 0.0:
		var ice := world.is_on_ice(global_position)
		# Bigger characters take heavier, lower steps.
		var pitch := 1.3 - capsule.radius * 0.8
		_sfx("step_ice" if ice else "step_snow", pitch, -10.0 + capsule.radius * 6.0)
		_step_t = clampf(0.4 * stats.height / maxf(hspeed, 1.0) * 3.0, 0.22, 0.6)


func _drive(delta: float) -> void:
	var mv := input.move()
	var dir := Basis(Vector3.UP, yaw) * Vector3(mv.x * 0.6, 0, -mv.y)
	var h := Vector3(velocity.x, 0, velocity.z).move_toward(dir * SLEIGH_SPEED, 14.0 * delta)
	velocity.x = h.x
	velocity.z = h.z
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	move_and_slide()


func _weapons(delta: float) -> void:
	fire_cooldown -= delta
	_empty_click -= delta
	if at_home():
		for id in ammo:
			var mx: float = Characters.WEAPONS[id].ammo
			ammo[id] = minf(mx, ammo[id] + mx * 0.5 * delta)
	var n := weapons().size()
	if n > 1:
		if input.just("switch") or input.wheel_switch():
			weapon_index = (weapon_index + 1) % n
		for i in 4:
			if i < n and input.just("w%d" % (i + 1)):
				weapon_index = i
	if can_fire() and input.just("melee") and fire_cooldown <= 0.0:
		var mw := melee_weapon()
		if not mw.is_empty():
			fire_cooldown = mw.interval
			protection = 0.0
			_melee(mw)
			return
	if can_fire() and input.fire() and fire_cooldown <= 0.0:
		var w := current_weapon()
		if out_of_ammo():
			if _empty_click <= 0.0:
				_sfx("empty", 1.0, -10.0)
				_empty_click = 0.4
				_switch_to_loaded()
			return
		var id: String = weapons()[weapon_index]
		if ammo.has(id):
			ammo[id] -= 1.0
		# Shooting ends spawn protection so it can't be used offensively.
		protection = 0.0
		fire_cooldown = w.interval
		_shoot(w)


func melee_weapon() -> Dictionary:
	for id in weapons():
		if Characters.WEAPONS[id].get("melee", false):
			return Characters.WEAPONS[id]
	return {}


func _melee(w: Dictionary) -> void:
	_melee_anim = 1.0
	melee_count += 1
	_sfx("swing", 1.3 - capsule.radius * 0.6, -6.0)
	var xf := camera_transform()
	var excludes: Array[RID] = [get_rid()]
	if sleigh_partner:
		excludes.append(sleigh_partner.get_rid())
	# A small fan of short rays so melee doesn't need pixel-perfect aim.
	for a in [0.0, -0.3, 0.3, -0.6, 0.6]:
		var dir := (Basis(Vector3.UP, a) * -xf.basis.z).normalized()
		var q := PhysicsRayQueryParameters3D.create(xf.origin, xf.origin + dir * (float(w.range) + capsule.radius), 3, excludes)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit and hit.collider is Player and is_foe(hit.collider):
			var victim: Player = hit.collider
			victim.take_damage(w.damage, self)
			# A carrier's melee also shoves, to clear a path home.
			if carrying:
				victim.knock_back(Basis(Vector3.UP, yaw) * Vector3.FORWARD * 14.0 + Vector3.UP * 4.0)
			_sfx("bonk", 1.0, -4.0)
			return


func scoped() -> bool:
	return zooming and zoom_level >= Characters.SCOPE_ZOOM * 0.9


func knock_back(v: Vector3) -> void:
	if dead or is_passenger or protection > 0.0:
		return
	velocity = v
	stagger = 0.4


func _switch_to_loaded() -> void:
	var n := weapons().size()
	for k in range(1, n):
		var i := (weapon_index + k) % n
		var id: String = weapons()[i]
		if not ammo.has(id) or ammo[id] >= 1.0:
			weapon_index = i
			fire_cooldown = 0.3
			return


func _shoot(w: Dictionary) -> void:
	var xf := camera_transform()
	var origin := xf.origin
	var fwd := -xf.basis.z
	var excludes: Array[RID] = [get_rid()]
	if sleigh_partner:
		excludes.append(sleigh_partner.get_rid())
	if w.get("melee", false):
		_melee(w)
		return
	_recoil = 1.0
	shot_count += 1
	var snd := "heal" if w.get("heal", false) else ("throw" if w.projectile else "shoot")
	_sfx(snd, 1.25 - capsule.radius * 0.6, -13.0)
	var spread: float = w.spread * (0.35 if zooming else 1.0)
	for i in int(w.pellets):
		var dir := _spread(fwd, xf.basis, spread)
		if w.projectile:
			game_match.spawn_projectile(self, origin + dir * 0.7 - xf.basis.y * 0.15, dir * float(w.speed), w)
		else:
			var hit := _hitscan(origin, dir, float(w.range), excludes)
			var to: Vector3 = hit.get("position", origin + dir * float(w.range))
			if hit:
				var c = hit.collider
				if c is Player:
					if w.get("heal", false):
						if not is_foe(c):
							c.heal(w.damage)
							hit_marker = 0.1
					elif is_foe(c):
						c.take_damage(w.damage * Characters.falloff_mult(w, origin.distance_to(to)), self)
			game_match.spawn_tracer(origin + xf.basis.x * 0.2 - xf.basis.y * 0.2, to, w.color)


# A remote player aimed at where they saw everyone, which was a little in the past. So their shots
# are checked against targets moved back to that moment (capped), and the world as it is now.
func _hitscan(origin: Vector3, dir: Vector3, length: float, excludes: Array[RID]) -> Dictionary:
	var space := get_world_3d().direct_space_state
	var to := origin + dir * length
	var rewind := 0.0
	if Net.lag_comp and input and input.kind == PlayerInput.Kind.NET and input.view_ms > 0:
		rewind = clampf(Time.get_ticks_msec() - input.view_ms, 0.0, Net.MAX_REWIND_MS)
	if rewind < 20.0:
		return space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, to, 3, excludes))
	var world_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, to, 1, excludes))
	var best := {}
	var best_d := origin.distance_to(world_hit.position) if world_hit else length
	if world_hit:
		best = world_hit
	# The sleigh is a box that moves with its driver; it is checked where it is now.
	var now_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(origin, to, 2, excludes))
	if now_hit and now_hit.collider is Player and now_hit.collider.is_driver:
		var d := origin.distance_to(now_hit.position)
		if d < best_d:
			best_d = d
			best = now_hit
	var then := Time.get_ticks_msec() - rewind
	for p in game_match.players:
		if p == self or p.dead or p.sleigh_partner or p == sleigh_partner or p.collision_layer == 0:
			continue
		var d := _ray_capsule(origin, dir, p.position_at(then), p.capsule.radius, p.capsule.height)
		if d >= 0.0 and d < best_d:
			best_d = d
			best = {"position": origin + dir * d, "collider": p}
	return best


# Distance along a ray (dir normalized) to a standing capsule whose base is at foot, or -1.
static func _ray_capsule(origin: Vector3, dir: Vector3, foot: Vector3, r: float, h: float) -> float:
	var a := foot + Vector3(0, r, 0)
	var b := foot + Vector3(0, maxf(h - r, r), 0)
	var u := b - a
	var w0 := origin - a
	var uu := u.dot(u)
	var ud := u.dot(dir)
	var uw := u.dot(w0)
	var dw := dir.dot(w0)
	var denom := uu - ud * ud
	var t := 0.0
	var s := 0.0
	if denom > 1e-6:
		t = (ud * uw - uu * dw) / denom
		s = clampf((uw + t * ud) / uu, 0.0, 1.0)
	else:
		s = 0.0
	# Closest point on the segment, then the closest point on the ray to it.
	var c := a + u * s
	t = maxf(0.0, (c - origin).dot(dir))
	var dist := (origin + dir * t).distance_to(c)
	if dist > r:
		return -1.0
	return maxf(0.0, t - sqrt(r * r - dist * dist))


func _spread(fwd: Vector3, b: Basis, deg: float) -> Vector3:
	if deg <= 0.0:
		return fwd
	var a := deg_to_rad(deg)
	return (fwd + b.x * randf_range(-a, a) + b.y * randf_range(-a, a)).normalized()


const CHASE_BACK := 4.6
const CHASE_UP := 0.7
const CHASE_SIDE := 0.35


func chase_active() -> bool:
	return third_person and camera != null and not is_driver and not scoped()


# Where this player's own camera is: the eye in first person, or the chase camera.
func view_transform() -> Transform3D:
	if not chase_active():
		return camera_transform()
	return _chase_xf


var _chase_xf := Transform3D()


# Behind and a little above, looking where the player looks (tilted down a touch), pulled in
# wherever the road, walls, a tunnel or cave roof, or the winter house would get in the way.
func _update_chase(delta: float) -> void:
	var eye := camera_transform()
	var b := Basis.from_euler(Vector3(pitch * 0.85 - 0.14, yaw, 0))
	var offset := b * Vector3(CHASE_SIDE, CHASE_UP, CHASE_BACK)
	var want := offset.length()
	var dir := offset / want
	var q := PhysicsRayQueryParameters3D.create(eye.origin, eye.origin + dir * (want + 0.35), 1, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var free := want
	if hit:
		free = maxf(0.3, eye.origin.distance_to(hit.position) - 0.35)
	# Snap in at once when something's in the way, ease back out when it clears.
	_chase_dist = free if free < _chase_dist else move_toward(_chase_dist, free, delta * 6.0)
	_chase_xf = Transform3D(b, eye.origin + dir * _chase_dist)


# What the crosshair points at: where a shot from the eye would land.
func aim_point() -> Vector3:
	var eye := camera_transform()
	var to := eye.origin - eye.basis.z * 150.0
	var q := PhysicsRayQueryParameters3D.create(eye.origin, to, 3, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position if hit else to


func camera_transform() -> Transform3D:
	if is_driver:
		var b := Basis.from_euler(Vector3(pitch * 0.6 - 0.25, yaw, 0))
		var pos := _view_pos() + Basis(Vector3.UP, yaw) * Vector3(0, 3.4, 7.0)
		return Transform3D(b, pos)
	var eye := _view_pos() + Vector3(0, eye_height(), 0)
	return Transform3D(Basis.from_euler(Vector3(pitch, yaw, 0)), eye)


# Downhill: the body tips to match the ground under it (so it banks round the bends and pitches
# on the slopes) and leans into turns the faster it's going. Collision is untouched.
func _update_lean(delta: float) -> void:
	if _lean == null:
		return
	var yaw_rate := wrapf(yaw - _lean_prev_yaw, -PI, PI) / maxf(delta, 0.001)
	var moved := global_position - _lean_prev_pos
	_lean_prev_yaw = yaw
	_lean_prev_pos = global_position
	if not world or not world.downhill() or is_driver or is_passenger or dead:
		_lean_n = Vector3.UP
		_lean_roll = 0.0
		_lean.transform = Transform3D.IDENTITY
		return
	var n := Vector3.UP
	if not swimming:
		var from := global_position + Vector3.UP * 0.5
		var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.DOWN * 1.4, 1, [get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		# A ray that starts inside a shape reports a zero normal; ignore anything that isn't a unit
		# vector pointing upward, or it poisons the smoothed normal below.
		if hit and hit.normal.is_normalized() and hit.normal.y > 0.05:
			n = hit.normal
	if not _lean_n.is_normalized():
		_lean_n = Vector3.UP
	# lerp + normalize rather than slerp: Vector3.slerp builds a rotation axis internally that can
	# come out a hair off unit length, which the engine reports as "axis must be normalized".
	_lean_n = _lean_n.lerp(n, 1.0 - exp(-delta * 10.0)).normalized()
	if not _lean_n.is_normalized():
		_lean_n = Vector3.UP
	var speed := Vector2(moved.x, moved.z).length() / maxf(delta, 0.001)
	var want_roll := clampf(yaw_rate * minf(speed, 30.0) * 0.012, -0.5, 0.5)
	_lean_roll = lerpf(_lean_roll, want_roll, 1.0 - exp(-delta * 6.0))
	# The ground normal in the player's own (yaw-only) frame, tilt capped at 35 degrees.
	var local_n := (global_basis.inverse() * _lean_n).normalized()
	var ang := Vector3.UP.angle_to(local_n)
	var tilt := Basis()
	var axis := Vector3.UP.cross(local_n)
	# Near-zero axis (flat ground, or a normal pointing straight down) has no direction to tip in.
	if ang > 0.01 and axis.length_squared() > 1e-6:
		tilt = Basis(axis.normalized(), minf(ang, deg_to_rad(35.0)))
	_lean.transform = Transform3D(tilt * Basis(Vector3.BACK, _lean_roll), Vector3.ZERO)


func _process(delta: float) -> void:
	if puppet:
		_puppet_smooth(delta)
	render_offset = render_offset.lerp(Vector3.ZERO, 1.0 - exp(-delta * 10.0))
	_belly_t = move_toward(_belly_t, 1.0 if belly else 0.0, delta * 6.0)
	if model and not is_driver:
		model.visible = protection <= 0.0 or fmod(protection, 0.25) > 0.1
	if model:
		model.rotation.x = -PI * 0.5 * _belly_t
		model.position.y = stats.radius * _belly_t
		model.position.z = stats.height * 0.45 * _belly_t
	_update_lean(delta)
	if camera:
		var src: PlayerInput = game_match.client_input if Net.is_client() and game_match.client_input else input
		if src and src.view_toggled() and Game.is_race():
			third_person = not third_person
			_chase_dist = 0.0
		var chase := chase_active()
		if chase:
			_update_chase(delta)
		# In the chase view the body also goes on this player's own view layer, so their camera
		# shows it while their name tag (body layer only) stays hidden from them.
		if chase != _chase_layers and model:
			_chase_layers = chase
			ModelBuilder.set_layers(model, own_layer_bit() | (view_layer_bit() if chase else 0))
		camera.global_transform = view_transform()
		camera.fov = 80.0 / zoom_level
		var mask := 0xFFFFF & ~ALL_VIEW_BITS
		if not is_driver:
			mask &= ~own_layer_bit()
			mask |= view_layer_bit()
		camera.cull_mask = mask
	_animate(delta)
	_update_view_model(delta)


func _held_id() -> String:
	if dead or is_driver:
		return ""
	if _melee_anim > 0.0:
		return _melee_id()
	return weapons()[weapon_index]


func _melee_id() -> String:
	for id in weapons():
		if Characters.WEAPONS[id].get("melee", false):
			return id
	return ""


# Procedural limb swing: legs and the free arm swing with stride, the weapon arm follows aim.
func _animate(delta: float) -> void:
	if model == null:
		return
	_anim_t += delta
	_melee_anim = maxf(0.0, _melee_anim - delta * 3.5)
	_recoil = maxf(0.0, _recoil - delta * 8.0)
	var hspeed := Vector2(velocity.x, velocity.z).length()
	var grounded := (net_on_floor if puppet else is_on_floor()) and not swimming and not belly
	var moving := grounded and hspeed > 0.5 and not is_passenger
	_walk_amp = move_toward(_walk_amp, clampf(hspeed / float(stats.speed), 0.0, 1.0) if moving else 0.0, delta * 5.0)
	if moving:
		_walk_phase += delta * (4.0 + hspeed * 1.1)
	elif swimming:
		_walk_phase += delta * 9.0
	var swing := sin(_walk_phase)

	var legs: Array = model.get_meta("legs")
	var signs: Array = model.get_meta("leg_signs")
	for i in legs.size():
		var leg: Node3D = legs[i]
		var a := swing * float(signs[i]) * 0.7 * _walk_amp
		if is_passenger:
			a = deg_to_rad(80)
		elif swimming:
			a = sin(_anim_t * 10.0 + float(signs[i]) * 1.5) * 0.35
		elif gliding:
			a = -0.6 * float(signs[i]) - 0.2
		elif not grounded and not belly:
			a = 0.35 * float(signs[i]) + 0.15
		leg.rotation.x = a

	var splay := deg_to_rad(float(model.get_meta("splay")))
	var held := _held_id()
	var arm_l: Node3D = (model.get_meta("arm_l") if model.has_meta("arm_l") else null)
	var arm_r: Node3D = (model.get_meta("arm_r") if model.has_meta("arm_r") else null)
	var carry_pose := carrying != null and not dead
	var held_r := held != "" and not WeaponModels.BODY_MELEE.has(held)
	if arm_l:
		var al := -swing * 0.6 * _walk_amp
		if carry_pose:
			al = deg_to_rad(75)
		elif swimming:
			al = _walk_phase
		arm_l.rotation = Vector3(al, 0, -splay * (0.4 if carry_pose else 1.0))
	if arm_r:
		var ar := swing * 0.6 * _walk_amp
		var rz := splay
		if carry_pose and not held_r:
			ar = deg_to_rad(75)
			rz = splay * 0.4
		elif _melee_anim > 0.0:
			# Wind up overhead, then chop down through the target.
			ar = lerpf(deg_to_rad(40), deg_to_rad(170), _melee_anim * _melee_anim)
			rz = splay * 0.3
		elif held != "":
			ar = PI * 0.5 + pitch * 0.8 - _recoil * 0.2
			rz = splay * 0.15
		elif swimming:
			ar = _walk_phase + PI
		arm_r.rotation = Vector3(ar, 0, rz)
	for id in hand_models:
		hand_models[id].visible = id == held

	var bob := absf(swing) * 0.06 * _walk_amp
	model.position.y += bob
	var waddle := char_id == "penguin" or char_id == "snowman"
	model.rotation.z = swing * (0.12 if waddle else 0.03) * _walk_amp
	if _melee_anim > 0.0 and (char_id == "reindeer" or carrying):
		model.rotation.x -= sin(_melee_anim * PI) * 0.35


func _update_view_model(delta: float) -> void:
	if view_root == null:
		return
	var held := _held_id()
	view_root.visible = held != "" and camera != null and not swimming and not scoped() and not chase_active()
	if not view_root.visible:
		return
	for id in view_models:
		view_models[id].visible = id == held
	var bob := Vector3(sin(_walk_phase) * 0.012, -absf(cos(_walk_phase)) * 0.014, 0) * _walk_amp
	var offset := Vector3(0.16, -0.15, -0.36) + bob + Vector3(0, 0, 0.035 * _recoil)
	var rot := Vector3(0.12 * _recoil, 0, 0)
	if _melee_anim > 0.0:
		var t := 1.0 - _melee_anim
		rot = Vector3(lerpf(0.9, -1.1, t), lerpf(0.4, -0.3, t), lerpf(-0.6, 0.3, t))
		offset += Vector3(-0.06 * t, 0.07 * (1.0 - t), -0.03)
	var xf := camera_transform() * Transform3D(Basis.from_euler(rot), offset)
	view_root.global_transform = xf


func heal(amount: float) -> void:
	if dead:
		return
	hp = minf(hp + amount, stats.hp)


func take_damage(amount: float, attacker: Player) -> void:
	if dead:
		return
	if is_driver and sleigh_partner:
		sleigh_partner._apply_damage(amount * 0.5, attacker)
		amount *= 0.5
	_apply_damage(amount, attacker)


func _apply_damage(amount: float, attacker: Player) -> void:
	if dead or protection > 0.0:
		return
	hp -= amount
	if hurt_flash <= 0.1:
		_sfx("hurt", 1.0, -8.0)
	hurt_flash = 0.25
	if attacker:
		if attacker.hit_marker <= 0.05:
			attacker._sfx("hit", 1.0, -6.0)
		attacker.hit_marker = 0.15
	if hp <= 0.0:
		die(attacker)


# The room hears its own on-screen players at full volume and phone players by distance.
func _sfx(sound: String, pitch := 1.0, volume_db := 0.0) -> void:
	# A predicted player's sounds still come from the host's snapshots, so they don't play twice.
	if predicted:
		return
	if input == null or input.kind != PlayerInput.Kind.NET:
		Sfx.play(sound, pitch, volume_db)
	else:
		Sfx.play_at(sound, global_position, pitch, volume_db)


func die(killer: Player) -> void:
	if dead:
		return
	if sleigh_partner:
		game_match.split_sleigh(self)
	dead = true
	if input:
		input.touch_zoom_on = false
	_sfx("splat")
	hp = 0.0
	respawn_timer = world.respawn_time()
	game_match.on_player_died(self, killer)
	visible = false
	collision_layer = 0
	collision_mask = 0
	velocity = Vector3.ZERO


func _respawn() -> void:
	if pending_class != "" and pending_class != char_id:
		change_class(pending_class)
		game_match.announce("%s is back as a %s" % [label(), stats.name])
	pending_class = ""
	dead = false
	hp = stats.hp
	visible = true
	collision_layer = 2
	collision_mask = 3
	weapon_index = 0
	refill_ammo()
	protection = world.spawn_protection()
	belly = false
	swimming = false
	_set_swim_body(false)
	place_at_spawn()
	_hist.clear()


# Swap this player to another class in place: body, hitbox, weapons and ammo. Runs on the host
# for the real change and on clients when a snapshot shows the new class.
func change_class(id: String) -> void:
	if id == char_id or not Characters.CLASSES.has(id):
		return
	char_id = id
	stats = Characters.CLASSES[id]
	capsule.radius = stats.radius
	capsule.height = maxf(stats.height, stats.radius * 2.0)
	col_shape.position.y = capsule.height * 0.5
	_set_swim_body(swimming)
	hp = minf(hp, stats.hp)
	if view_root:
		remove_child(view_root)
		view_root.queue_free()
	view_models.clear()
	hand_models.clear()
	var was_visible := model.visible
	_lean.remove_child(model)
	model.queue_free()
	model = ModelBuilder.build(char_id, Game.TEAM_COLORS[team])
	model.visible = was_visible
	_lean.add_child(model)
	_build_weapon_models()
	ModelBuilder.set_layers(self, own_layer_bit())
	if _chase_layers:
		ModelBuilder.set_layers(model, own_layer_bit() | view_layer_bit())
	_build_view_models()
	name_tag.text = label()
	name_tag.position.y = stats.height + 0.45
	ammo.clear()
	refill_ammo()
	weapon_index = 0
	air_jumps = 0
	gliding = false
	belly = false
	_belly_t = 0.0
	zooming = false
	zoom_level = 1.0


# Why this living player can't swap class right now, or "" if they can.
func class_block_reason() -> String:
	if carrying:
		return "Can't change class while carrying a present"
	if sleigh_partner:
		return "Leave the sleigh to change class"
	if not at_home():
		return "Change class at your home base, or while splatted"
	if class_cooldown > 0.0:
		return "Class change ready in %d s" % ceili(class_cooldown)
	return ""


# Host: a class change asked for by this player's device. Splatted players respawn as the new
# class; living ones swap on the spot at their home base, keeping their share of HP.
func try_change_class(id: String) -> void:
	if not Characters.CLASSES.has(id) or not game_match.class_change_allowed():
		return
	if dead:
		pending_class = "" if id == char_id else id
		return
	if id == char_id or class_block_reason() != "":
		return
	var share := hp / float(stats.hp)
	change_class(id)
	hp = maxf(1.0, share * float(stats.hp))
	class_cooldown = CLASS_SWAP_COOLDOWN
	var who := display_name if display_name != "" else "P%d" % (slot + 1)
	game_match.announce("%s switched to %s" % [who, stats.name])


# The class picker, run for the device that controls this player (local players on the host,
# the client's own player on a phone or PC). Movement and buttons are held off while it's open.
const PICKER_BLOCKS := ["move", "fire", "jump", "switch", "interact", "drop", "melee", "zoom", "w1", "w2", "w3", "w4"]
var _picker_input: PlayerInput
var _picker_release := false


func picker_tick(inp: PlayerInput) -> void:
	if inp == null or inp.kind == PlayerInput.Kind.NET:
		return
	if not game_match.class_change_allowed():
		close_picker()
	elif inp.just("class"):
		if picker_open:
			close_picker()
		else:
			open_picker(inp)
	elif picker_open:
		var n := Characters.ORDER.size()
		if inp.just("left"):
			picker_index = posmod(picker_index - 1, n)
		if inp.just("right"):
			picker_index = posmod(picker_index + 1, n)
		if inp.just("leave"):
			close_picker()
		elif inp.just("confirm"):
			picker_choose(picker_index)
	# Keep buttons held off until the key that closed the picker is let go, so Space doesn't jump.
	if _picker_release and not picker_open and _picker_input:
		if not (inp.held("confirm") or inp.held("leave") or inp.held("class")):
			_picker_release = false
			for a in PICKER_BLOCKS:
				_picker_input.forced.erase(a)


func open_picker(inp: PlayerInput) -> void:
	picker_open = true
	_picker_release = false
	_picker_input = inp
	picker_index = maxi(0, Characters.ORDER.find(pending_class if pending_class != "" else char_id))
	for a in PICKER_BLOCKS:
		inp.forced[a] = Vector2.ZERO if a == "move" else false
	inp.touch_zoom_on = false


func close_picker() -> void:
	if not picker_open:
		return
	picker_open = false
	_picker_release = true


func picker_choose(i: int) -> void:
	picker_index = i
	var id: String = Characters.ORDER[i]
	if not dead and id != char_id and class_block_reason() != "":
		return
	game_match.request_class(self, id)
	close_picker()


func enter_sleigh(partner: Player, as_driver: bool) -> void:
	sleigh_partner = partner
	is_driver = as_driver
	is_passenger = not as_driver
	if as_driver:
		col_shape.shape = sleigh_box
		col_shape.position = Vector3(0, 0.8, 0.3)
		model.visible = false
		name_tag.visible = false
		sleigh_model = ModelBuilder.build_sleigh(Game.TEAM_COLORS[team])
		add_child(sleigh_model)
		global_position.y += 0.3
	else:
		collision_layer = 0
		collision_mask = 0


func leave_sleigh() -> void:
	var was_driver := is_driver
	sleigh_partner = null
	is_driver = false
	is_passenger = false
	if was_driver:
		col_shape.shape = capsule
		col_shape.position = Vector3(0, capsule.height * 0.5, 0)
		model.visible = true
		name_tag.visible = Game.name_tags
		if sleigh_model:
			sleigh_model.queue_free()
			sleigh_model = null
	elif not dead:
		collision_layer = 2
		collision_mask = 3
		model.rotation.y = 0.0
		global_position += Basis(Vector3.UP, rotation.y) * Vector3(2.0, 0.5, 0)


# Sent 30 times a second per player, so it is packed as plain 32-bit floats (about half the size
# of a mixed array). decode_state turns it back into the readable layout net_apply_state uses.
func net_state() -> PackedFloat32Array:
	var flags := int(dead) | int(swimming) << 1 | int(belly) << 2 | int(gliding) << 3 | int(is_on_floor()) << 4 \
		| int(is_driver) << 5 | int(is_passenger) << 6 | int(zooming) << 7 | int(frozen) << 8
	var out := PackedFloat32Array([slot, global_position.x, global_position.y, global_position.z, yaw, pitch,
		velocity.x, velocity.y, velocity.z, hp, flags, weapon_index, protection, respawn_timer, zoom_level,
		hurt_flash, hit_marker, shot_count, melee_count, sleigh_partner.slot if sleigh_partner else -1,
		input.last_seq if input and input.kind == PlayerInput.Kind.NET else -1, air_jumps, stagger,
		Characters.ORDER.find(char_id), class_cooldown])
	for id in weapons():
		out.append(ammo.get(id, -1.0))
	return out


# Indices after decoding: 0 slot, 1 position, 2 yaw, 3 pitch, 4 velocity, 5 hp, 6 flags, 7 weapon,
# 8 ammo list, 9 protection, 10 respawn timer, 11 zoom, 12 hurt flash, 13 hit marker, 14 shots,
# 15 melees, 16 sleigh partner slot, 17 last input seq the host used, 18 air jumps, 19 stagger,
# 20 class id, 21 class swap cooldown.
static func decode_state(f: PackedFloat32Array) -> Array:
	var ammo_list := []
	for i in range(25, f.size()):
		ammo_list.append(f[i])
	return [int(f[0]), Vector3(f[1], f[2], f[3]), f[4], f[5], Vector3(f[6], f[7], f[8]), f[9], int(f[10]),
		int(f[11]), ammo_list, f[12], f[13], f[14], f[15], f[16], int(f[17]), int(f[18]), int(f[19]),
		int(f[20]), int(f[21]), f[22], Characters.ORDER[clampi(int(f[23]), 0, Characters.ORDER.size() - 1)], f[24]]


# own = this client's player: it keeps its locally aimed yaw and pitch. host_ms = the snapshot's host time.
func net_apply_state(st: Array, own: bool, by_slot: Dictionary, host_ms := 0) -> void:
	if st.size() > 21:
		if st[20] != char_id:
			change_class(st[20])
			if pending_class == char_id:
				pending_class = ""
		class_cooldown = st[21]
	var was_dead := dead
	var was_swimming := swimming
	var old_hp := hp
	var old_marker := hit_marker
	net_target = st[1]
	if own and not (was_dead and not (int(st[6]) & 1)):
		pass
	else:
		yaw = st[2]
		pitch = st[3]
	net_target_yaw = st[2]
	net_target_pitch = st[3]
	var flags: int = st[6]
	# Held still (loading, countdown): don't run ahead of the host, or the player creeps forward
	# and snaps back.
	frozen = flags & 256 != 0
	var predicting: bool = own and predicted and st.size() > 19 and not (flags & 1) and not frozen and int(st[16]) < 0 \
		and sleigh_partner == null and not game_match.match_over
	if not predicting:
		velocity = st[4]
		swimming = flags & 2 != 0
		belly = flags & 4 != 0
		gliding = flags & 8 != 0
		zooming = flags & 128 != 0
		zoom_level = st[11]
	hp = st[5]
	dead = flags & 1 != 0
	if was_dead and not dead:
		pending_class = ""
	net_on_floor = flags & 16 != 0
	weapon_index = st[7]
	var ammo_list: Array = st[8]
	for i in mini(ammo_list.size(), weapons().size()):
		if float(ammo_list[i]) >= 0.0:
			ammo[weapons()[i]] = ammo_list[i]
	protection = st[9]
	respawn_timer = st[10]
	hurt_flash = st[12]
	hit_marker = maxf(hit_marker, st[13])
	if int(st[14]) != shot_count:
		shot_count = st[14]
		_recoil = 1.0
		if own:
			var w := current_weapon()
			Sfx.play("heal" if w.get("heal", false) else ("throw" if w.projectile else "shoot"), 1.25 - capsule.radius * 0.6, -13.0)
	if int(st[15]) != melee_count:
		melee_count = st[15]
		_melee_anim = 1.0
	var partner_slot: int = st[16]
	var driver := flags & 32 != 0
	if partner_slot >= 0 and sleigh_partner == null and by_slot.has(partner_slot):
		enter_sleigh(by_slot[partner_slot], driver)
	elif partner_slot < 0 and sleigh_partner != null:
		leave_sleigh()
	visible = not dead
	# Phones only get the sounds that matter to their own player; the TV plays the rest.
	if own:
		if dead and not was_dead:
			Sfx.play("splat")
		elif hp < old_hp - 0.5:
			Sfx.play("hurt", 1.0, -8.0)
		if hit_marker > 0.1 and old_marker <= 0.05:
			Sfx.play("hit", 1.0, -6.0)
		if (flags & 2 != 0) and not was_swimming:
			Sfx.play("splash", 1.0, -6.0)
	if predicting:
		# Snapshots land between physics ticks, but re-running movement has to happen inside one
		# (move_and_slide uses the frame's delta), so the newest one waits for the next tick.
		_reconcile_next = [st, flags, not _pred_active or was_dead != dead or _reconcile_next.size() > 2 and _reconcile_next[2]]
		_pred_active = true
		return
	if own and predicted:
		_pred_active = false
		game_match.pending_cmds.clear()
	var teleport := was_dead != dead or global_position.distance_to(net_target) > 6.0
	if teleport:
		global_position = net_target
		net_buf.clear()
	if host_ms > 0:
		net_buf.append([host_ms, net_target, net_target_yaw, net_target_pitch])
		if net_buf.size() > 30:
			net_buf.pop_front()


func apply_pending_reconcile() -> void:
	if _reconcile_next.is_empty():
		return
	var r := _reconcile_next
	_reconcile_next = []
	_reconcile(r[0], r[1], r[2])


# Client, my own predicted player: start from the host's state for the last command it used,
# re-run the commands it hasn't seen yet, and smooth away whatever difference that makes.
func _reconcile(st: Array, flags: int, hard: bool) -> void:
	var ack: int = st[17]
	var pending: Array = game_match.pending_cmds
	var acked_held := -1
	while not pending.is_empty() and pending[0][0] <= ack:
		acked_held = pending.pop_front()[4]
	if hard:
		global_position = st[1]
		velocity = st[4]
		_phys_prev = global_position
		_phys_cur = global_position
		render_offset = Vector3.ZERO
		return
	if acked_held >= 0:
		input.net_reset_prev(acked_held)
	var before := global_position
	var was_swim := swimming
	global_position = st[1]
	velocity = st[4]
	swimming = flags & 2 != 0
	belly = flags & 4 != 0
	gliding = flags & 8 != 0
	air_jumps = st[18]
	stagger = st[19]
	if swimming != was_swim:
		_set_swim_body(swimming)
	var dt := 1.0 / Engine.physics_ticks_per_second
	for cmd in pending:
		game_match.feed_prediction(cmd)
		predict_step(dt, true)
	var err := global_position - before
	if err.length() > 4.0:
		# Too far to glide (a knock-back, or a long stall): jump straight there.
		render_offset = Vector3.ZERO
		_phys_prev = global_position
		_phys_cur = global_position
	else:
		render_offset -= err
		_phys_prev += err
		_phys_cur += err
	game_match.last_correction = err.length()


func _puppet_smooth(delta: float) -> void:
	if can_predict():
		rotation.y = yaw
		return
	if not net_buf.is_empty() and Net.clock_ready() and not (camera and camera.current):
		_play_buffered()
	else:
		var k := 1.0 - exp(-delta * 30.0)
		global_position = global_position.lerp(net_target, k)
		if not (camera and camera.current):
			yaw = lerp_angle(yaw, net_target_yaw, k)
			pitch = lerpf(pitch, net_target_pitch, k)
	if is_passenger and sleigh_partner:
		rotation.y = sleigh_partner.yaw
		model.rotation.y = yaw - sleigh_partner.yaw
	else:
		rotation.y = yaw


# Show where the host had this player a fixed moment ago, blending the two snapshots around it.
func _play_buffered() -> void:
	var t := Net.host_now_ms() - Net.interp_delay_ms()
	var first: Array = net_buf[0]
	var last: Array = net_buf[-1]
	var a: Array = first
	var b: Array = first
	if t >= last[0]:
		a = last
		b = last
	elif t > first[0]:
		for i in range(1, net_buf.size()):
			if net_buf[i][0] >= t:
				a = net_buf[i - 1]
				b = net_buf[i]
				break
	var span := float(b[0] - a[0])
	var f := clampf((t - a[0]) / span, 0.0, 1.0) if span > 0.0 else 1.0
	global_position = (a[1] as Vector3).lerp(b[1], f)
	yaw = lerp_angle(a[2], b[2], f)
	pitch = lerpf(a[3], b[3], f)
	while net_buf.size() > 2 and net_buf[1][0] < t - 50.0:
		net_buf.pop_front()
