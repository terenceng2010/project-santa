class_name Present
extends Node3D

enum State { HOME, CARRIED, DROPPED }

const DROP_RETURN_TIME := 15.0
const CENTER := -1
const CENTER_COLOR := Color(1.0, 0.85, 0.3)
const WRAP_COLORS := [Color(0.9, 0.2, 0.2), Color(0.2, 0.7, 0.3), Color(0.95, 0.8, 0.2), Color(0.6, 0.3, 0.9), Color(0.2, 0.6, 0.95)]

var pile_team := 0
var slot := 0
var state := State.HOME
var carrier: Player = null
var drop_timer := 0.0
var ribbon_mat: StandardMaterial3D
var _spin := 0.0


func build(index: int) -> void:
	var wrap: Color = WRAP_COLORS[index % WRAP_COLORS.size()]
	ModelBuilder.part(self, ModelBuilder.box(Vector3(0.7, 0.6, 0.7)), Vector3(0, 0.3, 0), wrap)
	ribbon_mat = ModelBuilder.mat(Color.WHITE, 1.2)
	for s in [Vector3(0.74, 0.62, 0.14), Vector3(0.14, 0.62, 0.74)]:
		var r := MeshInstance3D.new()
		r.mesh = ModelBuilder.box(s)
		r.position.y = 0.3
		r.material_override = ribbon_mat
		add_child(r)
	var bow := MeshInstance3D.new()
	bow.mesh = ModelBuilder.torus(0.06, 0.16)
	bow.position.y = 0.66
	bow.rotation_degrees.x = 90
	bow.material_override = ribbon_mat
	add_child(bow)
	refresh_color()


func refresh_color() -> void:
	var col: Color = CENTER_COLOR if pile_team == CENTER else Game.TEAM_COLORS[pile_team]
	ribbon_mat.albedo_color = col
	ribbon_mat.emission = col


func _process(delta: float) -> void:
	if state == State.CARRIED and is_instance_valid(carrier):
		_spin += delta * 2.0
		global_position = carrier.global_position + Vector3(0, carrier.stats.height + 0.25, 0)
		if carrier.is_passenger and carrier.sleigh_partner:
			global_position.y += 0.3
		rotation.y = _spin
	elif state == State.DROPPED:
		_spin += delta * 3.0
		rotation.y = _spin
