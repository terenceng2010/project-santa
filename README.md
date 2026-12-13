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

## Mode: Penguin Run (downhill race)

![Penguin Run hairpin](docs/penguin_run_hairpin.png)

Pick the map in character select: **Tab** (or a gamepad's **Back/Select**, or click the map line) switches between Frozen Lake (Present Heist) and Penguin Run. Phones see the choice in their lobby. In the race it's every player for themselves, so it starts as soon as everyone is ready, whatever colour they picked. Every character can race, but the track is built for penguins.

- A one-way run of about 1.5 km and 170 m of drop down an alpine pass at dusk: the summit start, a chute, banked icy hairpins with street lamps, a mogul field, a big kicker over a gorge, a glacier river, an underwater tunnel through the mountain, a bobsled flume, an ice run with a water lane down one side, two more hairpins, a ski jump, then a sloping cobbled high street through the village (terraced shops, lamps, strings of lights and a big clock hung out over the road) to the finish arch and the town square.
- Downhill uses momentum: slopes speed you up, ice is slippery and fast, snow grips, moguls throw you about. You steer where you look. Penguins toboggan on their bellies the whole way (up to 32 m/s), porpoise out of the water, and **hold jump in the air to flap-glide** (a slow fall with a little push; they can't really fly). Reindeer still glide and Elves still double jump.
- Blue jump ramps on the straights, the moguls, the ice run and the high street give everyone some air, with a fish arc over each one.
- **Secret shortcut:** at Frozen Falls, the water lane down the left side doesn't end. It dives into a glowing ice cave that runs under the last two hairpins with a strong current, and comes up through a pool at the top of the ski jump, whose floor slopes gently up to the road so you swim straight out. It's about as quick as a perfect run round the hairpins, much safer, and lined with big fish.
- Orange arrows before each jump are boost pads that launch everyone over the gap. Rivers and the tunnel have a current that carries even a Snowman along, and the tunnel pulls you under the rock at its mouth.
- Silvery herring line the track (what penguins actually eat): small ones are 10 points and big sparkly ones 50, with the big ones on the risky lines (in the air, in the tunnel, high on the flume walls, in the water lane). Grab fish within 2 s of each other for a combo: x2 after 3, x3 after 6. Fish come back 1.5 s after someone takes them, so everyone gets a go, but each player can take a given fish only once per race (on a phone or with one player on the PC, the fish you've had disappear for you).
- Weapons are on with full damage. A splatted racer is back at their last checkpoint (one per section) after 2 s with 3 s of protection. Falling off the mountain does the same. Ammo bells sit along the track.
- **Chase camera:** the race starts in third person, behind and just above your character, pulled in wherever a wall, the tunnel or cave roof or the winter house is in the way. The crosshair sits where a shot from your character's eyes would land, so aiming works as in first person. **T** (left keyboard), **P** (right keyboard), **D-pad up** or the **VIEW** touch button switches to first person and back. Zooming in with a scope goes to first person while you hold it.
- Bodies lean with the track: they tip with the ground (banking round the bends, pitching on the slopes) and lean into turns the faster they go. It's looks only; collisions don't change.
- The HUD shows your place, fish, time, the section you're in, and a progress strip with a dot per racer. The TV overview chases the leader.
- The race ends when everyone has finished, 60 s after the first finisher, or after 7 minutes. The results show two boards: **finish order** with times, and **fish score**, each listing a player's name (when they gave one) and class, such as "Terence (Penguin)". The host keeps the top 5 times and fish scores in `user://penguin_run_records.json` and calls out a new track or fish record on the results screen.
- The cobbles are slower than snow, so the high street is a steadier run in. One player can race alone against the clock and the saved records.
- **Winter house:** a two-storey glass house closes off the town square. It has a wood fire with a smoking chimney, café tables with tea and hot chocolate, armchairs and sofas round the hearth, a big Christmas tree with presents, LED strings on the frame, and a board on the gallery with the finish order and fish scores. When the race ends everyone stays there and can walk about (no fighting). Anyone still out on the course is brought down to it. The host presses **Enter** (or uses the pause menu's Quit to menu) to take everyone back to the lobby. On a dedicated server the room leader does it, and the server goes back by itself after 10 minutes.
- **Name tags** over players are on by default. The host switches them with **N** (or a click) in character select. On a dedicated server the room leader has a NAME TAGS button.

![Winter house](docs/penguin_run_winter_house.png)

![Bobsled flume](docs/penguin_run_flume.png)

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

Every weapon has a role (long-range, splash, close spray, sidearm, healing...) and a small ammo pool, so you run dry and switch. Ammo refills while you stand in your home base, fully on respawn, and from the golden ammo bells (one in each side fort and four on the flanks, back 20 s after someone takes one). Firing an empty weapon switches to a loaded one. Every character also has an unlimited melee attack as a last resort (Sack Swing, Antler Butt, Candy Cane Bonk, Branch Slap, Flipper Slap), in the weapon list or on the quick-melee button. Close-range weapons (SMG, shotgun, pistols) lose damage with distance. Hold zoom to aim in: the Candy Cane Rifle (3x) and Toy Crossbow (3.5x) get a full sniper scope, while other guns get a light zoom (1.15x to 1.6x). Zooming slows you down, slows your aim and tightens spread. The main menu's **Weapons & characters** page lists every stat; the numbers live in `scripts/characters.gd`.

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

## Phones (play over home Wi-Fi)

The PC always hosts. People at the PC play split-screen as above, and friends join from their phone browser on the same Wi-Fi. Both kinds of player share one lobby and one match.

1. Export the web build once (and again after code changes):
   ```
   C:\software\Godot_v4.7.2-stable_win64_console.exe --headless --path . --export-release "Web" build/web/index.html
   ```
2. Run the game on the PC. The character-select screen shows "Phones join at http://192.168.x.x:8080". The first time, Windows Firewall asks about Godot; allow it on private networks.
3. Friends open that address on their phone (same Wi-Fi, not a guest network), pick a character and team, and tap READY. The match starts when every player, local and phone, is ready and both teams have someone.

**Versions.** The bottom-right corner of the lobby shows a small label like `build ce80ac · ffc37a8`: a fingerprint of the game code, then the git commit. A browser's lobby shows its own and the host's. If they differ, the browser refuses to join and says so: export the web build again (step 1), then reload the page. The fingerprint goes into every export through the small `addons/build_stamp` editor plugin, which is switched on in the project.

On the phone: drag on the left side to move, drag on the right side to aim, and use the FIRE, JUMP, MELEE, ZOOM, SWAP, USE and DROP buttons. Dragging while holding FIRE also aims. ZOOM is a tap toggle on phones: it stays on until you tap it again, swap weapon, melee or get splatted. There is no player cap: every phone that joins gets a player. If a phone locks or loses Wi-Fi mid-match, it reconnects by itself and gets its player back. The TV plays phone players' sounds quieter the further they are from the on-screen players. Phones play their own shot, hit, hurt and splash sounds; the TV plays everything.

On the TV, Tab (or a gamepad's Back/Select button) switches between the split-screen views and an overview camera. If nobody is playing at the PC, the TV shows the overview.

Notes:
- The page is plain http, which browsers don't count as a secure context. The custom page in `web/shell.html` skips Godot's secure-context check and stands in for the audio worklet browsers hide over http. Nothing changes on the phones themselves.
- A second copy of the game can join as a client for testing: `Godot... --path . -- --client 127.0.0.1`.
- `build/windows/ProjectSanta.exe` (from `--export-release "Windows Desktop"`) also hosts, and finds the web build in `build/web`.

## Online (friends over the internet)

Friends open a link in a desktop browser (a phone works too and gets the touch controls) and play on a server you run. There are two ways to host. Both use the same web build and the same netcode.

**What makes it play well over the internet**
- Your own movement happens on your machine straight away (prediction). The server checks it and quietly corrects it if they disagree. In a test with 150 ms of lag, walking needed no corrections at all.
- Other players are shown about 100 ms in the past (more on a slow link), blending between server snapshots, so they move smoothly.
- Hitscan weapons (rifle, SMG, crossbow and so on) count a hit if you were on target on your screen, up to 300 ms back. Projectiles fly on the server as usual.
- A ping counter sits top left. F3 shows the details (snapshot size, delay, corrections). Add `?lag=150` to the page address to try the game with fake lag.
- Each player costs the server about 5 KB/s per friend, so 10 friends need about 4 to 5 Mbps of upload in total.

**Option 1: a VPS (always on, no PC needed)**
1. Rent a small Ubuntu 24.04 VPS in London (1 vCPU and 1 GB RAM is plenty) and point a domain or a free DuckDNS name at its IP.
2. From the project folder: `scp -r deploy you@your-vps:` then `ssh you@your-vps "sudo bash deploy/setup-vps.sh game.example.com ABCD"`. That installs Caddy (HTTPS with an automatic certificate), the game server as a service that restarts itself, and a firewall that only opens SSH, 80 and 443. `ABCD` is an optional join code.
3. Every time you want to publish the game: `.\deploy\deploy.ps1 -Server you@your-vps`. It exports the web build and the server pack, uploads both and restarts the server.
4. Send friends `https://game.example.com/?code=ABCD`. Server logs: `ssh you@your-vps journalctl -u project-santa -f`.

**Option 2: your PC with a Cloudflare tunnel (TV and split-screen still work)**
1. Run the game on the PC as usual. To show the online link on the TV, start it with `-- --public-url https://...`.
2. Install `cloudflared` and run `cloudflared tunnel --url http://localhost:8080`. It prints an `https://....trycloudflare.com` address: that's the link for friends. The game's own web server passes `/ws` through to the game, so this one address is all it needs.
3. For a fixed address on your own domain, use a named tunnel with `deploy/cloudflared/config.yml`.
4. To run a dedicated server at home with no TV (for example on another PC), start Godot with `--headless --path . -- --server --code ABCD` and point the tunnel at it the same way.

**Option 3: Fly.io (always on, no VPS to look after)**
`Dockerfile` and `fly.toml` build the web page and the server pack with headless Godot on Fly's builders and run the dedicated server in London (`lhr`). Fly gives the app HTTPS at `https://project-santa.fly.dev`; the game's own web server serves the page (gzipped) and passes `/ws` through, so nothing else is needed.
1. Once: install `flyctl`, `fly auth login`, then `fly apps create project-santa --org <your-org>` (if the name is taken, pick another and change `app` and `SANTA_PUBLIC_URL` in `fly.toml`). Optional join code: `fly secrets set SANTA_JOIN_CODE=ABCD`.
2. Every time you want to publish the game: `fly deploy` from the project folder (it builds from the committed files in that folder, no local Godot export needed).
3. Logs: `fly logs`. The machine stops when nobody is connected and starts again when someone opens the page (a few seconds). Keep it to one machine (`fly scale count 1`): a match lives in one process.

**Room flow on a dedicated server.** Each friend types a name (and the join code if the link didn't carry it). The first person in runs the room (marked with a *): they pick the map, switch name tags, and press START when everyone's set. The match never starts by itself (the heist still needs someone on each team). Everyone else sees who they're waiting for. Anyone who arrives mid-match waits in the lobby for the next one. If everyone leaves, the server goes back to the lobby after 30 seconds. A friend who drops mid-match gets their player back when they reconnect.

**Server command-line options** (after `--`): `--server`, `--code ABCD`, `--bind 127.0.0.1`, `--ws-port 8910`, `--http-port 8080` (0 = off), `--web-root <folder>`, `--public-url <link>`, `--no-lag-comp`. The code and link can also come from the `SANTA_JOIN_CODE` and `SANTA_PUBLIC_URL` environment variables. Clients: `--client wss://game.example.com/ws`, `--name`, `--join-code`, `--fake-lag 150`.

## Maps

**Frozen Lake** (Present Heist): night-time snowfield with a frozen lake around a lit Christmas tree island. Three holes in the ice lead to open water (only the Penguin is quick in there). Underwater channels run from the lake to a pool at each home base. Everyone swims where they look, so any character can dive in (look down and swim), but the Penguin is by far the fastest. Bases sit at each end with snow walls and side forts for cover.

**Penguin Run** (race): see above. The whole track is generated in `scripts/race_track.gd` from a list of sections (length, turn, grade, kind, width, bank), so it's easy to reshape.

## Code layout

- `scripts/game.gd`: autoload with match settings, player configs and mouse input.
- `scripts/characters.gd`: all class and weapon stats in one place, tune here.
- `scripts/match.gd`: split-screen setup, present rules, sleigh, scoring, pause, TV view, host snapshots and the client view.
- `scripts/net.gd`: hosting, joining, lobby sync and input/snapshot messages (WebSocket).
- `scripts/web_server.gd`: serves the web build to phones. `scripts/client_lobby.gd`: phone character select. `scripts/touch_controls.gd`: on-screen phone controls.
- `scripts/player.gd`: movement, swimming, ice, shooting, damage, respawn.
- `scripts/arena.gd`: the base class every map extends (spawns, water, ice, downhill physics switch).
- `scripts/world.gd`: the Frozen Lake map, built in code.
- `scripts/race_track.gd`: the Penguin Run track, generated from its section list. `scripts/race_mode.gd`: countdown, checkpoints, fish and combos, finish order, results and records. `scripts/fish.gd`: the fish pickups.
- `scripts/model_builder.gd`: low-poly character models from primitives, with joints for the walk animation.
- `scripts/weapon_models.gd`: low-poly weapon props, held in hand and shown in first person.
- `scripts/sfx.gd`: placeholder sound effects synthesised in code (no audio files yet).
- `scripts/server_lobby.gd`: the headless dedicated server's lobby. `deploy/`: VPS setup, Caddy, systemd and Cloudflare tunnel files.
- `tests/online_test.tscn`: dedicated server plus two clients, one on a 150 ms link: join code, names, room leader, prediction, smooth playback and lag-compensated hits. `tests/run_online_test.sh <godot>` runs all three.
- `tests/net_test.tscn`: two-process network test (run with `-- host`, then another copy with `-- client`; add `--ws-port 8911` to both when the game is already running).
- `tests/crowd_test.tscn`: a 16-player match, well past the old 8-slot limit.
- `tests/race_test.tscn`: builds the race track, checks its shape, and lets bots race it end to end (run with `--fixed-fps 60` so it runs faster than real time). `tests/net_race_test.tscn`: two-process check that a client gets the race (`-- host --ws-port 8912`, then `-- client --ws-port 8912`). `tests/race_shot.tscn`: renders screenshots along the track. `tests/race_perf.tscn`: frame times over the start of a race.
- `tests/smoke_test.tscn`: headless rules test. `tests/screenshot.tscn`: renders 4-player screenshots. `tests/perf_test.tscn`: frame-time check while firing.
- `tests/lobby_button_test.tscn`: the touch BACK TO LOBBY button after a race (hidden mid-race, a tap takes everyone back). Pass `-- out.png` without `--headless` to save a screenshot.

```
C:\software\Godot_v4.7.2-stable_win64_console.exe --headless --path . res://tests/smoke_test.tscn
C:\software\Godot_v4.7.2-stable_win64_console.exe --headless --fixed-fps 60 --path . res://tests/race_test.tscn
```

Uses the GL Compatibility renderer and no C#, so the web export works.

## License

MIT, see [LICENSE](LICENSE). Third-party assets, when added, keep their own licences and are listed in CREDITS.md.
