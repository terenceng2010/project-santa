class_name Projectile
extends Node3D

var shooter: Player
var weapon: Dictionary
var velocity := Vector3.ZERO
var life := 4.0
var game_match: Node
var net_id := 0


func setup(p_shooter: Player, pos: Vector3, vel: Vector3, w: Dictionary, p_match: Node) -> void:
	shooter = p_shooter
	weapon = w
	velocity = vel
	game_match = p_match
	position = pos
	var mi := MeshInstance3D.new()
	mi.mesh = p_match._unit_sphere
	mi.scale = Vector3.ONE * float(w.get("size", 0.15)) * 2.0
	if w.get("shape", "") == "arrow":
		mi.scale = Vector3(0.05, 0.05, 0.8)
	mi.material_override = p_match.fx_mat("projectile", w.color)
	add_child(mi)
	_face_velocity()


func _face_velocity() -> void:
	if velocity.length_squared() > 0.01 and absf(velocity.normalized().y) < 0.999:
		look_at(global_position + velocity if is_inside_tree() else position + velocity, Vector3.UP)


func _physics_process(delta: float) -> void:
	life -= delta
	if life <= 0.0:
		queue_free()
		return
	velocity.y -= float(weapon.get("gravity", 0.0)) * delta
	var from := global_position
	var to := from + velocity * delta
	var excludes: Array[RID] = []
	if is_instance_valid(shooter):
		excludes.append(shooter.get_rid())
		if shooter.sleigh_partner:
			excludes.append(shooter.sleigh_partner.get_rid())
	var q := PhysicsRayQueryParameters3D.create(from, to, 3, excludes)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		_impact(hit.position, hit.collider)
		return
	global_position = to
	if weapon.get("shape", "") == "arrow":
		_face_velocity()


func _impact(pos: Vector3, collider: Object) -> void:
	var splash := float(weapon.get("splash", 0.0))
	if splash > 0.0:
		game_match.splash(pos, splash, weapon.damage, shooter)
	elif collider is Player and is_instance_valid(shooter) and shooter.is_foe(collider):
		collider.take_damage(weapon.damage, shooter)
	game_match.spawn_puff(pos, weapon.color, maxf(splash, 0.5))
	queue_free()
