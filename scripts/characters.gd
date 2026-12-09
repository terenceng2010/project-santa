class_name Characters

# Balance pass 2: every weapon has a role and a small ammo pool (refilled at your home base),
# so running dry pushes you to switch. Melee weapons need no ammo. falloff = [full damage up to m, minimum at m, minimum multiplier].
const WEAPONS := {
	"candy_cane_rifle": {"name": "Candy Cane Rifle", "role": "Long-range precision", "damage": 40.0, "interval": 0.8, "spread": 0.2, "pellets": 1, "projectile": false, "range": 120.0, "ammo": 12, "color": Color(1, 0.3, 0.3)},
	"coal_lobber": {"name": "Coal Lobber", "role": "Arcing splash, breaks up groups", "damage": 55.0, "interval": 1.2, "spread": 0.0, "pellets": 1, "projectile": true, "speed": 26.0, "gravity": 14.0, "splash": 3.0, "size": 0.25, "ammo": 5, "color": Color(0.08, 0.08, 0.08)},
	"jingle_smg": {"name": "Jingle Bell SMG", "role": "Close-range spray", "damage": 7.0, "interval": 0.09, "spread": 3.0, "pellets": 1, "projectile": false, "range": 40.0, "falloff": [10.0, 25.0, 0.35], "ammo": 100, "color": Color(1, 0.85, 0.2)},
	"eggnog_beam": {"name": "Eggnog Beam", "role": "Heals teammates", "damage": 6.0, "interval": 0.1, "spread": 0.0, "pellets": 1, "projectile": false, "range": 15.0, "heal": true, "ammo": 120, "color": Color(1, 0.95, 0.75)},
	"toy_crossbow": {"name": "Toy Crossbow", "role": "Sniper, arrows you have to lead", "damage": 55.0, "interval": 1.3, "spread": 0.0, "pellets": 1, "projectile": true, "speed": 55.0, "gravity": 4.0, "splash": 0.0, "size": 0.06, "shape": "arrow", "ammo": 6, "color": Color(0.4, 1, 0.4)},
	"slingshot": {"name": "Slingshot", "role": "Mid-range arcing shots", "damage": 20.0, "interval": 0.45, "spread": 0.5, "pellets": 1, "projectile": true, "speed": 42.0, "gravity": 9.0, "splash": 0.0, "size": 0.12, "ammo": 15, "color": Color(0.6, 0.4, 0.2)},
	"tack_pistol": {"name": "Tack Pistol", "role": "Backup sidearm", "damage": 10.0, "interval": 0.22, "spread": 1.2, "pellets": 1, "projectile": false, "range": 50.0, "falloff": [12.0, 30.0, 0.5], "ammo": 24, "color": Color(0.8, 0.8, 0.9)},
	"snowball_gatling": {"name": "Snowball Gatling", "role": "Suppressing fire, drains fast", "damage": 7.0, "interval": 0.11, "spread": 3.5, "pellets": 1, "projectile": true, "speed": 40.0, "gravity": 6.0, "splash": 0.0, "size": 0.15, "ammo": 100, "color": Color(1, 1, 1)},
	"icicle_shotgun": {"name": "Icicle Shotgun", "role": "Point-blank burst", "damage": 8.0, "interval": 1.0, "spread": 7.0, "pellets": 8, "projectile": false, "range": 18.0, "falloff": [5.0, 15.0, 0.25], "ammo": 6, "color": Color(0.6, 0.9, 1)},
	"fish_flinger": {"name": "Fish Flinger", "role": "Heavy hits at mid range", "damage": 30.0, "interval": 0.6, "spread": 0.5, "pellets": 1, "projectile": true, "speed": 36.0, "gravity": 8.0, "splash": 0.0, "size": 0.18, "ammo": 10, "color": Color(0.5, 0.6, 0.7)},
	"sack_swing": {"name": "Sack Swing", "role": "Melee: solid", "damage": 45.0, "interval": 0.75, "spread": 0.0, "pellets": 1, "projectile": false, "melee": true, "range": 2.6, "color": Color(0.8, 0.1, 0.1)},
	"antler_butt": {"name": "Antler Butt", "role": "Melee: strong", "damage": 40.0, "interval": 0.6, "spread": 0.0, "pellets": 1, "projectile": false, "melee": true, "range": 2.6, "color": Color(0.85, 0.75, 0.55)},
	"candy_cane_bonk": {"name": "Candy Cane Bonk", "role": "Melee: quick but light", "damage": 22.0, "interval": 0.45, "spread": 0.0, "pellets": 1, "projectile": false, "melee": true, "range": 2.2, "color": Color(1, 0.3, 0.3)},
	"branch_slap": {"name": "Branch Slap", "role": "Melee: heaviest, long reach", "damage": 60.0, "interval": 0.9, "spread": 0.0, "pellets": 1, "projectile": false, "melee": true, "range": 3.0, "color": Color(0.4, 0.25, 0.1)},
	"flipper_slap": {"name": "Flipper Slap", "role": "Melee: feeble (it's a flipper)", "damage": 12.0, "interval": 0.5, "spread": 0.0, "pellets": 1, "projectile": false, "melee": true, "range": 2.2, "color": Color(0.1, 0.1, 0.12)},
	"ice_cube_pistol": {"name": "Ice Cube Pistol", "role": "Accurate sidearm", "damage": 15.0, "interval": 0.35, "spread": 0.6, "pellets": 1, "projectile": false, "range": 70.0, "falloff": [20.0, 40.0, 0.6], "ammo": 18, "color": Color(0.7, 0.95, 1)},
}


