class_name World
extends Arena

const HALF := 50.0
const LAKE_R := 20.0
const ISLAND_R := 5.5
const WATER_Y := -0.35
const BASIN_BOTTOM := -3.0
const BASE_Z := 34.0
const SPAWN_Z := 41.0
const HOLES := [Vector2(10.4, 6.0), Vector2(-10.4, 6.0), Vector2(0.0, -12.0)]
const HOLE_R := 3.2
const CHANNEL_W := 3.0
const CHANNEL_CEIL := -0.9
const POOL_Z := 28.5
const POOL_R := 1.8
# Ammo bells: inside each side fort and out on the four flanks.
const BELL_SPOTS := [Vector3(38.5, 0, 0), Vector3(-38.5, 0, 0), Vector3(18, 0, 22), Vector3(-18, 0, 22), Vector3(18, 0, -22), Vector3(-18, 0, -22)]

var ornament_mats: Array[StandardMaterial3D] = []
var _t := 0.0


func build() -> void:
	_environment()
	_ground()
	_lake()
	for team in 2:
		_channel(team)
	_tree()
	for team in 2:
		_base(team)
	_cover()
	_pines()
	_bounds()
	_snowfall()


func base_center(team: int) -> Vector3:
	return Vector3(0, 0, -BASE_Z if team == 0 else BASE_Z)


func spawn_point(team: int) -> Vector3:
	return Vector3(randf_range(-8.0, 8.0), 0.2, -SPAWN_Z if team == 0 else SPAWN_Z)


func spawn_yaw(team: int) -> float:
	return PI if team == 0 else 0.0


func spawn_for(p: Player) -> Array:
	return [spawn_point(p.team), spawn_yaw(p.team)]


func water_y(_pos: Vector3) -> float:
	return WATER_Y


func bell_spots() -> Array:
	return BELL_SPOTS


func is_in_water(pos: Vector3) -> bool:
	if pos.y > WATER_Y:
		return false
	var d := Vector2(pos.x, pos.z).length()
	if d < LAKE_R and d > ISLAND_R:
		return true
	var az := absf(pos.z)
	if absf(pos.x) < CHANNEL_W * 0.5 and az > LAKE_R - 1.5 and az < POOL_Z + POOL_R:
		return true
	return Vector2(pos.x, az - POOL_Z).length() < POOL_R


func is_on_ice(pos: Vector3) -> bool:
	var d := Vector2(pos.x, pos.z).length()
	return d < LAKE_R and d > ISLAND_R and pos.y > -0.3


func _process(delta: float) -> void:
	_t += delta
	for i in ornament_mats.size():
		ornament_mats[i].emission_energy_multiplier = 1.5 + 2.5 * maxf(0.0, sin(_t * 2.2 + i * 1.7))


func _m(color: Color, rough := 0.85) -> StandardMaterial3D:
	return ModelBuilder.mat(color, 0.0, rough)


func _environment() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.02, 0.03, 0.09)
	sm.sky_horizon_color = Color(0.12, 0.14, 0.25)
	sm.ground_bottom_color = Color(0.05, 0.05, 0.08)
	sm.ground_horizon_color = Color(0.12, 0.14, 0.25)
	sky.sky_material = sm
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.35, 0.4, 0.6)
	env.ambient_light_energy = 0.9
	env.fog_enabled = true
	env.fog_light_color = Color(0.15, 0.17, 0.28)
	env.fog_density = 0.012
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_bloom = 0.1
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.65, 0.75, 1.0)
	moon.light_energy = 0.7
	moon.rotation_degrees = Vector3(-50, 35, 0)
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 60.0
	add_child(moon)


