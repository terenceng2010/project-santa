class_name Fish
extends Node3D

# A fish to pick up on the Penguin Run: a silvery herring, the kind penguins actually eat.
# Small ones are 10 points; big ones (with a sparkle, on the risky lines) are 50.

const RADIUS := 1.7
# Back quickly so everyone gets a go, but each player can take a given fish only once per race.
const RESPAWN := 1.5

static var _meshes := {}
static var _mats := {}

var golden := false
var active := true
# Slots of the players who already took this fish.
var taken := {}
# Hidden on this screen because the one player watching it already took this fish.
var spent_here := false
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
		tail.size = Vector3(0.36, 0.3, 0.04)
		_meshes.tail = tail
		var fin := PrismMesh.new()
		fin.size = Vector3(0.05, 0.12, 0.22)
		_meshes.fin = fin
		var spark := SphereMesh.new()
		spark.radius = 0.6
		spark.height = 1.2
		_meshes.spark = spark
		var eye := SphereMesh.new()
		eye.radius = 0.05
		eye.height = 0.1
		_meshes.eye = eye
		# Silver flanks and a blue-grey back, like a herring or a sprat.
		var silver := StandardMaterial3D.new()
		silver.albedo_color = Color(0.78, 0.82, 0.86)
		silver.metallic = 0.85
		silver.roughness = 0.25
		silver.emission_enabled = true
		silver.emission = Color(0.25, 0.3, 0.36)
		_mats.silver = silver
		_mats.back = ModelBuilder.mat(Color(0.2, 0.32, 0.45), 0.3, 0.35)
		_mats.eye = ModelBuilder.mat(Color(0.02, 0.02, 0.03))
		var glow := StandardMaterial3D.new()
		glow.albedo_color = Color(0.75, 0.92, 1.0, 0.12)
		glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mats.glow = glow
	_spin = Node3D.new()
	add_child(_spin)
	var k := 1.5 if golden else 1.0
	# Slim, side-on body with a darker back stripe and a forked tail.
	var b := MeshInstance3D.new()
	b.mesh = _meshes.body
	b.scale = Vector3(0.38, 0.62, 1.9) * k
	b.material_override = _mats.silver
	_spin.add_child(b)
	var back := MeshInstance3D.new()
	back.mesh = _meshes.body
	back.scale = Vector3(0.3, 0.3, 1.7) * k
	back.position = Vector3(0, 0.09, 0) * k
	back.material_override = _mats.back
	_spin.add_child(back)
	for sgn in [-1.0, 1.0]:
		var t := MeshInstance3D.new()
		t.mesh = _meshes.tail
		t.position = Vector3(0, sgn * 0.09, 0.62) * k
		t.rotation_degrees = Vector3(sgn * 35.0 - 90.0, 90, 0)
		t.scale = Vector3.ONE * k
		t.material_override = _mats.back
		_spin.add_child(t)
	var f := MeshInstance3D.new()
	f.mesh = _meshes.fin
	f.position = Vector3(0, 0.2, -0.02) * k
	f.scale = Vector3.ONE * k
	f.material_override = _mats.back
	_spin.add_child(f)
	for x in [-0.1, 0.1]:
		var e := MeshInstance3D.new()
		e.mesh = _meshes.eye
		e.position = Vector3(x, 0.05, -0.4) * k
		e.material_override = _mats.eye
		_spin.add_child(e)
	if golden:
		var g := MeshInstance3D.new()
		g.mesh = _meshes.spark
		g.scale = Vector3(0.8, 0.8, 1.4)
		g.material_override = _mats.glow
		_spin.add_child(g)
	for mi in _spin.get_children():
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func points() -> int:
	return 50 if golden else 10


func _process(delta: float) -> void:
	_t += delta
	visible = active and not spent_here
	if active:
		_spin.rotation.y = _t * 2.2
		_spin.position.y = sin(_t * 3.0) * 0.15
