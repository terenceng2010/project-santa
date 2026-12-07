# Project Santa

A Christmas team FPS for up to 4 players on one PC (local split-screen), built in Godot 4.7 with GDScript.
First-cut proof of concept: simple placeholder shapes, made-up balance numbers.

![4-player split-screen](docs/screenshot.png)

![Character select](docs/character_select.png)

## Run

Open the folder in Godot 4.7 (`C:\software\Godot_v4.7.2-stable_win64.exe`) and press F5, or:

```
C:\software\Godot_v4.7.2-stable_win64.exe --path C:\Projects\project-santa
```

## Mode: Present Heist

- 12 presents start under the Christmas tree in the middle of the frozen lake.
- Grab one and carry it to your team's home (Red or Blue) to score it.
- Presents at an enemy home can be raided and carried to yours.
- Carrying a present slows you a little, but you can still use every weapon. A carrier's melee also shoves the enemy back. Drop the present any time with the drop button.
- If the carrier is splatted, the present drops. Anyone can pick it up; a team touching its own dropped present sends it home. Untouched drops go back where they came from after 15 s.
- Most presents at home after 5 minutes wins. Both teams need at least one player to start.

## Characters

| | HP | Speed | Weapons | Special |
|---|---|---|---|---|
| Santa | 160 | 6.0 | Candy Cane Rifle, Coal Lobber (splash) | Forms the sleigh with a Reindeer |
| Reindeer | 120 | 8.5 | Jingle Bell SMG, Eggnog Beam (heals team) | High jump, glides (hold jump in the air), drives the sleigh |
| Elf | 85 | 8.0 | Toy Crossbow, Slingshot, Tack Pistol | Tiny hitbox, double jump |
| Snowman | 230 | 4.8 | Snowball Gatling, Icicle Shotgun | Huge and tanky, slow swimmer |
| Penguin | 110 | 6.0 | Fish Flinger, Ice Cube Pistol | Swims 2.4x and dives, belly-slides on ice (1.6x) |

**Sleigh:** a Santa and a Reindeer on the same team stand close, either presses interact. The Reindeer drives (18 m/s, land only), Santa rides and shoots. Damage to the sleigh is split between both. Interact again to split up.

## Respawning

Splatted players respawn at home after 4 s with 10 s of spawn protection (they blink). Firing a weapon ends the protection early.

## Ammo and weapon roles

Every weapon has a role (long-range, splash, close spray, sidearm, healing...) and a small ammo pool, so you run dry and switch. Ammo refills while you stand in your home base, and fully on respawn. Firing an empty weapon switches to a loaded one. Every character also has an unlimited melee attack as a last resort (Sack Swing, Antler Butt, Candy Cane Bonk, Branch Slap, Flipper Slap), in the weapon list or on the quick-melee button. Close-range weapons (SMG, shotgun, pistols) lose damage with distance. Hold zoom to aim in: the Candy Cane Rifle (3x) and Toy Crossbow (3.5x) get a full sniper scope, while other guns get a light zoom (1.15x to 1.6x). Zooming slows you down, slows your aim and tightens spread. The main menu's **Weapons & characters** page lists every stat; the numbers live in `scripts/characters.gd`.

## Controls

| | Keyboard left (P1) | Keyboard right (P2) | Gamepad (P3, P4) |
|---|---|---|---|
| Move | WASD | IJKL | Left stick |
| Look | Mouse | Arrow keys | Right stick |
| Fire | Left click / F | Enter / Numpad 0 / `/` | RT / RB |
| Jump | Space | H | A |
| Switch weapon | Q / wheel / 1-4 | U | Y / LB |
| Quick melee | V / middle click | N | R3 (click right stick) |
| Zoom (hold) | Right click / C | M / Numpad 2 | LT |
| Interact (sleigh) | E | O | X |
| Drop present | G | Y | B |
| Pause | Esc | Esc | Start |

### Character select

Each player uses their own controls: press the join button (Space / H / gamepad A), pick a character with left/right (A-D / J-L / stick), switch team with up/down, then press join again to ready up. Each card shows the character's HP, speed and weapons. Q / U / B backs out. When everyone is ready and both teams have a player, a 3-second countdown starts the match. F1 opens the old setup screen, kept for debugging.

## Map

Night-time snowfield with a frozen lake around a lit Christmas tree island. Three holes in the ice lead to open water (only the Penguin is quick in there). Underwater channels run from the lake to a pool at each home base. Everyone swims where they look, so any character can dive in (look down and swim), but the Penguin is by far the fastest. Bases sit at each end with snow walls and side forts for cover.

## Code layout

- `scripts/game.gd`: autoload with match settings, player configs and mouse input.
- `scripts/characters.gd`: all class and weapon stats in one place, tune here.
- `scripts/match.gd`: split-screen setup, present rules, sleigh, scoring, pause.
- `scripts/player.gd`: movement, swimming, ice, shooting, damage, respawn.
- `scripts/world.gd`: the map, built in code.
- `scripts/model_builder.gd`: low-poly character models from primitives, with joints for the walk animation.
- `scripts/weapon_models.gd`: low-poly weapon props, held in hand and shown in first person.
- `scripts/sfx.gd`: placeholder sound effects synthesised in code (no audio files yet).
- `tests/smoke_test.tscn`: headless rules test. `tests/screenshot.tscn`: renders 4-player screenshots. `tests/perf_test.tscn`: frame-time check while firing.

```
C:\software\Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/smoke_test.tscn
```

Uses the GL Compatibility renderer and no C#, so a web export stays possible.

## License

MIT, see [LICENSE](LICENSE). Third-party assets, when added, keep their own licences and are listed in CREDITS.md.
