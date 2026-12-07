# Project Santa

A Christmas team FPS for up to 4 players on one PC (local split-screen), built in Godot 4.7 with GDScript.
First-cut proof of concept: simple placeholder shapes, made-up balance numbers.

![4-player split-screen](docs/screenshot.png)

## Run

Open the folder in Godot 4.7 (`C:\software\Godot_v4.7.2-stable_win64.exe`) and press F5, or:

```
C:\software\Godot_v4.7.2-stable_win64.exe --path C:\Projects\project-santa
```

## Mode: Present Heist

- 12 presents start under the Christmas tree in the middle of the frozen lake.
- Grab one and carry it to your team's home (Red or Blue) to score it.
- Presents at an enemy home can be raided and carried to yours.
- Carrying a present stows your weapons and slows you a little.
- If the carrier is splatted, the present drops. Anyone can pick it up; a team touching its own dropped present sends it home. Untouched drops go back where they came from after 15 s.
- Most presents at home after 5 minutes wins. Both teams need at least one player to start.

## Characters

| | HP | Speed | Weapons | Special |
|---|---|---|---|---|
| Santa | 160 | 6.0 | Candy Cane Rifle, Coal Lobber (splash) | Forms the sleigh with a Reindeer |
| Reindeer | 120 | 8.5 | Jingle Bell SMG, Eggnog Beam (heals team) | High jump, drives the sleigh |
| Elf | 85 | 8.0 | Toy Crossbow, Slingshot, Tack Pistol | Tiny hitbox, double jump |
| Snowman | 230 | 4.8 | Snowball Gatling, Icicle Shotgun | Huge and tanky, slow swimmer |
| Penguin | 110 | 6.0 | Fish Flinger, Ice Cube Pistol | Swims 2.4x and dives, belly-slides on ice |

**Sleigh:** a Santa and a Reindeer on the same team stand close, either presses interact. The Reindeer drives (18 m/s, land only), Santa rides and shoots. Damage to the sleigh is split between both. Interact again to split up.

## Controls

| | Keyboard left (P1) | Keyboard right (P2) | Gamepad (P3, P4) |
|---|---|---|---|
| Move | WASD | IJKL | Left stick |
| Look | Mouse | Arrow keys | Right stick |
| Fire | Left click / F | Enter / Numpad 0 / `/` | RT / RB |
| Jump | Space | H | A |
| Switch weapon | Q / wheel / 1-3 | U | Y / LB |
| Interact (sleigh) | E | O | X |
| Pause | Esc | Esc | Start |

In the menu, gamepads can press A to join, Y to cycle character, Start to begin.

## Map

Night-time snowfield with a frozen lake around a lit Christmas tree island. Three holes in the ice lead to open water (only the Penguin is quick in there). Bases sit at each end with snow walls and side forts for cover.

## Code layout

- `scripts/game.gd`: autoload with match settings, player configs and mouse input.
- `scripts/characters.gd`: all class and weapon stats in one place, tune here.
- `scripts/match.gd`: split-screen setup, present rules, sleigh, scoring, pause.
- `scripts/player.gd`: movement, swimming, ice, shooting, damage, respawn.
- `scripts/world.gd`: the map, built in code.
- `scripts/model_builder.gd`: placeholder character models from primitives.
- `tests/smoke_test.tscn`: headless rules test. `tests/screenshot.tscn`: renders a 4-player screenshot.

```
C:\software\Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/smoke_test.tscn
```

Uses the GL Compatibility renderer and no C#, so a web export stays possible.

## License

MIT, see [LICENSE](LICENSE). Third-party assets, when added, keep their own licences and are listed in CREDITS.md.
