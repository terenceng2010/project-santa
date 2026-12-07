class_name Player
extends CharacterBody3D

const GRAVITY := 20.0
const RESPAWN_TIME := 4.0
const SLEIGH_SPEED := 18.0
const SLEIGH_SEAT := Vector3(0, 0.55, 1.2)
const PICKUP_SPEED_MULT := 0.85
const SPAWN_PROTECTION := 3.0

var slot := 0
var team := 0
var char_id := "santa"
var stats: Dictionary
var input: PlayerInput
var game_match: Node
var world: World
var camera: Camera3D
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

var sleigh_partner: Player = null
var is_driver := false
var is_passenger := false

var model: Node3D
var sleigh_model: Node3D
var name_tag: Label3D
var col_shape: CollisionShape3D
var capsule: CapsuleShape3D
var sleigh_box: BoxShape3D


func setup(p_slot: int, p_team: int, p_char: String, p_input: PlayerInput, p_match: Node, p_world: World) -> void:
	slot = p_slot
	team = p_team
	char_id = p_char
	input = p_input
	game_match = p_match
	world = p_world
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
	add_child(model)
	name_tag = Label3D.new()
	name_tag.text = "P%d %s" % [slot + 1, stats.name]
	name_tag.modulate = tc.lightened(0.3)
	name_tag.outline_size = 8
	name_tag.font_size = 48
	name_tag.pixel_size = 0.006
	name_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_tag.no_depth_test = false
	name_tag.position.y = stats.height + 0.45
	add_child(name_tag)
	ModelBuilder.set_layers(self, own_layer_bit())


func own_layer_bit() -> int:
	return 1 << (slot + 1)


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
	var c := world.base_center(team)
	return Vector2(global_position.x - c.x, global_position.z - c.z).length() < AMMO_REFILL_RADIUS


func current_weapon() -> Dictionary:
	return Characters.WEAPONS[weapons()[weapon_index]]


func eye_height() -> float:
	return lerpf(stats.height * 0.88, stats.radius * 2.0, _belly_t)


func can_fire() -> bool:
	return not dead and carrying == null and not is_driver


func center() -> Vector3:
	return global_position + Vector3(0, stats.height * 0.5, 0)


func place_at_spawn() -> void:
	global_position = world.spawn_point(team)
	yaw = world.spawn_yaw(team)
	pitch = 0.0
	velocity = Vector3.ZERO
	rotation.y = yaw


func _physics_process(delta: float) -> void:
	input.poll()
	hurt_flash = maxf(0.0, hurt_flash - delta)
	hit_marker = maxf(0.0, hit_marker - delta)
	regrab_cooldown = maxf(0.0, regrab_cooldown - delta)
	protection = maxf(0.0, protection - delta)
	stagger = maxf(0.0, stagger - delta)
	if game_match.match_over:
		return
	if dead:
		respawn_timer -= delta
		if respawn_timer <= 0.0:
			_respawn()
		return

	var lk := input.look(delta)
	yaw = wrapf(yaw + lk.x, -PI, PI)
	pitch = clampf(pitch + lk.y, deg_to_rad(-85), deg_to_rad(85))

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


func _move(delta: float) -> void:
	var mv := input.move()
	var flat_basis := Basis(Vector3.UP, yaw)
	var dir := flat_basis * Vector3(mv.x, 0, -mv.y)
	var speed: float = stats.speed
	if carrying:
		speed *= PICKUP_SPEED_MULT
	var was_swimming := swimming
	var probe: float = stats.radius if swimming else stats.height * 0.35
	swimming = world.is_in_water(global_position + Vector3(0, probe, 0))
	if swimming != was_swimming:
		_set_swim_body(swimming)
	if swimming and not was_swimming:
		Sfx.play("splash", 1.0, clampf(-velocity.y * 0.8 - 6.0, -10.0, 2.0))
	elif was_swimming and not swimming and velocity.y > 0.0:
		Sfx.play("splash", 1.4, -8.0)
	if swimming:
		_stroke_t -= delta
		if _stroke_t <= 0.0 and mv != Vector2.ZERO:
			var fast := char_id == "penguin"
			Sfx.play("stroke", 1.3 if fast else 0.9, -6.0)
			if randf() < 0.5:
				Sfx.play("bubble", randf_range(0.8, 1.4), -12.0)
			_stroke_t = 0.35 if fast else 0.7

	if swimming:
		belly = true
		var swim_speed: float = speed * stats.swim
		# Everyone swims where they look, so any character can dive into the channels.
		var look_basis := Basis.from_euler(Vector3(pitch, yaw, 0))
		var target := look_basis * Vector3(mv.x, 0, -mv.y) * swim_speed
		velocity = velocity.lerp(target, clampf(5.0 * delta, 0.0, 1.0))
		if mv == Vector2.ZERO:
			var float_y: float = World.WATER_Y - stats.radius - 0.3
			velocity.y = lerpf(velocity.y, clampf((float_y - global_position.y) * 3.0, -2.0, 2.0), 3.0 * delta)
		if input.just("jump") and global_position.y > World.WATER_Y - stats.radius * 2.0 - 0.6:			velocity.y = 8.5
	else:
		var on_ice := is_on_floor() and world.is_on_ice(global_position)
		var was_belly := belly
		belly = world.is_on_ice(global_position) and global_position.y < 0.4 and stats.get("ice_slide", false)
		if belly and not was_belly:
			Sfx.play("slide")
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
					Sfx.play("glide", 1.0, -9.0)
					_glide_snd = 0.7
			if input.just("jump") and air_jumps > 0:
				air_jumps -= 1
				velocity.y = stats.jump * 0.9
	move_and_slide()
	_footsteps(delta)
	if global_position.y < -20.0:
		die(null)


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
		Sfx.play("step_ice" if ice else "step_snow", pitch, -10.0 + capsule.radius * 6.0)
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
	if carrying and not dead and input.just("melee") and fire_cooldown <= 0.0:
		fire_cooldown = 1.2
		_body_check()
		return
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
				Sfx.play("empty", 1.0, -10.0)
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
	Sfx.play("swing", 1.3 - capsule.radius * 0.6, -6.0)
	var xf := camera_transform()
	var excludes: Array[RID] = [get_rid()]
	if sleigh_partner:
		excludes.append(sleigh_partner.get_rid())
	# A small fan of short rays so melee doesn't need pixel-perfect aim.
	for a in [0.0, -0.3, 0.3, -0.6, 0.6]:
		var dir := (Basis(Vector3.UP, a) * -xf.basis.z).normalized()
		var q := PhysicsRayQueryParameters3D.create(xf.origin, xf.origin + dir * (float(w.range) + capsule.radius), 3, excludes)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit and hit.collider is Player and hit.collider.team != team:
			hit.collider.take_damage(w.damage, self)
			Sfx.play("bonk", 1.0, -4.0)
			return


