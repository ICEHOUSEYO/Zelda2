# Zelda II (USA) reverse-engineering notes

Verified in the test emulator unless marked *(guess)*.

## Mapper / banks
- MMC1, 128 KB PRG (8 x 16 KB), 128 KB CHR-ROM. Control `$0F` at reset (8 KB CHR mode). LFF9D writes control, e.g. `$0E` = vertical mirroring.
- Fixed bank 7 at `$C000`. `SwitchBank $FFCC` (A = bank), `SwitchBank0 $FFC5`, `RestoreBank $FFC9` (maps `$0769`).
- Each switchable bank ends with a copy of the reset stub at `$BF70`.
- CHR: 8 KB mode, `SetChrBank $FFB1` (A = 4 KB index, even). Town = 4 KB banks 6 (sprites) / 7 (BG).
  4 KB banks 26-31 are empty (all `$FF`).
- Region banks: `$0769` = 1 west Hyrule, 3 towns *(others to map)*.
- Free space in bank 7: `$D39A-$D3C9` (48), `$FEAA-$FECF` (38), `$FF4C-$FF6F` (36).
  **`$FF4B` is not free**: it is the high byte of `jmp $FFC5` at `$FF49`.

## Frame structure
- Game logic runs inside the NMI (`$C07B`). `$0100` bit 7 clear → sound-only NMI (`LC060`).
- Order in NMI: PPUCTRL/MASK, OAM DMA from `$0200`, PPU buffer at `$0302` (`LD2EC`), scroll (`$FD` X, `$FC` Y),
  sound (`LC1C1`), controllers (`LD346`), timers, OAM clear `LD250` (keeps sprite 0), `StateDispatch $C2CA`.
- PPU buffer format: `hi, lo, ctrl (bit7 +32 inc, bit6 repeat, low 6 = len), data…`, `$FF` end.
- **The side-view engine leaves PPUCTRL increment at +32**; write `$2000` before bulk VRAM writes.
- `$0726` nonzero: NMI keeps rendering off. `$FF` = PPUCTRL shadow (NMI ANDs `$7C`, ORs `$0747` nametable bits).
- Controller: `$F5` = newly pressed, `$F7` = held (A=`$80` B=`$40` Sel=`$20` St=`$10` U=8 D=4 L=2 R=1).
- `$12` frame counter.

## State machine
- `$076C` top state, table at `$C2D8` (1 = in game).
- `$0736` in-game mode, table at `$C2EC`:
  - `$00` load region data (sets `$0707`, `$0561`)
  - `$01-$05` overworld load → `$05` overworld play
  - `$06` overworld tile entry check
  - `$07`/`$08` area prep (mode 8 runs work in the main loop, `LC4CB`)
  - `$09` area load (`$CF3C`, substates via `$073D`)
  - `$0A` area finish (`$C62F` → bank 0 `$8CE1`): sets the entry page `$072A`
  - `$0B` side-view play (`$D3CC`)
  - `$0C`/`$0E` page-to-page links inside side-view
  - `$10` area exit (`$CF4C`): reads `$6AFC + area*4 + $3B`. `(v & $FC) == $FC` → overworld; otherwise
    new area `v>>2`, entry page `v&3`.
- Entering Rauru from the overworld: `5 → 6 → 0 → 7 → 8 → 9 → A → B`. Leaving: `B → 10 → 1 → 2 → 3 → 4 → 5`.

## RAM
| Addr | Meaning |
|---|---|
| `$0706` | world |
| `$0707` | region (0 = overworld areas and battles, 1 = towns, 2+ = palaces *(guess)*) |
| `$0561` | area index within the region |
| `$0717` | last page index of the current area |
| `$072A` | entry page (set by mode `$0A`) |
| `$3B`, `$4D` | Link page, Link X within page (side-view) |
| `$29` | Link Y (side-view) |
| `$73`/`$74` | overworld Y/X tile |
| `$0773`/`$0774` | magic/life current *(guess)*; `$0783`/`$0784` containers *(guess)* |
| `$076E` | CHR bank for the area |
| `$6AFC…` | area exit/link table (4 bytes per area, one per page) |