func _ground() -> void:
	var csg := CSGCombiner3D.new()
	csg.use_collision = true
	var g := CSGBox3D.new()
	g.size = Vector3(HALF * 2.0, 4.0, HALF * 2.0)
	g.position.y = -2.0
	g.material = _m(Color(0.92, 0.94, 1.0))
	csg.add_child(g)
	var basin := CSGCylinder3D.new()
	basin.radius = LAKE_R
	basin.height = 4.0
	basin.position.y = BASIN_BOTTOM + 2.0
	basin.sides = 48
	basin.operation = CSGShape3D.OPERATION_SUBTRACTION
	basin.material = _m(Color(0.35, 0.4, 0.45))
	csg.add_child(basin)
	var island := CSGCylinder3D.new()
	island.radius = ISLAND_R
	island.height = 3.5
	island.position.y = -1.75
	island.sides = 32
	island.material = _m(Color(0.95, 0.96, 1.0))
	csg.add_child(island)
	# Underwater channels from the lake to a pool at each home base.
	for s in [-1.0, 1.0]:
		var tunnel := CSGBox3D.new()
		var z0 := LAKE_R - 1.5
		var z1 := POOL_Z
		tunnel.size = Vector3(CHANNEL_W, CHANNEL_CEIL - BASIN_BOTTOM, z1 - z0)
		tunnel.position = Vector3(0, (CHANNEL_CEIL + BASIN_BOTTOM) * 0.5, s * (z0 + z1) * 0.5)
		tunnel.operation = CSGShape3D.OPERATION_SUBTRACTION
		tunnel.material = _m(Color(0.3, 0.45, 0.55))
		csg.add_child(tunnel)
		var shaft := CSGCylinder3D.new()
		shaft.radius = POOL_R
		shaft.height = 4.0
		shaft.sides = 20
		shaft.position = Vector3(0, BASIN_BOTTOM + 2.0, s * POOL_Z)
		shaft.operation = CSGShape3D.OPERATION_SUBTRACTION
		shaft.material = _m(Color(0.3, 0.45, 0.55))
		csg.add_child(shaft)
	add_child(csg)


func _lake() -> void:
	var water := MeshInstance3D.new()
	water.mesh = ModelBuilder.cyl(LAKE_R - 0.05, 0.05)
	water.position.y = WATER_Y
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.05, 0.2, 0.35, 0.8)
	wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wm.roughness = 0.05
	wm.metallic = 0.3
	water.material_override = wm
	add_child(water)

	var ice := CSGCombiner3D.new()
	ice.use_collision = true
	var sheet := CSGCylinder3D.new()
	sheet.radius = LAKE_R
	sheet.height = 0.25
	sheet.position.y = -0.125
	sheet.sides = 48
	var im := StandardMaterial3D.new()
	im.albedo_color = Color(0.7, 0.88, 1.0, 0.85)
	im.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	im.roughness = 0.08
	im.metallic = 0.2
	sheet.material = im
	ice.add_child(sheet)
	var cut := CSGCylinder3D.new()
	cut.radius = ISLAND_R
	cut.height = 1.0
	cut.operation = CSGShape3D.OPERATION_SUBTRACTION
	ice.add_child(cut)
	for h in HOLES:
		var hole := CSGCylinder3D.new()
		hole.radius = HOLE_R
		hole.height = 1.0
		hole.sides = 20
		hole.position = Vector3(h.x, 0, h.y)
		hole.operation = CSGShape3D.OPERATION_SUBTRACTION
		ice.add_child(hole)
	add_child(ice)


func _channel(team: int) -> void:
	var s := -1.0 if team == 0 else 1.0
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(0.05, 0.25, 0.4, 0.55)
	wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wm.cull_mode = BaseMaterial3D.CULL_DISABLED
	wm.roughness = 0.05
	var pool := MeshInstance3D.new()
	pool.mesh = ModelBuilder.cyl(POOL_R - 0.02, 0.05)
	pool.position = Vector3(0, WATER_Y, s * POOL_Z)
	pool.material_override = wm
	add_child(pool)
	var tc: Color = Game.TEAM_COLORS[team]
	for i in 3:
		var l := OmniLight3D.new()
		l.light_color = tc.lerp(Color(0.3, 0.9, 1.0), 0.5)
		l.light_energy = 1.5
		l.omni_range = 5.0
		l.position = Vector3(0, -2.0, s * lerpf(LAKE_R, POOL_Z, i / 2.0))
		add_child(l)
	# Glowing ring so the pool is easy to spot from the base.
	ModelBuilder.part(self, ModelBuilder.torus(POOL_R, POOL_R + 0.25), Vector3(0, 0.05, s * POOL_Z), tc, Vector3.ZERO, Vector3(1, 0.4, 1), 1.5)


