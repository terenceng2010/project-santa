class_name WeaponModels

# Low-poly weapon props built from primitives. Grip at the origin, barrel pointing -Z.

const ALONG := Vector3(90, 0, 0)
const WOOD := Color(0.5, 0.3, 0.14)
const DARK := Color(0.2, 0.2, 0.24)
const RED := Color(0.85, 0.08, 0.08)
const ICE := Color(0.7, 0.92, 1.0)

# These melee attacks use the character's own body, so third person shows no prop.
const BODY_MELEE := ["antler_butt", "flipper_slap", "branch_slap"]


static func build(id: String) -> Node3D:
	var r := Node3D.new()
	r.name = id
	match id:
		"candy_cane_rifle": _rifle(r)
		"coal_lobber": _lobber(r)
		"jingle_smg": _smg(r)
		"eggnog_beam": _eggnog(r)
		"toy_crossbow": _crossbow(r)
		"slingshot": _slingshot(r)
		"tack_pistol": _tack(r)
		"snowball_gatling": _gatling(r)
		"icicle_shotgun": _shotgun(r)
		"fish_flinger": _fish(r)
		"ice_cube_pistol": _ice_pistol(r)
		"sack_swing": _sack(r)
		"candy_cane_bonk": _cane(r)
		"branch_slap": _branch(r)
		"flipper_slap": _flipper(r)
		_:
			r.free()
			return null
	return r


static func _stripes(r: Node3D, from_z: float, to_z: float, radius: float, n: int) -> void:
	var seg := (from_z - to_z) / n
	for i in n:
		ModelBuilder.part(r, ModelBuilder.cyl(radius, seg), Vector3(0, 0, from_z - seg * (i + 0.5)), RED if i % 2 == 0 else ModelBuilder.WHITE, ALONG)


static func _rifle(r: Node3D) -> void:
	_stripes(r, -0.05, -0.8, 0.035, 8)
	ModelBuilder.part(r, ModelBuilder.box(Vector3(0.09, 0.12, 0.34)), Vector3(0, -0.01, 0.12), WOOD)
	ModelBuilder.part(r, ModelBuilder.box(Vector3(0.05, 0.14, 0.06)), Vector3(0, -0.1, 0.0), WOOD)
	ModelBuilder.part(r, ModelBuilder.cyl(0.03, 0.22), Vector3(0, 0.08, -0.15), Color(0.15, 0.5, 0.2), ALONG)
	ModelBuilder.part(r, ModelBuilder.torus(0.04, 0.07), Vector3(0, 0.0, 0.3), RED, Vector3(0, 90, 0))


static func _lobber(r: Node3D) -> void:
	ModelBuilder.part(r, ModelBuilder.cyl(0.1, 0.6), Vector3(0, 0.06, -0.15), DARK, ALONG)
	ModelBuilder.part(r, ModelBuilder.torus(0.09, 0.13), Vector3(0, 0.06, -0.45), ModelBuilder.GOLD, ALONG)
	ModelBuilder.part(r, ModelBuilder.sphere(0.07), Vector3(0, 0.06, -0.43), ModelBuilder.BLACK)
	ModelBuilder.part(r, ModelBuilder.box(Vector3(0.05, 0.14, 0.06)), Vector3(0, -0.07, 0.0), WOOD)


static func _smg(r: Node3D) -> void:
	ModelBuilder.part(r, ModelBuilder.box(Vector3(0.08, 0.12, 0.36)), Vector3(0, 0.05, -0.1), RED)
	ModelBuilder.part(r, ModelBuilder.cyl(0.025, 0.16), Vector3(0, 0.07, -0.35), ModelBuilder.GOLD, ALONG)
	ModelBuilder.part(r, ModelBuilder.box(Vector3(0.05, 0.14, 0.06)), Vector3(0, -0.07, 0.02), DARK)
	ModelBuilder.part(r, ModelBuilder.box(Vector3(0.05, 0.16, 0.06)), Vector3(0, -0.08, -0.16), ModelBuilder.GOLD)
	for x in [-0.06, 0.06]:
		ModelBuilder.part(r, ModelBuilder.sphere(0.04), Vector3(x, 0.02, -0.22), ModelBuilder.GOLD)