Unused in all play tested so far (used by the new engine): WRAM `$7A00-$7BFF`. Recheck as coverage grows
(palaces, saves, other worlds).

## HUD tiles
Font in BG tiles `$D0-$FF`: digits `$D0`, letters `A=$DA`, blank `$F4`. The town HUD rows sit at nametable `$2040`.

## PPU, scrolling and the HUD split
- MMC1 control `$0E` (vertical mirroring) is set by mode 8 (`LC4CB`) for side-view areas: nametables 0/1 sit
  side by side.
- NMI start (`$C085`): `$FF = ($FF & $7C) | $0747`, written to PPUCTRL; the buffer copy rewrites PPUCTRL
  from `$FF` for every entry; the NMI tail (`$C1AB`) writes `$FF | $80` again. The scroll registers are
  zeroed at `$C0B4`.
- Side-view play splits the screen under the HUD itself (`$D4B2`): wait for sprite 0, `$FF |= $0746`,
  write PPUCTRL and `$2005 = $FD`. Skipped while `$074C >= 2` (the dialogue box does its own split).
- PPU buffer: `$0725` picks the buffer (0 = `$0302`, write index `$0301`). An entry starting with `$4C lo hi`
  continues at that address, so a buffer elsewhere can be chained on.

## Doors
- The side-view door check (`$E0C5`) compares the tile under Link with the region bank's `$851A/$851B/$851C`
  (towns: `$54`, `$EA`, `$58`); with Up held and `$0479 == 0` it does `inc $075B` and mode `$16`.
- Mode `$16` (`$CFFC`): destination from the region bank's door table `$8817 + area*4 + page`
  (`area = v>>2`, page `v&3`). Only areas `$00-$1B` have entries; `$1C-$21` are house interiors.
- Leaving a house (mode `$10`) with `$075B != 0` sets `$075C = $075B + 4` and decrements `$075B`; the
  original then restores the saved position.
- Area tile buffer (all pages of the current area): WRAM `$6000 + page*$D0`, 16 columns x 13 rows per page.

## Wise men, spells, HUD
- Region 1 area layout: `$00-$1B` towns, `$1C-$21` one-page house interiors, `$30-$3A` wise men's houses
  (page 0 back to town, east of page 1 → `$24+n`), `$24-$2E` their cellars (the wise man is on page 1).
- Rauru's wise man door is shut in the area data. His daughter (type `$14`, waits behind the door with
  `$AF = $80` until Link is near) leads Link in: her dialogue script calls bank 3 `$9A50`
  (`$05B7,x = 2`, `$05BD,x = $FF`); when she reaches the door, its ground tile in the page buffer becomes
  a door tile for about 60 frames.
- Spells are taught by the dialogue script (bank 3 `$B518`): `$077B+n = 1` if `$0783` (magic containers)
  is high enough. `$0749` = selected spell, `$074A` = active spell + 1, `$076F` = active spell bits.
- Side-view play (`$D3CC`) each frame: refills from `$070C` (magic) / `$070D` (life), +2 per frame up to
  containers*32-1; XP gain `$0755/$0756` counted into `$0775/$0776`; bank 0 `$8DC3` casts with Select
  (cost table `$8D7A + spell*8 + magic level`), bank 0 `$968D` redraws dirty HUD rows (`$074F` bits) into
  nametable 0 and flags a level-up (`$074C = 1`).
- Cast flash (bank 0 `$9235`) writes `$3F10-$3F13`, ending with `$0751` and Link's colours from
  `$69D2/$69D8/$69DE`.
- NMI `$C1CD` (runs while `$0729` is set) handles the Start spell menu (`$0524`, bank 0 `$9D91`), the
  level-up menu and the dialogue box.
- Object update routines: table at WRAM `$6D8D` (init `$6D45`), indexed by type.

## Enemies and combat (stage 4)

- Object slots 0-5: active `$B6,x`, type `$A1,x`, x `$4E,x`, HP `$C2,x` (from the region's WRAM
  table `$6D21[type]` at spawn). Other per-type WRAM tables: `$6DD5` (low nibble = XP class,
  bit `$10` = drains XP), `$6DF9` (low nibble = contact damage class, bits 6-7 = drop group).
