class_name AmmoBell
extends Node3D

# A golden Christmas bell that refills ammo, then rings back in after a while.

const RADIUS := 1.5
const RESPAWN := 20.0

var active := true
var _timer := 0.0
var _t := 0.0
var _spin: Node3D


func _ready() -> void:
	_spin = Node3D.new()
	add_child(_spin)
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(1.0, 0.78, 0.2)
	gold.metallic = 0.8
	gold.roughness = 0.3
	gold.emission_enabled = true
	gold.emission = Color(0.5, 0.35, 0.05)
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.85, 0.1, 0.12)
	var body := CylinderMesh.new()
	body.top_radius = 0.18
	body.bottom_radius = 0.42
	body.height = 0.55
	_part(body, gold, Vector3(0, 0.9, 0))
	var lip := CylinderMesh.new()
	lip.top_radius = 0.42
	lip.bottom_radius = 0.48
	lip.height = 0.08
	_part(lip, gold, Vector3(0, 0.6, 0))
	var dome := SphereMesh.new()
	dome.radius = 0.19
	dome.height = 0.24
	_part(dome, gold, Vector3(0, 1.17, 0))
	var clapper := SphereMesh.new()
	clapper.radius = 0.1
	clapper.height = 0.2
	_part(clapper, gold, Vector3(0, 0.55, 0))
	var bow := BoxMesh.new()
	bow.size = Vector3(0.5, 0.12, 0.12)
	_part(bow, red, Vector3(0, 1.3, 0))
	var knot := BoxMesh.new()
	knot.size = Vector3(0.14, 0.18, 0.16)
	_part(knot, red, Vector3(0, 1.3, 0))
	var light := OmniLight3D.new()
	light.light_color = Color(1, 0.8, 0.3)
	light.light_energy = 0.8
	light.omni_range = 3.0
	light.position = Vector3(0, 0.9, 0)
	_spin.add_child(light)


func _part(mesh: Mesh, mat: Material, pos: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	_spin.add_child(mi)


func _process(delta: float) -> void:
	_t += delta
	_spin.rotation.y = _t * 1.5
	_spin.position.y = sin(_t * 2.5) * 0.12
	_spin.rotation.z = sin(_t * 4.0) * 0.12
	visible = active


# Host only: hands out ammo to the first player who needs it and counts down to the respawn.
func tick(delta: float, players: Array) -> Player:
	if not active:
		_timer -= delta
		if _timer <= 0.0:
			active = true
		return null
	for p in players:
		if p.dead or not p.ammo_needs_refill():
			continue
		var d: Vector3 = p.global_position - global_position
		if Vector2(d.x, d.z).length() < RADIUS and absf(d.y) < 2.5:
			p.refill_ammo()
			active = false
			_timer = RESPAWN
			return p
	return null