static func _eggnog(r: Node3D) -> void:
	ModelBuilder.part(r, ModelBuilder.box(Vector3(0.09, 0.1, 0.3)), Vector3(0, 0.03, -0.08), Color(0.15, 0.5, 0.25))
	ModelBuilder.part(r, ModelBuilder.cyl(0.07, 0.18), Vector3(0, 0.16, -0.05), Color(1.0, 0.95, 0.8), Vector3.ZERO, Vector3.ONE, 0.3)
	ModelBuilder.part(r, ModelBuilder.cyl(0.075, 0.03), Vector3(0, 0.26, -0.05), ModelBuilder.GOLD)
	ModelBuilder.part(r, ModelBuilder.cyl(0.02, 0.2, 0.035), Vector3(0, 0.04, -0.32), ModelBuilder.GOLD, ALONG)
	ModelBuilder.part(r, ModelBuilder.box(Vector3(0.05, 0.14, 0.06)), Vector3(0, -0.07, 0.02), DARK)


static func _crossbow(r: Node3D) -> void:
	ModelBuilder.part(r, ModelBuilder.box(Vector3(0.06, 0.07, 0.55)), Vector3(0, 0.03, -0.12), WOOD)
	ModelBuilder.part(r, ModelBuilder.box(Vector3(0.55, 0.04, 0.05)), Vector3(0, 0.05, -0.36), RED)
	ModelBuilder.part(r, ModelBuilder.box(Vector3(0.5, 0.01, 0.01)), Vector3(0, 0.06, -0.26), ModelBuilder.WHITE)
	ModelBuilder.part(r, ModelBuilder.cyl(0.012, 0.42), Vector3(0, 0.08, -0.3), Color(0.4, 1, 0.4), ALONG)
	ModelBuilder.part(r, ModelBuilder.box(Vector3(0.05, 0.12, 0.05)), Vector3(0, -0.05, 0.02), WOOD)


static func _slingshot(r: Node3D) -> void:
	ModelBuilder.part(r, ModelBuilder.cyl(0.025, 0.16), Vector3(0, -0.02, 0), WOOD)
	for s in [-1.0, 1.0]:
		ModelBuilder.part(r, ModelBuilder.cyl(0.02, 0.16), Vector3(s * 0.05, 0.12, -0.02), WOOD, Vector3(0, 0, -s * 30))
	ModelBuilder.part(r, ModelBuilder.box(Vector3(0.012, 0.012, 0.2)), Vector3(0.09, 0.18, 0.06), Color(0.9, 0.3, 0.3), Vector3(0, -25, 0))
	ModelBuilder.part(r, ModelBuilder.box(Vector3(0.012, 0.012, 0.2)), Vector3(-0.09, 0.18, 0.06), Color(0.9, 0.3, 0.3), Vector3(0, 25, 0))
	ModelBuilder.part(r, ModelBuilder.sphere(0.035), Vector3(0, 0.18, 0.15), WOOD)


static func _tack(r: Node3D) -> void:
	ModelBuilder.part(r, ModelBuilder.box(Vector3(0.06, 0.08, 0.22)), Vector3(0, 0.04, -0.06), Color(0.75, 0.75, 0.82), Vector3.ZERO, Vector3.ONE, 0.0)
	ModelBuilder.part(r, ModelBuilder.cyl(0.012, 0.05, 0.0), Vector3(0, 0.05, -0.2), ModelBuilder.GOLD, Vector3(-90, 0, 0))
	ModelBuilder.part(r, ModelBuilder.box(Vector3(0.05, 0.12, 0.05)), Vector3(0, -0.05, 0.02), RED)


static func _gatling(r: Node3D) -> void:
	ModelBuilder.part(r, ModelBuilder.cyl(0.11, 0.2), Vector3(0, 0.06, -0.05), Color(0.3, 0.45, 0.8), ALONG)
	for i in 6:
		var a := TAU * i / 6.0
		ModelBuilder.part(r, ModelBuilder.cyl(0.025, 0.5), Vector3(cos(a) * 0.065, 0.06 + sin(a) * 0.065, -0.4), ModelBuilder.WHITE, ALONG)
	ModelBuilder.part(r, ModelBuilder.torus(0.08, 0.11), Vector3(0, 0.06, -0.55), Color(0.3, 0.45, 0.8), ALONG)
	ModelBuilder.part(r, ModelBuilder.sphere(0.13), Vector3(0, -0.1, 0.12), ModelBuilder.WHITE)
	ModelBuilder.part(r, ModelBuilder.box(Vector3(0.05, 0.14, 0.06)), Vector3(0, -0.08, -0.08), DARK)