func _tree() -> void:
	var tree := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 2.6
	shape.height = 10.0
	cs.shape = shape
	cs.position.y = 5.0
	tree.add_child(cs)
	add_child(tree)

	ModelBuilder.part(tree, ModelBuilder.cyl(0.5, 1.6), Vector3(0, 0.8, 0), Color(0.35, 0.2, 0.1))
	var green := Color(0.05, 0.35, 0.12)
	var layers := [[3.2, 3.2, 2.6], [2.6, 3.0, 4.4], [2.0, 2.8, 6.1], [1.3, 2.4, 7.7]]
	for l in layers:
		ModelBuilder.part(tree, ModelBuilder.cyl(l[0], l[1], 0.0), Vector3(0, l[2], 0), green)
	ModelBuilder.part(tree, ModelBuilder.sphere(0.45), Vector3(0, 9.1, 0), Color(1, 0.85, 0.3), Vector3.ZERO, Vector3(1, 1, 0.4), 6.0)

	var colors := [Color(1, 0.15, 0.15), Color(1, 0.8, 0.2), Color(0.2, 0.5, 1), Color(0.9, 0.3, 1)]
	for c in colors:
		ornament_mats.append(ModelBuilder.mat(c, 2.0))
	var mesh := ModelBuilder.sphere(0.14)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1225
	for i in 70:
		var h := rng.randf_range(1.3, 8.4)
		var r := lerpf(3.1, 0.3, (h - 1.3) / 7.4) * 0.92
		var a := rng.randf() * TAU
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.position = Vector3(cos(a) * r, h, sin(a) * r)
		mi.material_override = ornament_mats[i % ornament_mats.size()]
		tree.add_child(mi)

	var star_light := OmniLight3D.new()
	star_light.light_color = Color(1, 0.85, 0.5)
	star_light.light_energy = 3.0
	star_light.omni_range = 18.0
	star_light.position.y = 9.0
	tree.add_child(star_light)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1, 0.5, 0.3)
	glow.light_energy = 2.0
	glow.omni_range = 12.0
	glow.position.y = 3.0
	tree.add_child(glow)


func _base(team: int) -> void:
	var c := base_center(team)
	var tc: Color = Game.TEAM_COLORS[team]
	var pad := MeshInstance3D.new()
	pad.mesh = ModelBuilder.cyl(5.0, 0.05)
	pad.position = c + Vector3(0, 0.03, 0)
	var pm := ModelBuilder.mat(tc, 0.25)
	pm.albedo_color.a = 0.3
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pad.material_override = pm
	add_child(pad)

	var s := 1.0 if team == 0 else -1.0
	# Gingerbread-ish hut behind the pile.
	_static_box(c + Vector3(0, 1.5, -s * 12.0), Vector3(8, 3, 3), Color(0.6, 0.35, 0.15))
	ModelBuilder.part(self, ModelBuilder.box(Vector3(8.6, 0.4, 4.0)), c + Vector3(0, 3.2, -s * 12.0), tc)
	for x in [-6.0, 6.0]:
		_candy_cane_lamp(c + Vector3(x, 0, s * 2.5), tc)
	for x in [-12.0, 12.0]:
		_static_box(c + Vector3(x, 0.75, s * 4.0), Vector3(5, 1.5, 1.2), Color(0.95, 0.96, 1.0))


func _candy_cane_lamp(pos: Vector3, tc: Color) -> void:
	_static_cyl(pos + Vector3(0, 1.5, 0), 0.15, 3.0, Color(1, 1, 1))
	for i in 5:
		ModelBuilder.part(self, ModelBuilder.cyl(0.16, 0.18), pos + Vector3(0, 0.4 + i * 0.6, 0), Color(0.9, 0.1, 0.1))
	ModelBuilder.part(self, ModelBuilder.sphere(0.3), pos + Vector3(0, 3.2, 0), tc, Vector3.ZERO, Vector3.ONE, 4.0)
	var l := OmniLight3D.new()
	l.light_color = tc
	l.light_energy = 2.0
	l.omni_range = 10.0
	l.position = pos + Vector3(0, 3.2, 0)
	add_child(l)


func _cover() -> void:
	var snow := Color(0.93, 0.95, 1.0)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_static_box(Vector3(sx * 9.0, 0.8, sz * 27.0), Vector3(6, 1.6, 1.2), snow)
			_static_box(Vector3(sx * 27.0, 0.8, sz * 12.0), Vector3(1.2, 1.6, 7), snow)
			_snowdrift(Vector3(sx * 22.0, 0, sz * 30.0), 3.0)
		# Side forts.
		_static_box(Vector3(sx * 36.0, 1.0, 0), Vector3(1.5, 2.0, 10), snow)
		_static_box(Vector3(sx * 38.5, 1.0, 4.5), Vector3(5, 2.0, 1.2), snow)
		_static_box(Vector3(sx * 38.5, 1.0, -4.5), Vector3(5, 2.0, 1.2), snow)
	for h in [Vector2(14, -16), Vector2(-14, 16)]:
		_snowdrift(Vector3(h.x, 0, h.y), 2.0)


