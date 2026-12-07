class_name Player
extends CharacterBody3D

const GRAVITY := 20.0
const RESPAWN_TIME := 4.0
const SLEIGH_SPEED := 18.0
const SLEIGH_SEAT := Vector3(0, 0.55, 1.2)
const PICKUP_SPEED_MULT := 0.85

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


func current_weapon() -> Dictionary:
	return Characters.WEAPONS[weapons()[weapon_index]]


func eye_height() -> float:
	return stats.height * 0.88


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
	swimming = world.is_in_water(global_position + Vector3(0, stats.height * 0.35, 0))

	if swimming:
		var swim_speed: float = speed * stats.swim
		if char_id == "penguin":
			var look_basis := Basis.from_euler(Vector3(pitch, yaw, 0))
			var target := look_basis * Vector3(mv.x, 0, -mv.y) * swim_speed
			velocity = velocity.lerp(target, clampf(6.0 * delta, 0.0, 1.0))
			if mv == Vector2.ZERO:
				velocity.y = lerpf(velocity.y, 1.5, 2.0 * delta)
		else:
			var target_h := dir * swim_speed
			velocity.x = lerpf(velocity.x, target_h.x, 5.0 * delta)
			velocity.z = lerpf(velocity.z, target_h.z, 5.0 * delta)
			# Float with head above the water line.
			var float_y: float = World.WATER_Y - stats.height * 0.55
			velocity.y = lerpf(velocity.y, (float_y - global_position.y) * 4.0, 5.0 * delta)
		if input.just("jump") and global_position.y > World.WATER_Y - stats.height:
			velocity.y = 8.5
	else:
		var on_ice := is_on_floor() and world.is_on_ice(global_position)
		var accel := 45.0 if is_on_floor() else 12.0
		if on_ice:
			if stats.get("ice_slide", false):
				speed *= 1.6
				accel = 10.0
			else:
				accel = 4.0
		var target := dir * speed
		var h := Vector3(velocity.x, 0, velocity.z).move_toward(target, accel * delta)
		velocity.x = h.x
		velocity.z = h.z
		if is_on_floor():
			air_jumps = 1 if stats.get("double_jump", false) else 0
			if input.just("jump"):
				velocity.y = stats.jump
		else:
			velocity.y -= GRAVITY * delta
			if input.just("jump") and air_jumps > 0:
				air_jumps -= 1
				velocity.y = stats.jump * 0.9
	move_and_slide()
	if global_position.y < -20.0:
		die(null)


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
	var n := weapons().size()
	if n > 1:
		if input.just("switch") or input.wheel_switch():
			weapon_index = (weapon_index + 1) % n
		for i in 3:
			if i < n and input.just("w%d" % (i + 1)):
				weapon_index = i
	if can_fire() and input.fire() and fire_cooldown <= 0.0:
		var w := current_weapon()
		fire_cooldown = w.interval
		_shoot(w)


func _shoot(w: Dictionary) -> void:
	var xf := camera_transform()
	var origin := xf.origin
	var fwd := -xf.basis.z
	var excludes: Array[RID] = [get_rid()]
	if sleigh_partner:
		excludes.append(sleigh_partner.get_rid())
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
						c.take_damage(w.damage, self)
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


func _process(_delta: float) -> void:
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
	if dead:
		return
	hp -= amount
	hurt_flash = 0.25
	if attacker:
		attacker.hit_marker = 0.15
	if hp <= 0.0:
		die(attacker)


func die(killer: Player) -> void:
	if dead:
		return
	if sleigh_partner:
		game_match.split_sleigh(self)
	dead = true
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
