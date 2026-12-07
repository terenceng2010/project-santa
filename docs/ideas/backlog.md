# Ideas backlog

Not started. Written down on 2026-12-07 to revisit later.

## PvE modes (friends' request)

### Giant Santa boss
- **Goal:** every human player teams up against one huge Santa in the arena.
- **Mechanics:** a boss with a big HP bar and attack phases (present barrage, sleigh charge, ground-pound shockwave on the ice). Weak spots on his back and his sack reward flanking and teamwork. He summons waves of small elf minions when his health drops.
- **Reuses:** the arena, weapons, projectiles, the snapshot networking and the scaled-up Santa model. The new work is the boss AI, the phase logic and a boss HP bar in the HUD.

### Christmas turkey monster hunt
- **Goal:** a short, story-driven hunt for a rampaging giant turkey that escaped Christmas dinner.
- **Mechanics:** a few chapters. Players track it through areas (footprints, feathers), it fights back and flees, and players chase it to a final fight. There are simple objectives between chapters (rescue the elves, rebuild the trap).
- **Story and cutscenes:** short in-engine cutscenes with camera paths and caption text at chapter starts and ends, shown on the TV and on phones. Anyone can tap to skip.
- **Reuses:** characters, weapons and networking. The new work is the creature AI, larger or extra maps, a cutscene player and chapter flow.

## Reducing friction for friends
- QR code on the TV lobby so nobody types the address.
- Auto-rejoin after a phone locks or drops (done 2026-12-07).
- No player cap: any number of phones can join (done 2026-12-07).
- Quick join: one tap gives a random character on the smaller team.
- Drop-in mid-match instead of waiting for the next round.
- A first-time controls overlay on phones that fades after a few seconds.
- An optional Windows .exe for the host, so Godot doesn't need to be open.