static func _shotgun(r: Node3D) -> void:
	for x in [-0.035, 0.035]:
		ModelBuilder.part(r, ModelBuilder.cyl(0.03, 0.5), Vector3(x, 0.05, -0.28), ICE, ALONG)
		ModelBuilder.part(r, ModelBuilder.cyl(0.03, 0.12, 0.0), Vector3(x, 0.05, -0.59), ModelBuilder.WHITE, Vector3(-90, 0, 0))
	ModelBuilder.part(r, ModelBuilder.box(Vector3(0.1, 0.1, 0.3)), Vector3(0, 0.0, 0.1), WOOD)
	ModelBuilder.part(r, ModelBuilder.box(Vector3(0.05, 0.12, 0.05)), Vector3(0, -0.08, 0.0), WOOD)


static func _fish(r: Node3D) -> void:
	ModelBuilder.part(r, ModelBuilder.cyl(0.07, 0.45), Vector3(0, 0.05, -0.12), Color(0.2, 0.6, 0.65), ALONG)
	ModelBuilder.part(r, ModelBuilder.sphere(0.07), Vector3(0, 0.05, -0.42), Color(0.5, 0.6, 0.7), Vector3.ZERO, Vector3(0.7, 0.9, 1.6))
	ModelBuilder.part(r, ModelBuilder.cyl(0.06, 0.08, 0.0), Vector3(0, 0.05, -0.33), Color(0.5, 0.6, 0.7), Vector3(90, 0, 0), Vector3(0.3, 1, 1))
	ModelBuilder.part(r, ModelBuilder.box(Vector3(0.05, 0.12, 0.05)), Vector3(0, -0.06, 0.02), ModelBuilder.ORANGE)


static func _ice_pistol(r: Node3D) -> void:
	ModelBuilder.part(r, ModelBuilder.box(Vector3(0.1, 0.1, 0.12)), Vector3(0, 0.05, -0.04), ICE, Vector3.ZERO, Vector3.ONE, 0.2)
	ModelBuilder.part(r, ModelBuilder.box(Vector3(0.05, 0.05, 0.12)), Vector3(0, 0.06, -0.15), ICE)
	ModelBuilder.part(r, ModelBuilder.box(Vector3(0.05, 0.12, 0.05)), Vector3(0, -0.05, 0.02), Color(0.3, 0.5, 0.7))


static func _sack(r: Node3D) -> void:
	ModelBuilder.part(r, ModelBuilder.cyl(0.02, 0.25), Vector3(0, 0, -0.12), Color(0.85, 0.75, 0.5), ALONG)
	ModelBuilder.part(r, ModelBuilder.sphere(0.2), Vector3(0, -0.02, -0.4), RED, Vector3.ZERO, Vector3(1, 1.15, 1))
	ModelBuilder.part(r, ModelBuilder.torus(0.05, 0.08), Vector3(0, -0.02, -0.22), ModelBuilder.GOLD, ALONG)


static func _cane(r: Node3D) -> void:
	_stripes(r, 0.1, -0.6, 0.03, 7)
	ModelBuilder.part(r, ModelBuilder.torus(0.07, 0.12), Vector3(0, 0.095, -0.6), RED, Vector3(0, 0, 90), Vector3(1, 0.4, 1))


static func _branch(r: Node3D) -> void:
	ModelBuilder.part(r, ModelBuilder.cyl(0.04, 0.9), Vector3(0, 0, -0.4), Color(0.4, 0.25, 0.1), ALONG)
	ModelBuilder.part(r, ModelBuilder.cyl(0.025, 0.25), Vector3(0.07, 0, -0.65), Color(0.4, 0.25, 0.1), Vector3(90, 0, -35))


static func _flipper(r: Node3D) -> void:
	ModelBuilder.part(r, ModelBuilder.box(Vector3(0.06, 0.18, 0.4)), Vector3(0.0, 0.0, -0.18), ModelBuilder.BLACK)
