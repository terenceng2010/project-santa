class_name Characters

# First-cut balance numbers; tune freely.
const WEAPONS := {
	"candy_cane_rifle": {"name": "Candy Cane Rifle", "damage": 34.0, "interval": 0.55, "spread": 0.3, "pellets": 1, "projectile": false, "range": 120.0, "color": Color(1, 0.3, 0.3)},
	"coal_lobber": {"name": "Coal Lobber", "damage": 70.0, "interval": 1.1, "spread": 0.0, "pellets": 1, "projectile": true, "speed": 26.0, "gravity": 14.0, "splash": 3.5, "size": 0.25, "ammo": 8, "color": Color(0.08, 0.08, 0.08)},
	"jingle_smg": {"name": "Jingle Bell SMG", "damage": 8.0, "interval": 0.08, "spread": 2.5, "pellets": 1, "projectile": false, "range": 50.0, "color": Color(1, 0.85, 0.2)},
	"toy_crossbow": {"name": "Toy Crossbow", "damage": 48.0, "interval": 0.9, "spread": 0.0, "pellets": 1, "projectile": false, "range": 150.0, "color": Color(0.4, 1, 0.4)},
	"slingshot": {"name": "Slingshot", "damage": 24.0, "interval": 0.4, "spread": 0.5, "pellets": 1, "projectile": true, "speed": 42.0, "gravity": 9.0, "splash": 0.0, "size": 0.12, "ammo": 30, "color": Color(0.6, 0.4, 0.2)},
	"eggnog_beam": {"name": "Eggnog Beam (heals team)", "damage": 6.0, "interval": 0.1, "spread": 0.0, "pellets": 1, "projectile": false, "range": 18.0, "heal": true, "color": Color(1, 0.95, 0.75)},
	"tack_pistol": {"name": "Tack Pistol", "damage": 14.0, "interval": 0.2, "spread": 1.0, "pellets": 1, "projectile": false, "range": 60.0, "color": Color(0.8, 0.8, 0.9)},
	"snowball_gatling": {"name": "Snowball Gatling", "damage": 9.0, "interval": 0.1, "spread": 2.5, "pellets": 1, "projectile": true, "speed": 45.0, "gravity": 5.0, "splash": 0.0, "size": 0.15, "ammo": 150, "color": Color(1, 1, 1)},
	"icicle_shotgun": {"name": "Icicle Shotgun", "damage": 9.0, "interval": 0.9, "spread": 7.0, "pellets": 8, "projectile": false, "range": 30.0, "color": Color(0.6, 0.9, 1)},
	"fish_flinger": {"name": "Fish Flinger", "damage": 28.0, "interval": 0.5, "spread": 0.5, "pellets": 1, "projectile": true, "speed": 36.0, "gravity": 8.0, "splash": 0.0, "size": 0.18, "ammo": 25, "color": Color(0.5, 0.6, 0.7)},
	"ice_cube_pistol": {"name": "Ice Cube Pistol", "damage": 18.0, "interval": 0.3, "spread": 0.8, "pellets": 1, "projectile": false, "range": 70.0, "color": Color(0.7, 0.95, 1)},
}

# Projectile weapons carry limited ammo (refilled at your home base); hitscan ones don't.

# speed m/s, radius/height = hitbox capsule, swim = speed multiplier in water.
const CLASSES := {
	"santa": {"name": "Santa", "speed": 6.0, "radius": 0.5, "height": 1.9, "hp": 160.0, "jump": 6.5, "swim": 0.45, "weapons": ["candy_cane_rifle", "coal_lobber"],
		"blurb": "All-rounder. Teams up with a Reindeer to form the sleigh."},
	"reindeer": {"name": "Reindeer", "speed": 8.5, "radius": 0.45, "height": 1.7, "hp": 120.0, "jump": 8.0, "swim": 0.5, "glide": true, "weapons": ["jingle_smg", "eggnog_beam"],
		"blurb": "Fast, high jumps, hold jump in the air to glide. Heals teammates with eggnog. Pulls the sleigh when Santa climbs aboard."},
	"elf": {"name": "Elf", "speed": 8.0, "radius": 0.32, "height": 1.2, "hp": 85.0, "jump": 7.0, "swim": 0.5, "double_jump": true, "weapons": ["toy_crossbow", "slingshot", "tack_pistol"],
		"blurb": "Tiny hitbox, double jump, fragile, three toys to shoot with."},
	"snowman": {"name": "Snowman", "speed": 4.8, "radius": 0.6, "height": 2.1, "hp": 230.0, "jump": 5.0, "swim": 0.35, "weapons": ["snowball_gatling", "icicle_shotgun"],
		"blurb": "Slow, huge, very tanky. Sinks like a stone in water."},
	"penguin": {"name": "Penguin", "speed": 6.0, "radius": 0.38, "height": 1.1, "hp": 110.0, "jump": 6.0, "swim": 2.4, "ice_slide": true, "weapons": ["fish_flinger", "ice_cube_pistol"],
		"blurb": "Swims very fast (and dives), belly-slides on ice."},
}

const ORDER: Array[String] = ["santa", "reindeer", "elf", "snowman", "penguin"]
