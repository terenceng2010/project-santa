class_name Arena
extends Node3D

# Base class for maps. The match and the players only talk to a map through these calls,
# so a new map overrides what it needs and keeps the defaults for the rest.


func build() -> void:
	pass


# Present Heist maps have a home base per team; race maps return false.
func has_bases() -> bool:
	return true


func base_center(_team: int) -> Vector3:
	return Vector3.ZERO


# [position, yaw] where this player (re)spawns.
func spawn_for(_p: Player) -> Array:
	return [Vector3.ZERO, 0.0]


func is_in_water(_pos: Vector3) -> bool:
	return false


# Height of the water surface around pos, used to float swimmers and let them jump out.
func water_y(_pos: Vector3) -> float:
	return 0.0


# Push from flowing water (rivers), in m/s.
func water_current(_pos: Vector3) -> Vector3:
	return Vector3.ZERO


func is_on_ice(_pos: Vector3) -> bool:
	return false


# Downhill maps use momentum physics: slopes speed you up and surfaces have their own grip.
func downhill() -> bool:
	return false


func out_of_bounds(pos: Vector3) -> bool:
	return pos.y < -20.0


func bell_spots() -> Array:
	return []


func respawn_time() -> float:
	return 4.0


func spawn_protection() -> float:
	return 10.0


# Cameras for the TV overview: [position, look-at target].
func overview_view() -> Array:
	return [Vector3(0, 70, 58), Vector3(0, 0, 3)]
