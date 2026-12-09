# Zelda II top-down conversion

A ROM hack project that keeps Zelda II's overworld and replaces every side-scrolling
scene (towns, palaces, battle scenes) with a top-down engine in the style of the first game.

Status: **stage 2 of 6, proof of concept**. Every side-view area now loads as top-down rooms.
Rauru has hand-drawn rooms; all other areas use placeholder rooms until they get their own design.

## Building

Requirements: `cc65` (ca65/ld65), Python 3, and Node 18+ for the test emulator.

```
python3 tools/build.py path/to/your/zelda2.nes     # default: rom/z2.nes
```

The build checks the ROM is Zelda II (USA), then writes `build/z2td.nes` (playable ROM) and
`build/z2td.bps` (patch). The patch holds only new data: it copies everything else from the
original ROM, so it can be shared without sharing the game.
Apply it with Floating IPS, beat, or `python3 tools/apply_bps.py original.nes z2td.bps out.nes`.

`tools/test.sh` builds the ROM, then plays scripted runs in a headless emulator. It saves
screenshots to `build/test/`.

**Never commit `rom/` or `build/`**: they contain the game's data.

## How it works

- **Expanded ROM.** PRG grows from 128 KB to 256 KB (MMC1/SKROM supports this). Banks 0-6 are original. Bank 15 is a copy of
  the original fixed bank 7 with small hooks. Banks 8-14 hold the new engine. CHR banks 26-31 were empty in
  the original and now hold the new graphics.
- **Hooks.** The game's in-game modes dispatch through a table at `$C2EC` in the fixed bank.
  - Mode `$09` (area load) is wrapped to reset the engine.
  - Mode `$0A` stays original, so it still decides which page Link enters on.
  - Mode `$0B` (side-view play) is replaced by `TD_Play` in bank 8.
- **Pages become rooms.** Each side-view area is a chain of up to 4 screen-wide "pages". The engine makes each page
  one 16x12 top-down room. Leaving through the west edge of room 0, or the east edge of the last room,
  sets the exit page and switches to the original mode `$10`. That original logic follows the game's own area links
  (for example Rauru outskirts → Rauru town) or returns Link to the overworld. Nothing about world routing had
  to be rewritten.

## Layout

| Path | What it is |
|---|---|
| `src/engine.s` | Top-down engine: movement, collision, sword, hop, rooms, drawing |
| `src/palace.s` | Palaces: stairs, locked doors and keys, breakable blocks, map items |
| `src/hooks.s` | Patches to the fixed bank (mode table entries, trampolines) |
| `src/z2.inc` | Addresses of original routines and RAM used by the engine |
| `maps/*.txt` | Room designs as text (legend in the file), compiled by `tools/maps.py` (run-length coded) |
| `tools/palace_import.py` | Drafts a palace's top-down rooms from the side-view pages of your ROM |
| `tools/gfx.py` | Original pixel art for top-down Link, sword and tiles, as text grids |
| `tools/people.py` | Townspeople designs (and `preview` to render them next to Link) |
| `tools/enemies.py` | Enemy designs, projectiles, and each enemy type's behaviour and look |
| `tools/tilesets.py` | Tilesets: metatiles per region, CHR banks, palettes |
| `tools/build.py` | Build: expand ROM, assemble, link, splice patches, write ROM and BPS |
| `tools/run.mjs` | Headless test emulator: input scripts, screenshots, RAM watch, code/data log, traces |
| `tools/disasm.py` | Disassembler for studying the original, guided by the code/data log |
| `notes/` | Reverse-engineering notes |

## Graphics

Link is the overworld Link: his four overworld frames are copied at build time from your own
ROM (so the patch only points at them), with new sword poses drawn to match. Town backgrounds
(house fronts, walls, roofs, stone) and field arenas (trees, rocks, sand, swamp...) are built
the same way, from the original town and overworld tiles in your ROM.

Enemies are new 16x16 top-down sprites (`tools/enemies.py`): slimes, beetles, goblins,
knights, spitters, bats, spiders, sandworms and floating eyes, plus their rocks, axes and
spears. Each original enemy type gets one of eight behaviours (hop, walk, throw, flutter,
crawl, drop on a thread, burrow) and keeps its original hit points, damage and XP.

Townspeople are new 8x16 sprites at the overworld Link's scale (`tools/people.py`): nine
designs with side, back and front frames. Each townsperson type keeps the look it has in the
original (the game's figure table at $6DD5 picks the design), so the lady in red, the old
woman, the wise man and the soldier are still recognisable. Other new art is original.

## Controls (top-down)

- D-pad: walk (4 directions)
- B: sword, or talk when next to a townsperson
- Up into a doorway: enter the house (walk out through the bottom to leave)
- Select: cast the selected spell. Start: spell menu (both are the original game's)
- A: hop (the reworked jump). A short committed leap in the facing direction that clears water.
  If there's no dry landing, Link returns to where he took off. Enemies can't touch Link mid-hop.

## Roadmap

1. ~~Setup: toolchain, expanded ROM, hooks, test harness~~
2. ~~Proof of concept: top-down movement, sword, hop, rooms, area links, Rauru~~ (in progress: polish)
3. Towns (in progress): ~~NPCs and dialogue (reusing the game's text)~~, ~~house doors and
   interiors~~, ~~smooth scrolling between rooms~~, ~~spells from the wise men~~, ~~HUD updates~~
   ~~the other towns' rooms (tools/town_import.py drafts them from the side-view pages: each
   building becomes a house in the same place, with the original's wall material and doors)~~
   ~~a townsperson who leads Link indoors opens her door for him~~ (the healers' refill inside
   is the original's code, not yet watched end to end)
4. ~~Enemies and battles~~: ~~encounter arenas spawn their enemies~~, ~~sword damage,
   contact damage and XP with the original numbers~~, ~~knockback and invincibility~~,
   ~~game over~~, ~~a behaviour and new art for every west Hyrule enemy type~~, ~~thrown rocks,
   axes and spears (the shield blocks rocks and spears)~~, ~~item drops (every 6th kill)~~,
   ~~east Hyrule's types (a fire-spitting hopper, sand claws, a hornet, a scorpion, a lizard)~~,
   ~~enemies and bosses in palaces~~
5. ~~Palaces~~: ~~Parapa's 14 areas as top-down rooms (tools/palace_import.py drafts
   them from the side-view pages)~~, ~~elevators become stairs~~, ~~locked doors open with a key~~,
   ~~the sword breaks blocks~~, ~~keys, the candle and other items lie where the original puts
   them and stay taken~~, ~~fairies refill life~~, ~~palace enemies (Myu, Bubble, Ra, Bot, Stalfos, Iron
   Knuckles)~~, ~~the crystal statue (palace done, refill, next level's XP)~~. ~~Horsehead (a 32x32 boss who
   throws his mace, stays beaten)~~. ~~Palace 2 (Midoro) and palace 5 (Ocean): Helmethead, Gooma, Fokka, fake walls~~. ~~Palaces 3, 4 and 6 (Island, Maze Island, Three-Eye Rock): own sprite bank, Wizzrobe, Rebonack charges, Carock vanishes and casts, Barba breathes fire~~. ~~The Great Palace: blue brick, its own sprite bank, Thunderbird, Dark Link~~. ~~The ending: once Dark Link's puff clears, the original's Triforce scene and credits~~. ~~Lava burns Link and throws him back~~
6. Graphics and polish (in progress): ~~each town in the original's colours (daylight, olive,
   teal, white, dusk, night)~~, ~~wooden floors and tables in houses, flagstones in the cellars~~.
   Still open: balance from play-testing