func _snowdrift(pos: Vector3, r: float) -> void:
	var body := StaticBody3D.new()
	body.position = pos
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = r
	cs.shape = sh
	cs.position.y = -r * 0.4
	body.add_child(cs)
	ModelBuilder.part(body, ModelBuilder.sphere(r), Vector3(0, -r * 0.4, 0), Color(0.95, 0.96, 1.0))
	add_child(body)


func _pines() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2412
	var placed := 0
	var tries := 0
	while placed < 45 and tries < 1000:
		tries += 1
		var p := Vector3(rng.randf_range(-46, 46), 0, rng.randf_range(-46, 46))
		if Vector2(p.x, p.z).length() < LAKE_R + 3.0:
			continue
		if absf(p.x) < 15.0 and absf(absf(p.z) - BASE_Z) < 11.0:
			continue
		if absf(p.x) < 10.0:
			continue
		if absf(absf(p.x) - 37.0) < 5.0 and absf(p.z) < 8.0:
			continue
		var s := rng.randf_range(0.7, 1.4)
		var body := StaticBody3D.new()
		body.position = p
		var cs := CollisionShape3D.new()
		var sh := CylinderShape3D.new()
		sh.radius = 0.5 * s
		sh.height = 4.0 * s
		cs.shape = sh
		cs.position.y = 2.0 * s
		body.add_child(cs)
		ModelBuilder.part(body, ModelBuilder.cyl(0.25 * s, 1.0 * s), Vector3(0, 0.5 * s, 0), Color(0.3, 0.18, 0.08))
		ModelBuilder.part(body, ModelBuilder.cyl(1.4 * s, 2.2 * s, 0.0), Vector3(0, 1.9 * s, 0), Color(0.05, 0.3, 0.12))
		ModelBuilder.part(body, ModelBuilder.cyl(1.0 * s, 1.8 * s, 0.0), Vector3(0, 3.0 * s, 0), Color(0.08, 0.35, 0.15))
		ModelBuilder.part(body, ModelBuilder.cyl(0.6 * s, 0.6 * s, 0.0), Vector3(0, 3.6 * s, 0), Color(0.95, 0.96, 1.0))
		add_child(body)
		placed += 1


func _bounds() -> void:
	for i in 4:
		var horizontal := i < 2
		var sgn := 1.0 if i % 2 == 0 else -1.0
		var pos := Vector3(0, 2.0, sgn * (HALF + 0.5)) if horizontal else Vector3(sgn * (HALF + 0.5), 2.0, 0)
		var size := Vector3(HALF * 2.0 + 2.0, 4.0, 1.0) if horizontal else Vector3(1.0, 4.0, HALF * 2.0 + 2.0)
		_static_box(pos, size, Color(0.88, 0.9, 0.97))
		var tall := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = size + Vector3(0, 40, 0)
		cs.shape = sh
		tall.position = pos + Vector3(0, 20, 0)
		tall.add_child(cs)
		add_child(tall)


func _snowfall() -> void:
	var p := CPUParticles3D.new()
	p.amount = 3000
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.position.y = 22.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(HALF, 1, HALF)
	p.direction = Vector3(0.2, -1, 0.1)
	p.spread = 15.0
	p.gravity = Vector3(0, -0.6, 0)
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 3.0
	var q := QuadMesh.new()
	q.size = Vector2(0.08, 0.08)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	qm.albedo_color = Color(1, 1, 1)
	q.material = qm
	p.mesh = q
	p.visibility_aabb = AABB(Vector3(-HALF, -30, -HALF), Vector3(HALF * 2, 32, HALF * 2))
	add_child(p)


func _static_box(pos: Vector3, size: Vector3, color: Color) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	body.add_child(cs)
	ModelBuilder.part(body, ModelBuilder.box(size), Vector3.ZERO, color)
	add_child(body)
	return body


func _static_cyl(pos: Vector3, r: float, h: float, color: Color) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = pos
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = r
	sh.height = h
	cs.shape = sh
	body.add_child(cs)
	ModelBuilder.part(body, ModelBuilder.cyl(r, h), Vector3.ZERO, color)
	add_child(body)
	return body