- Sword hit `$E723`: plays `$ED=$10`, `$C2,x -= $E66C[$0777]` (attack level). At 0 it jumps to
  the kill routine `$E880`: XP class -> `$0414,x`, every 6th kill in a drop group sets an item
  drop (`$05DE` counters, `$E870`), `$0504,x=$25` (puff timer), `$B6,x=2`, sound `$EF=4`.
- XP award `$DDEC`: `$0756 += $DDC0[class]`, `$0755 += $DDDC[class]` (carry); the HUD counts
  it into `$0775/$0776`.
- Link hurt `$E2EF` (X = enemy slot): skipped while `$0518` is set; damage
  `$E2AE[class*8 + $0779]`, halved by SHIELD (`$070F`), `inc $0494` at 0 life,
  `$050C=$20` invincibility, `$0518=4` knockback. C=1 if Link was hurt.
- The NMI decrements every nonzero byte of `$0501-$0519` each frame (`$C175`), which covers
  `$050C` and `$0518`.
- Game over (`$D3CC`): when `$0494` is set and `$050C` is 0: `$0494=0`, `$EC=1`, `$076C=2`,
  `$2001=0`, `jmp $E18A` (needs the region bank; goes to the lives screen).
- Top-down (src/enemy.s): the original spawner still fills the slots; objects with 0 HP are
  dropped for now. The test arena is region 0 area `$22` (three type-5 slimes, HP 3, 2 XP).

## Graphics sources (backgrounds and townspeople)

- Overworld terrain metatiles: bank 0 `$87A3`, 16 entries of 4 tile numbers (TL, BL, TR, BR),
  palette per metatile at `$87E3`. Tiles are in CHR bank 17.
- Terrain under Link when an encounter starts: `$0563` (4 desert, 5 grass, 6 forest, 7 swamp,
  8 graveyard, 9 road, 10 lava, 11 mountain, 12 water). The encounter area is
  `$8409[(terrain-4)*2 + side]` (code at `$CC0F`). Field arenas pick their style from it.
- Overworld Link (bank 17): `$74`/`$76` side (unflipped faces left), `$78` back, `$7A` front.
- Town BG tiles (CHR bank 7): `$3C-$3F` window, `$40/$41` door planks, `$42` wall, `$43` brick,
  `$45` roof, `$47-$4A` door frame, `$54` white brick, `$5A` stone. `$00-$36` are side-view
  only and free in the top-down bank.
- Townspeople: in towns `$6DD5[type]` is the figure's frame offset into bank 3 `$95D4`
  (figure = value/4): 0-1 woman, 2-3 woman (alt), 4-5 stout man, 6-7 old woman, 8-9 wise man,
  10 stout man, 11-12 young man, 13-14 child, 15-16 large woman, 17 soldier.

## Encounter areas and enemy lists (west Hyrule)

- Encounter area by terrain (`$8409` in the overworld bank, low 6 bits = area; two per terrain):
  desert `$1D/$1E`, grass `$22/$23`, forest `$27/$28`, swamp `$2F/$30`, graveyard `$34/$35`,
  road `$39/$3A`, lava `$3B/$3C`; mountain and water have none (`$F4`).
- An area's enemy list is in WRAM at `($D6)`: length byte, then 2 bytes per enemy. Byte 1:
  y row (bits 4-6), column (bits 0-3), bit 7 = already spawned. Byte 2: type (bits 0-5),
  page (bits 6-7). One or two enemies per page.
- Types seen (type: hit points, where): `$04` 3 desert, `$05` 3 grass (slime), `$06` 8
  graveyard, `$0C` 2 desert, `$0D` 3 / `$0E` 4 forest (spiders on threads), `$11`/`$12` 4
  swamp, `$14` 4 forest, `$16` 18 forest, `$18` 24 graveyard (axe thrower), `$19` 12 grass,
  `$1B` 18 / `$1C` 4 desert, `$1D`/`$1E` 3 forest and swamp, `$1F` 4 grass, `$20` 8 desert,
  `$21` 0 / `$22` 2 grass. Road areas only hold type `$01` (no enemies).