# Present carriers can shoulder-barge: a short lunge that shoves enemies back without dropping the present.
func _body_check() -> void:
	var fwd := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	velocity += fwd * 7.0
	Sfx.play("swing", 0.8, -6.0)
	var origin := center()
	var excludes: Array[RID] = [get_rid()]
	for a in [0.0, -0.4, 0.4]:
		var dir := Basis(Vector3.UP, a) * fwd
		var q := PhysicsRayQueryParameters3D.create(origin, origin + dir * (capsule.radius + 1.6), 3, excludes)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit and hit.collider is Player and hit.collider.team != team:
			var victim: Player = hit.collider
			victim.take_damage(Characters.body_check_damage(stats), self)
			victim.knock_back(fwd * 14.0 + Vector3.UP * 4.0)
			Sfx.play("bonk", 0.8, -3.0)
			return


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
	var snd := "heal" if w.get("heal", false) else ("throw" if w.projectile else "shoot")
	Sfx.play(snd, 1.25 - capsule.radius * 0.6, -13.0)
	for i in int(w.pellets):
		var dir := _spread(fwd, xf.basis, w.spread)
		if w.projectile:
			game_match.spawn_projectile(self, origin + dir * 0.7 - xf.basis.y * 0.15, dir * float(w.speed), w)
		else:
			var to := origin + dir * float(w.range)
			var q := PhysicsRayQueryParameters3D.create(origin, to, 3, excludes)
			var hit := get_world_3d().direct_space_state.intersect_ray(q)
			if hit:
				to = hit.position
				var c = hit.collider
				if c is Player:
					if w.get("heal", false):
						if c.team == team:
							c.heal(w.damage)
							hit_marker = 0.1
					elif c.team != team:
						c.take_damage(w.damage * Characters.falloff_mult(w, origin.distance_to(to)), self)
			game_match.spawn_tracer(origin + xf.basis.x * 0.2 - xf.basis.y * 0.2, to, w.color)


func _spread(fwd: Vector3, b: Basis, deg: float) -> Vector3:
	if deg <= 0.0:
		return fwd
	var a := deg_to_rad(deg)
	return (fwd + b.x * randf_range(-a, a) + b.y * randf_range(-a, a)).normalized()


func camera_transform() -> Transform3D:
	if is_driver:
		var b := Basis.from_euler(Vector3(pitch * 0.6 - 0.25, yaw, 0))
		var pos := global_position + Basis(Vector3.UP, yaw) * Vector3(0, 3.4, 7.0)
		return Transform3D(b, pos)
	var eye := global_position + Vector3(0, eye_height(), 0)
	return Transform3D(Basis.from_euler(Vector3(pitch, yaw, 0)), eye)


func _process(delta: float) -> void:
	_belly_t = move_toward(_belly_t, 1.0 if belly else 0.0, delta * 6.0)
	if model and not is_driver:
		model.visible = protection <= 0.0 or fmod(protection, 0.25) > 0.1
	if model:
		model.rotation.x = -PI * 0.5 * _belly_t
		model.position.y = stats.radius * _belly_t
		model.position.z = stats.height * 0.45 * _belly_t
	if camera:
		camera.global_transform = camera_transform()
		var mask := 0xFFFFF
		if not is_driver:
			mask &= ~own_layer_bit()
		camera.cull_mask = mask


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
		Sfx.play("hurt", 1.0, -8.0)
	hurt_flash = 0.25
	if attacker:
		if attacker.hit_marker <= 0.05:
			Sfx.play("hit", 1.0, -6.0)
		attacker.hit_marker = 0.15
	if hp <= 0.0:
		die(attacker)


func die(killer: Player) -> void:
	if dead:
		return
	if sleigh_partner:
		game_match.split_sleigh(self)
	dead = true
	Sfx.play("splat")
	hp = 0.0
	respawn_timer = RESPAWN_TIME
	game_match.on_player_died(self, killer)
	visible = false
	collision_layer = 0
	collision_mask = 0
	velocity = Vector3.ZERO


func _respawn() -> void:
	dead = false
	hp = stats.hp
	visible = true
	collision_layer = 2
	collision_mask = 3
	weapon_index = 0
	refill_ammo()
	protection = SPAWN_PROTECTION
	belly = false
	swimming = false
	_set_swim_body(false)
	place_at_spawn()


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
		name_tag.visible = true
		if sleigh_model:
			sleigh_model.queue_free()
			sleigh_model = null
	elif not dead:
		collision_layer = 2
		collision_mask = 3
		model.rotation.y = 0.0
		global_position += Basis(Vector3.UP, rotation.y) * Vector3(2.0, 0.5, 0)
