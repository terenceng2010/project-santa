class_name Fish
extends Node3D

# A fish to pick up on the Penguin Run: blue ones are 10 points, golden ones 50.

const RADIUS := 1.7
const RESPAWN := 8.0

static var _meshes := {}
static var _mats := {}

var golden := false
var active := true
var timer := 0.0
var _spin: Node3D
var _t := 0.0


func setup(p_golden: bool, phase: float) -> void:
	golden = p_golden
	_t = phase
	if _meshes.is_empty():
		var body := SphereMesh.new()
		body.radius = 0.28
		body.height = 0.56
		body.radial_segments = 10
		body.rings = 6
		_meshes.body = body
		var tail := PrismMesh.new()
		tail.size = Vector3(0.42, 0.34, 0.06)
		_meshes.tail = tail
		var eye := SphereMesh.new()
		eye.radius = 0.05
		eye.height = 0.1
		_meshes.eye = eye
		_mats.blue = ModelBuilder.mat(Color(0.3, 0.6, 1.0), 1.2, 0.3)
		_mats.gold = ModelBuilder.mat(Color(1.0, 0.78, 0.2), 2.5, 0.25)
		_mats.eye = ModelBuilder.mat(Color(0.02, 0.02, 0.03))
	_spin = Node3D.new()
	add_child(_spin)
	var m: Material = _mats.gold if golden else _mats.blue
	var b := MeshInstance3D.new()
	b.mesh = _meshes.body
	b.scale = Vector3(0.7, 0.9, 1.6) * (1.3 if golden else 1.0)
	b.material_override = m
	_spin.add_child(b)
	var t := MeshInstance3D.new()
	t.mesh = _meshes.tail
	t.position = Vector3(0, 0, 0.55) * (1.3 if golden else 1.0)
	t.rotation_degrees = Vector3(90, 0, 0)
	t.material_override = m
	_spin.add_child(t)
	for x in [-0.14, 0.14]:
		var e := MeshInstance3D.new()
		e.mesh = _meshes.eye
		e.position = Vector3(x, 0.08, -0.3) * (1.3 if golden else 1.0)
		e.material_override = _mats.eye
		_spin.add_child(e)
	for mi in _spin.get_children():
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func points() -> int:
	return 50 if golden else 10


func _process(delta: float) -> void:
	_t += delta
	visible = active
	if active:
		_spin.rotation.y = _t * 2.2
		_spin.position.y = sin(_t * 3.0) * 0.15
