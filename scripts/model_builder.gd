class_name ModelBuilder

# Placeholder character models built from primitives. Origin at feet, facing -Z.

const SKIN := Color(1.0, 0.8, 0.68)
const WHITE := Color(0.97, 0.97, 1.0)
const BLACK := Color(0.05, 0.05, 0.06)
const GOLD := Color(1.0, 0.78, 0.2)
const ORANGE := Color(1.0, 0.5, 0.05)


static func mat(color: Color, emission := 0.0, rough := 0.7) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	if emission > 0.0:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = emission
	return m


static func part(parent: Node3D, mesh: Mesh, pos: Vector3, color: Color, rot := Vector3.ZERO, scl := Vector3.ONE, emission := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation_degrees = rot
	mi.scale = scl
	mi.material_override = mat(color, emission)
	parent.add_child(mi)
	return mi


static func sphere(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 16
	m.rings = 8
	return m


static func cyl(r: float, h: float, top := -1.0) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.bottom_radius = r
	m.top_radius = r if top < 0.0 else top
	m.height = h
	m.radial_segments = 14
	return m


static func box(s: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = s
	return m


static func torus(inner: float, outer: float) -> TorusMesh:
	var m := TorusMesh.new()
	m.inner_radius = inner
	m.outer_radius = outer
	m.rings = 16
	m.ring_segments = 8
	return m


# Models expose joints as metadata: "legs" (pivots), "leg_signs", "arm_l", "arm_r", "hand", "splay" (arm rest angle, degrees).
static func build(char_id: String, team_color: Color) -> Node3D:
	var root := Node3D.new()
	root.name = "Model"
	root.set_meta("legs", [])
	root.set_meta("leg_signs", [])
	root.set_meta("splay", 15.0)
	match char_id:
		"snowman": _snowman(root, team_color)
		"santa": _santa(root, team_color)
		"reindeer": _reindeer(root, team_color)
		"elf": _elf(root, team_color)
		"penguin": _penguin(root, team_color)
	return root


static func pivot(parent: Node3D, pos: Vector3, node_name := "") -> Node3D:
	var n := Node3D.new()
	n.position = pos
	if node_name != "":
		n.name = node_name
	parent.add_child(n)
	return n


static func _arm(r: Node3D, side: float, shoulder: Vector3, length: float, splay: float) -> Node3D:
	var arm := pivot(r, Vector3(side * shoulder.x, shoulder.y, shoulder.z))
	arm.rotation.z = deg_to_rad(side * splay)
	r.set_meta("arm_r" if side > 0.0 else "arm_l", arm)
	if side > 0.0:
		r.set_meta("hand", pivot(arm, Vector3(0, -length, 0), "Hand"))
	return arm


static func _leg(r: Node3D, hip: Vector3, sgn: float) -> Node3D:
	var leg := pivot(r, hip)
	r.get_meta("legs").append(leg)
	r.get_meta("leg_signs").append(sgn)
	return leg


static func _snowman(r: Node3D, tc: Color) -> void:
	part(r, sphere(0.6), Vector3(0, 0.55, 0), WHITE)
	part(r, sphere(0.45), Vector3(0, 1.3, 0), WHITE)
	part(r, sphere(0.32), Vector3(0, 1.85, 0), WHITE)
	part(r, cyl(0.07, 0.35, 0.0), Vector3(0, 1.85, -0.45), ORANGE, Vector3(-90, 0, 0))
	for x in [-0.11, 0.11]:
		part(r, sphere(0.045), Vector3(x, 1.95, -0.28), BLACK)
	for y in [1.15, 1.3, 1.45]:
		part(r, sphere(0.05), Vector3(0, y, -0.44), BLACK)
	part(r, cyl(0.34, 0.04), Vector3(0, 2.1, 0), BLACK)
	part(r, cyl(0.23, 0.35), Vector3(0, 2.28, 0), BLACK)
	part(r, cyl(0.235, 0.08), Vector3(0, 2.15, 0), tc)
	part(r, torus(0.28, 0.42), Vector3(0, 1.62, 0), tc)
	r.set_meta("splay", 120.0)
	var brown := Color(0.4, 0.25, 0.1)
	for s in [-1.0, 1.0]:
		var arm := _arm(r, s, Vector3(0.38, 1.4, 0), 0.85, 120.0)
		part(arm, cyl(0.04, 0.9), Vector3(0, -0.45, 0), brown)
		part(arm, cyl(0.025, 0.25), Vector3(s * 0.07, -0.72, 0), brown, Vector3(0, 0, s * 35))


static func _santa(r: Node3D, tc: Color) -> void:
	var red := Color(0.8, 0.05, 0.05)
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var leg := _leg(r, Vector3(s * 0.18, 0.5, 0), s)
		part(leg, cyl(0.12, 0.5), Vector3(0, -0.25, 0), BLACK)
	part(r, sphere(0.48), Vector3(0, 0.95, 0), red, Vector3.ZERO, Vector3(1, 1.1, 0.95))
	part(r, torus(0.42, 0.52), Vector3(0, 0.85, 0), BLACK)
	part(r, box(Vector3(0.2, 0.16, 0.06)), Vector3(0, 0.85, -0.5), GOLD)
	part(r, sphere(0.24), Vector3(0, 1.55, 0), SKIN)
	part(r, sphere(0.22), Vector3(0, 1.42, -0.12), WHITE, Vector3.ZERO, Vector3(1.1, 1.2, 0.8))
	part(r, sphere(0.05), Vector3(0, 1.57, -0.24), Color(1, 0.55, 0.5))
	part(r, cyl(0.25, 0.08), Vector3(0, 1.73, 0), WHITE)
	part(r, cyl(0.24, 0.45, 0.0), Vector3(0, 1.98, 0.04), red, Vector3(15, 0, 0))
	part(r, sphere(0.07), Vector3(0, 2.2, 0.1), WHITE)
	r.set_meta("splay", 22.0)
	for s in [-1.0, 1.0]:
		var arm := _arm(r, s, Vector3(0.44, 1.34, 0), 0.62, 22.0)
		part(arm, cyl(0.1, 0.55), Vector3(0, -0.27, 0), red)
		part(arm, torus(0.09, 0.14), Vector3(0, -0.5, 0), tc)
		part(arm, sphere(0.09), Vector3(0, -0.62, 0), BLACK)
	part(r, torus(0.5, 0.58), Vector3(0, 1.05, 0), tc, Vector3(0, 0, 35), Vector3(1, 0.3, 1))


static func _reindeer(r: Node3D, tc: Color) -> void:
	var brown := Color(0.45, 0.28, 0.14)
	part(r, box(Vector3(0.55, 0.55, 1.2)), Vector3(0, 0.95, 0.1), brown)
	# Diagonal pairs move together, like a trot.
	for p in [Vector3(-0.2, 0.7, -0.35), Vector3(0.2, 0.7, -0.35), Vector3(-0.2, 0.7, 0.55), Vector3(0.2, 0.7, 0.55)]:
		var sgn := 1.0 if (p.x < 0.0) == (p.z < 0.0) else -1.0
		var leg := _leg(r, p, sgn)
		part(leg, cyl(0.07, 0.7), Vector3(0, -0.35, 0), brown)
		part(leg, cyl(0.075, 0.08), Vector3(0, -0.66, 0), BLACK)
	part(r, cyl(0.13, 0.55), Vector3(0, 1.3, -0.45), brown, Vector3(-35, 0, 0))
	part(r, box(Vector3(0.3, 0.3, 0.45)), Vector3(0, 1.55, -0.65), brown)
	part(r, sphere(0.08), Vector3(0, 1.53, -0.9), Color(1, 0.1, 0.1), Vector3.ZERO, Vector3.ONE, 2.0)
	for s in [-1.0, 1.0]:
		part(r, cyl(0.025, 0.4), Vector3(s * 0.15, 1.85, -0.6), Color(0.85, 0.75, 0.55), Vector3(0, 0, -s * 25))
		part(r, cyl(0.02, 0.22), Vector3(s * 0.28, 2.0, -0.6), Color(0.85, 0.75, 0.55), Vector3(0, 0, -s * 70))
		part(r, cyl(0.02, 0.2), Vector3(s * 0.2, 1.98, -0.68), Color(0.85, 0.75, 0.55), Vector3(-40, 0, 0))
	part(r, box(Vector3(0.6, 0.06, 0.6)), Vector3(0, 1.25, 0.15), tc)
	part(r, torus(0.14, 0.2), Vector3(0, 1.22, -0.42), GOLD, Vector3(55, 0, 0))
	# No hands: the weapon rides on a harness mount beside the shoulder.
	r.set_meta("splay", 0.0)
	var mount := _arm(r, 1.0, Vector3(0.36, 1.12, -0.3), 0.12, 0.0)
	part(mount, box(Vector3(0.08, 0.16, 0.08)), Vector3(0, -0.06, 0), tc)


static func _elf(r: Node3D, tc: Color) -> void:
	var green := Color(0.1, 0.55, 0.15)
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var leg := _leg(r, Vector3(s * 0.1, 0.36, 0), s)
		part(leg, cyl(0.06, 0.36), Vector3(0, -0.18, 0), Color(0.9, 0.1, 0.1))
	part(r, cyl(0.24, 0.45, 0.18), Vector3(0, 0.58, 0), green)
	part(r, torus(0.18, 0.25), Vector3(0, 0.5, 0), BLACK)
	part(r, sphere(0.18), Vector3(0, 0.95, 0), SKIN)
	for s in [-1.0, 1.0]:
		part(r, cyl(0.05, 0.18, 0.0), Vector3(s * 0.2, 0.98, 0), SKIN, Vector3(0, 0, -s * 80))
	r.set_meta("splay", 20.0)
	for s in [-1.0, 1.0]:
		var arm := _arm(r, s, Vector3(0.22, 0.76, 0), 0.32, 20.0)
		part(arm, cyl(0.045, 0.3), Vector3(0, -0.15, 0), green)
		part(arm, sphere(0.05), Vector3(0, -0.32, 0), SKIN)
	part(r, cyl(0.19, 0.4, 0.0), Vector3(0, 1.22, 0.05), green, Vector3(20, 0, 0))
	part(r, sphere(0.06), Vector3(0, 1.4, 0.13), tc, Vector3.ZERO, Vector3.ONE, 0.5)
	part(r, torus(0.17, 0.22), Vector3(0, 1.06, 0), tc)


static func _penguin(r: Node3D, tc: Color) -> void:
	part(r, sphere(0.38), Vector3(0, 0.5, 0), BLACK, Vector3.ZERO, Vector3(1, 1.3, 0.95))
	part(r, sphere(0.32), Vector3(0, 0.48, -0.1), WHITE, Vector3.ZERO, Vector3(0.9, 1.25, 0.8))
	part(r, sphere(0.22), Vector3(0, 0.92, 0), BLACK)
	for x in [-0.08, 0.08]:
		part(r, sphere(0.04), Vector3(x, 0.97, -0.18), WHITE)
		part(r, sphere(0.02), Vector3(x, 0.97, -0.215), BLACK)
	part(r, cyl(0.06, 0.18, 0.0), Vector3(0, 0.9, -0.27), ORANGE, Vector3(-90, 0, 0))
	r.set_meta("splay", 20.0)
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var arm := _arm(r, s, Vector3(0.34, 0.78, 0), 0.36, 20.0)
		part(arm, box(Vector3(0.06, 0.4, 0.18)), Vector3(0, -0.2, 0), BLACK)
		var foot := _leg(r, Vector3(s * 0.12, 0.12, -0.02), s)
		part(foot, box(Vector3(0.14, 0.04, 0.22)), Vector3(0, -0.1, -0.06), ORANGE)
	part(r, torus(0.15, 0.22), Vector3(0, 0.76, 0), tc)


static func build_sleigh(team_color: Color) -> Node3D:
	var r := Node3D.new()
	r.name = "Sleigh"
	var red := Color(0.75, 0.05, 0.05)
	part(r, box(Vector3(1.5, 0.6, 2.2)), Vector3(0, 0.75, 1.0), red)
	part(r, box(Vector3(1.5, 0.9, 0.3)), Vector3(0, 1.2, 2.0), red)
	part(r, box(Vector3(1.55, 0.08, 2.25)), Vector3(0, 1.08, 1.0), GOLD)
	for x in [-0.65, 0.65]:
		part(r, box(Vector3(0.08, 0.08, 2.8)), Vector3(x, 0.1, 0.9), GOLD)
		part(r, cyl(0.04, 0.5), Vector3(x, 0.32, -0.45), GOLD, Vector3(-30, 0, 0))
		part(r, cyl(0.02, 1.4), Vector3(x * 0.5, 0.9, -0.6), Color(0.3, 0.2, 0.1), Vector3(-80, 0, 0))
	part(r, box(Vector3(0.5, 0.4, 0.5)), Vector3(0.35, 1.25, 1.4), Color(0.2, 0.7, 0.3))
	part(r, box(Vector3(0.4, 0.35, 0.4)), Vector3(-0.3, 1.22, 1.5), Color(0.9, 0.8, 0.2))
	var deer := build("reindeer", team_color)
	deer.position = Vector3(0, 0, -1.6)
	r.add_child(deer)
	return r


static func set_layers(node: Node, layer_bits: int) -> void:
	if node is VisualInstance3D:
		node.layers = layer_bits
	for c in node.get_children():
		set_layers(c, layer_bits)