- WRAM `$7FC0-$7FFD` is never touched in any test run; the enemy code uses `$7FC0-$7FE6`.

## Palaces (region 3: palaces 1, 2, 5)

- Parapa = areas $00-$0D, palace 2 = $0E-$22, palace 5 = $23-$3E. Palace areas are always 4 pages.
- The original decodes each page into WRAM $6000 + page*$D0 (16 x 13, row-major); $0717 is the
  page being decoded. Tile ids: 40 sky/shaft, 42 interior, 4B brick, 85 ground, 43/44 column,
  46 locked door, 49/4A/D1 statue, 4C breakable block, 4E bridge, 83/84 lava, 80/81 curtain,
  CF/D0 drapes, C0-CE crystal statue. Elevator shafts are columns 7-8.
- Exits: $6AFC + area*4 + slot, slots 0 left, 1 down (elevator), 2 up, 3 right. (v & $FC) == $FC
  leaves to the overworld, else area v>>2, entry page v&3.
- Map items are spawned by the page decoder ($C9A5) as object type 1, $AF = item, $3C = page. The
  item's side-view y is two rows below the top-down room's row.
- "Item / door still here" flags: 4 bits per area in $06xx save RAM. $C2A6 tests (X = page -> A),
  $C295 clears. Table pointer from $C265[CF30()], CF30 = world*5 + region.