# Magnification while holding the zoom button. At SCOPE_ZOOM and above the view switches to a scope.
const ZOOM := {
	"candy_cane_rifle": 3.0, "toy_crossbow": 3.5,
	"ice_cube_pistol": 1.6, "slingshot": 1.5, "fish_flinger": 1.5, "tack_pistol": 1.4, "coal_lobber": 1.3,
	"jingle_smg": 1.25, "eggnog_beam": 1.2, "snowball_gatling": 1.2, "icicle_shotgun": 1.15,
}
const SCOPE_ZOOM := 2.5


static func zoom_of(id: String) -> float:
	return ZOOM.get(id, 1.0)


static func falloff_mult(w: Dictionary, dist: float) -> float:
	if not w.has("falloff"):
		return 1.0
	var f: Array = w.falloff
	return lerpf(1.0, f[2], clampf(inverse_lerp(f[0], f[1], dist), 0.0, 1.0))

# speed m/s, radius/height = hitbox capsule, swim = speed multiplier in water.
const CLASSES := {
	"santa": {"name": "Santa", "speed": 6.0, "radius": 0.5, "height": 1.9, "hp": 160.0, "jump": 6.5, "swim": 0.45, "weapons": ["candy_cane_rifle", "coal_lobber", "sack_swing"],
		"tagline": "Jolly all-rounder who rides the sleigh with a Reindeer.",
		"blurb": "All-rounder. Teams up with a Reindeer to form the sleigh."},
	"reindeer": {"name": "Reindeer", "speed": 8.5, "radius": 0.45, "height": 1.7, "hp": 120.0, "jump": 8.0, "swim": 0.5, "glide": true, "weapons": ["jingle_smg", "eggnog_beam", "antler_butt"],
		"tagline": "Swift and floaty. Heals friends and pulls the sleigh.",
		"blurb": "Fast, high jumps, hold jump in the air to glide. Heals teammates with eggnog. Pulls the sleigh when Santa climbs aboard."},
	"elf": {"name": "Elf", "speed": 8.0, "radius": 0.32, "height": 1.2, "hp": 85.0, "jump": 7.0, "swim": 0.5, "double_jump": true, "weapons": ["toy_crossbow", "slingshot", "tack_pistol", "candy_cane_bonk"],
		"tagline": "Tiny, nimble, double jump.",
		"blurb": "Tiny hitbox, double jump, fragile, three toys to shoot with."},
	"snowman": {"name": "Snowman", "speed": 4.8, "radius": 0.6, "height": 2.1, "hp": 230.0, "jump": 5.0, "swim": 0.35, "weapons": ["snowball_gatling", "icicle_shotgun", "branch_slap"],
		"tagline": "Big, slow, very hard to melt.",
		"blurb": "Slow, huge, very tanky. Sinks like a stone in water."},
	"penguin": {"name": "Penguin", "speed": 6.0, "radius": 0.38, "height": 1.1, "hp": 110.0, "jump": 6.0, "swim": 2.4, "ice_slide": true, "weapons": ["fish_flinger", "ice_cube_pistol", "flipper_slap"],
		"tagline": "Slippery on ice, a rocket underwater.",
		"blurb": "Swims very fast (and dives), belly-slides on ice."},
}

const ORDER: Array[String] = ["penguin", "santa", "reindeer", "elf", "snowman"]
