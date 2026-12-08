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