- Palace enemy type 0 is the fairy (update $D91E sets $070D = $FF).
- Region 3 HP: $21 = 48 (Horsehead, area $0D page 1), $18/$1E = 16 (Iron Knuckles), $1F = 8 (Stalfos),
  $04 = 4, $0B/$0C = 2, $06/$0E = 250 and $05 = 255 (can't be killed), $00/$14 = 0.
- Palace BG palettes: 0F 00 10 30 / 0F 00 16 30 / 0F 3C 1C 0C.
- Object update table (WRAM $6D8D) in region 3: $14 crystal statue $9AD4, $21 Horsehead $BAC3,
  $18 $9C8C, $1E $BA57, $1F $965A, $0B $9EC1, $04 $DA0C, $0C $BCBC (bank 4).
- Crystal statue ($14, bank 4 $9AEB): needs $0794 (crystals carried) and Link touching it. Then
  dec $0794, $EF=8, $EB=$80, $078C[1 + $056C (+2 + world if world > 0)] = flag (palace done);
  the crystal descends to y $62; $070C/$070D = $FF (refill); XP gain $0755/56 = next level
  ($0770/71) - XP ($0775/76); its list entry ($D6),($BC,x)+1 = $D5 (page 3, type $15 = placed);
  $C295 clears page 3's flag.
- Page flags start as $FF (all present). Region 3's table is at $0680 (CF30 = 3): byte area/2,
  odd areas in the low nibble. Clearing the boss's page flag keeps him beaten (top-down only).
- Boss init (bank 4 $BCA1, types $20 and $21): PageFlag with X = 1 (always page 1); a clear flag
  sets $B6 = 0, so a beaten boss never comes back. $21 is Horsehead in Parapa (area $0D) and
  Helmethead in palace 2 (area $22, HP 48); $20 is Gooma in palace 5 (area $3E, HP 32). Bosses are
  on page 1, crystal statues (type $14) on page 3 of the same area.
- Palace 5: the statue object is on area $3E page 3, but the imported pages put the statue's
  drawing on area $29 page 3; maps/ocean.txt moves it to $3E.
- Region 4 = palaces 3, 4 and 6, in PRG bank 4 like region 3 ($C4B7[region] = PRG bank;
  $C4BD[region] picks the map / enemy-list pointer tables: $8523 / $85A1 for region 3, $A000 /
  $A07E for region 4). Palace 3 = areas $00-$0D, palace 4 = $0E-$1B, palace 6 = $1C-$3D.
  Bosses: $20 Rebonack (72 HP, area $0D), $22 Carock (16 HP, $1B), $21 Barba (192 HP, $39);
  crystal statues on page 3 of those areas. The type tables ($6D00-) come from $A900 in region
  4 ($9400 otherwise); the region loader (game mode 0, $CD40) also copies $88A0-$8B9F to
  $7000-$739F.
- The enemy lists put the boss and statue one area before the curtained hall and statue
  drawing in the decoded pages for palaces 3, 4, 5 and 6 (not 1 and 2). The top-down maps
  follow the lists: statues drawn in the list's statue rooms, the others turned into plain ones.
- Palace CHR: 8 KB bank = $CD2A[world*4 + $056C] (4, 5, 9, 9, 10, ...): 4 KB banks 8-11 and
  18-25 are side-view palace tiles only, so the hack reuses 8-9 for palaces 3, 4 and 6.
- The Great Palace = region 5 (PRG bank 5), world 2: areas $00-$36 ($37+ are empty). Type
  tables: $22 Thunderbird (192 HP, area $34 page 2), $23 Dark Link (248 HP, area $35 page 1);
  $14 / $15 / $17 have 255 HP, $20 none. Its tiles differ: $4C brick, $88 ground, $49 crumbling
  block, $45 / $4F bridge, $83 / $84 lava, $46 / $47 column, $C0 / $C1 drapes, $82 background.
- Area $21 (between $1E's and $28's elevators) crashes the emulator whenever the original loads
  it (an interrupt through the $FFF0 IRQ vector, which holds no code); the top-down Great Palace
  rewrites the two links so the stairs go straight from $1E to $28.
- Dark Link's set-up ($9796) copies him into object slot 0 and clears the slot he spawned in.
- Field and palace enemies were only looked up by type in world 0; the Ocean palace, palaces 4
  and 6 and the Great Palace are in world 2, so the region tables no longer check the world.
- Flag tables: $C265[world * 5 + region]: region 3 world 0 $0680, region 4 world 0 $06A0, region
  5 world 2 $06C0.
- Tests that poke $0707 = 3 from a field battle leave $0680's flags from the previous region,
  so a test sets the page's byte to $FF before visiting a boss.
- Enemy-list byte 1 bit 7 = spawned: set when spawned, cleared on area load ($C542) and when an
  object of a type with $6E41 bit 6 leaves ($DD34), so it can spawn again.

## The ending, lava, east Hyrule

- Bank 5 `$9BBA` (after Link wakes Zelda): `$076C=3`, `$2001=0`, `inc $0726`. Top state 3
  ($C2D8 table) sets `$076E=$0E` and plays the Triforce scene, then Link and Zelda and the
  credits (`$076C` becomes 4). The hack does the same when Dark Link's defeat puff ends.
- Link hurt `$E2EF` subtracts `$E2AE[class*8 + $0779]` from `$0774` (halved when `$070F` is set),
  sets `$074F |= $40` (life meter redraw), `$E9=1` (sound), `$050C=$20`.
- The region loader picks the PRG bank `$0769` = `$C4B7[$0707]`; for region 0 (field battles)
  world 0 is bank 1 (west Hyrule), world 1 bank 1 or 2 by `$070A`, world 2 bank 2 (east Hyrule).
  Both overworld banks use the same encounter areas (`$8409`), but bank 2's type numbers are
  other enemies: desert `$16`/`$18`/`$19`, grass `$14`/`$17`/`$18`, forest `$0D`/`$0E`/`$15`/`$1A`,
  swamp `$11`/`$12`/`$17`, graveyard and lava `$06`/`$1C`, road `$01`.

## Towns

- Region 1 areas `$00`-`$18` are the same in every world (PRG bank 3). `$00` repeats Rauru (`$01`) and
  `$03` repeats `$04`. A page's door table entry (`$8817 + area*4 + page`) of `$C0` or more leads to a
  wise man's house (`$30`-`$3A`); those doors are shut in the side view (tile `$89`/`$8A`/`$8B`, no door
  tile in the ground row). Usable doors have `$54`/`$58`/`$EA` in the ground row under them.
- Side-view wall tiles: `$CD`-`$D2` brick, `$4E`/`$4F`/`$86` white, `$80`-`$89` planks, `$D7`-`$D9`
  a fountain or statue.
- Going through New Kasuto's page-1 door (area `$16` to `$23`) crashes the original in the test
  emulator too (jump to `$ADC5` during mode 9), at least from a poked state.
