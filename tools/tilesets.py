#!/usr/bin/env python3
"""Background tilesets of the top-down engine.

Each tileset is one 8 KB CHR pair (sprites + background) and a range of metatile ids:
  town    ids   0-63   CHR 26/27   the original town background bank (4 KB bank 7) with the
                                   top-down pieces it lacks drawn into its side-view-only slots
  field   ids  64-127  CHR 28/29   the original overworld bank (4 KB bank 17): the overworld's
                                   own terrain blocks, for battle arenas
  palace  ids 128-191  CHR 30/31   the original palace tiles (bank 9) plus new stairs, rugs, lava

Original tiles are copied from the user's ROM at build time, in runs of 32 bytes or more, so
the BPS patch refers to them instead of containing them. Everything drawn here is new.

A metatile is (name, map char, tiles, palette, solid):
  tiles    four tile ids TL, TR, BL, BR in the tileset's bank, ('ow', id) for an overworld tile
           copied into a town slot, or a 16x16 art string (new tiles, allocated in free slots)
  solid    bit0 blocks walking, bit1 blocks a hop (water: 1)

usage: tilesets.py inc out.inc            write the engine tables
       tilesets.py preview map.txt dir    draw every room of a map file to dir/<room>.png
"""
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
import gfx  # noqa: E402  (grid, tile_bytes, the placeholder art)

# --------------------------------------------------------------------------- palettes
# 32 bytes per set: 4 background, 4 sprite palettes. Background palette 0 is the HUD's.
PALSETS = {
    'town': [0x0F, 0x30, 0x12, 0x16,  0x0F, 0x30, 0x29, 0x19,  0x0F, 0x27, 0x17, 0x0F,  0x0F, 0x30, 0x10, 0x0F,
             0x0F, 0x18, 0x36, 0x2A,  0x0F, 0x30, 0x10, 0x00,  0x0F, 0x07, 0x36, 0x16,  0x0F, 0x07, 0x36, 0x12],
    'palace': [0x0F, 0x30, 0x12, 0x16, 0x0F, 0x00, 0x10, 0x30, 0x0F, 0x00, 0x16, 0x30, 0x0F, 0x3C, 0x1C, 0x0C,
               0x0F, 0x18, 0x36, 0x2A, 0x0F, 0x30, 0x10, 0x00, 0x0F, 0x16, 0x36, 0x12, 0x0F, 0x16, 0x27, 0x30],
    # the overworld's terrain palettes 0, 1 and 3 as background palettes 1-3
    'field': [0x0F, 0x30, 0x12, 0x16,  0x0F, 0x30, 0x29, 0x19,  0x0F, 0x30, 0x28, 0x17,  0x0F, 0x30, 0x36, 0x21,
              0x0F, 0x18, 0x36, 0x2A,  0x0F, 0x30, 0x10, 0x00,  0x0F, 0x16, 0x36, 0x12,  0x0F, 0x16, 0x27, 0x30],
}
# the Great Palace: blue brick, a darker floor
PALSETS['great'] = [0x0F, 0x30, 0x12, 0x16, 0x0F, 0x01, 0x11, 0x31, 0x0F, 0x01, 0x16, 0x30, 0x0F, 0x2C, 0x1C, 0x0C,
                    0x0F, 0x18, 0x36, 0x2A, 0x0F, 0x30, 0x10, 0x00, 0x0F, 0x16, 0x36, 0x12, 0x0F, 0x16, 0x27, 0x30]
import enemies as _en
for _k in ('field', 'palace', 'great'):
    PALSETS[_k] = PALSETS[_k][:24] + _en.SPRITE_PALS
# town moods after the original towns' own colours (tools/maps.py TOWN_MOOD picks one per area):
# only background palettes 1-3 change: palette 0 is also the HUD's, the sprites keep the town's
_T = PALSETS['town']
TOWN_MOODS = {
    'olive': [0x0F, 0x30, 0x12, 0x16, 0x0F, 0x30, 0x29, 0x19, 0x0F, 0x28, 0x18, 0x0F, 0x0F, 0x37, 0x27, 0x0F],
    'teal':  [0x0F, 0x30, 0x12, 0x16, 0x0F, 0x30, 0x2A, 0x1A, 0x0F, 0x2C, 0x1C, 0x0F, 0x0F, 0x30, 0x10, 0x0F],
    'white': [0x0F, 0x30, 0x12, 0x16, 0x0F, 0x30, 0x29, 0x19, 0x0F, 0x30, 0x27, 0x0F, 0x0F, 0x30, 0x10, 0x0F],
    'dusk':  [0x0F, 0x30, 0x12, 0x16, 0x0F, 0x39, 0x19, 0x09, 0x0F, 0x39, 0x19, 0x0F, 0x0F, 0x33, 0x13, 0x0F],
    'night': [0x0F, 0x30, 0x12, 0x16, 0x0F, 0x1A, 0x0A, 0x0F, 0x0F, 0x10, 0x00, 0x0F, 0x0F, 0x10, 0x00, 0x0F],
}
for _k, _v in TOWN_MOODS.items():
    PALSETS['town_' + _k] = _v + _T[16:]
# region 1 area -> mood, as the original colours its towns (sky and walls)
TOWN_MOOD = {}
for _a in (3, 4, 5, 0x18):
    TOWN_MOOD[_a] = 'olive'
for _a in (6, 7, 8, 0x12, 0x13, 0x14):
    TOWN_MOOD[_a] = 'teal'
for _a in (9, 0xA, 0xB):
    TOWN_MOOD[_a] = 'white'
for _a in (0xF, 0x10, 0x11):
    TOWN_MOOD[_a] = 'dusk'
for _a in (0x15, 0x16, 0x17):
    TOWN_MOOD[_a] = 'night'
TOWN_AREAS = 0x19
PALSET_ORDER = ['town', 'palace', 'field']          # td_pal values (maps.py PALETTES)
PALSET_TILESET = {'town': 'town', 'palace': 'palace', 'field': 'field'}

# --------------------------------------------------------------------------- new art
# Palette keys as in gfx.py: '.'=0, 1-3.
ART = {
    # cobbled street, town palette 3 (white, grey, black)
    'cobble': """
1111.21111111.21
1222.21222222.22
1222.21222222.22
.22..2.222222..2
................
2111111.2111111.
2222222.2222222.
2222222.2222222.
22222...222222..
................
1111.21111111.21
1222.21222222.22
1222.21222222.22
.22..2.222222..2
................
2111111.2111111.
""",
    # wooden fence on grass, palette 2 (orange, brown, black)
    # white picket fence on grass, palette 1 (white, green, dark green)
    'fence': """
2222222222222222
2112222222222112
1111222222221111
1113333333331113
1111111111111113
1113333333331113
1113222222221113
1113222222221113
1113222222221113
1113333333331113
1111111111111113
1113333333331113
1113222222221113
1113222222221113
2333222222222333
2222222222222222
""",
    # flowers in grass, palette 1 (white, green, dark green)
    'flowers': """
3232323232323232
2323231232323232
3232311123232323
2323231232321232
3232323232311123
2321232323231232
3211123232323232
2321232323232323
3232323232323232
2323232323212323
3232312323111232
2323111232212323
3232312323232323
2323232323232321
3232323232323211
2323232323232321
""",
    # grass, palette 1: the town's own grass is a side-view strip; this one tiles both ways
    'grass': """
2222222222222222
2232222222222222
2323222222223222
2222222222232322
2222222222222222
2222222322222222
2222223232222222
2222222222222222
2222222222222322
2232222222223232
2323222222222222
2222222222222222
2222222322222222
2222223232222222
2222222222222222
2222222222222222
""",
    # wooden floor, palette 2
    'floor': """
2222222322222222
2222222322222222
2222222322222222
3333333333333333
2222222222223222
2222222222223222
2222222222223222
3333333333333333
2223222222222222
2223222222222222
2223222222222222
3333333333333333
2222222223222222
2222222223222222
2222222223222222
3333333333333333
""",
    # cellar stone, palette 3
    'cellarwall': """
3333333333333333
2222222312222223
2222222312222223
2222222312222223
3333333333333333
2223122222222231
2223122222222231
2223122222222231
3333333333333333
2222222312222223
2222222312222223
2222222312222223
3333333333333333
2223122222222231
2223122222222231
2223122222222231
""",
    # cellar floor, palette 3
    'cellarfloor': """
2222222222222222
2333333323333333
2333333323333333
2333333323333333
2333333323333333
2333333323333333
2333333323333333
2222222222222222
3333233333333233
3333233333333233
3333233333333233
3333233333333233
3333233333333233
3333233333333233
3333233333333233
2222222222222222
""",
    # pond water, HUD palette 0 (white, blue, red)
    'water': """
2222222222222222
2222222222222222
2211122222222222
2222211222222222
2222222222222222
2222222222221112
2222222222111222
2222222222222222
2222222222222222
2222222222222222
2221112222222222
2211222222222222
2222222222222222
2222222222222112
2222222222211222
2222222222222222
""",
    # round bush on grass, palette 1 (white, green, dark green)
    'bush': """
2222223333222222
2222333313332222
2223331333313222
2233313333331322
2233333313333322
2333133333133332
2333333133333132
2331333333313332
2333331333333332
2333133333133332
2233333313333322
2223313333133222
2222333333332222
2222223333222222
2222222222222222
2222222222222222
""",
    # stone well, palette 3 (white, grey, black)
    'well': """
....33333333....
..331111111133..
.31122222222113.
.31233333333213.
3123333333333213
3123333333333213
3123333333333213
3123333333333213
.31233333333213.
.31122222222113.
..331111111133..
...3222222223...
...3211111123...
...3222222223...
....33333333....
................
""",
    # signpost, palette 2
    'sign': """
................
................
.33333333333333.
3111111111111113
3122222222222213
3121313133131213
3122222222222213
3121331313131213
3122222222222213
3111111111111113
.33333311333333.
......3213......
......3213......
......3213......
......3333......
................
""",
    # table, palette 2
    'table': """
2222222322222222
2333333333333332
3111111111111113
3122222222222213
3122222222222213
3122222222222213
3122222222222213
3111111111111113
3333333333333333
2322322222232232
2322322222232232
3322333333332233
2322322223232232
2333322223233332
2222222223222222
3333333333333333
""",
    # dark doorway into the next room, palette 2
    'doorway': """
3333333333333333
3333333333333333
3333333333333333
3333333333333333
3333333333333333
3333333333333333
3333333333333333
3333333333333333
3333333333333333
3333333333333333
3333333333333333
3333333333333333
3333333333333333
3333333333333333
3333333333333333
3333333333333333
""",
    # palace (palace palettes: 1 greys, 2 red, 3 blue)
    'stairs_down': """
3333333333333333
3222222222222223
3211111111111123
3210000000000123
3210333333330123
3210322222230123
3210321111230123
3210321001230123
3210321001230123
3210321111230123
3210322222230123
3210333333330123
3210000000000123
3211111111111123
3222222222222223
3333333333333333
""",
    'stairs_up': """
1111111111111111
1333333333333331
1222222222222221
1111111111111111
1133333333333311
1122222222222211
1111111111111111
1113333333333111
1112222222222111
1111111111111111
1111333333331111
1111222222221111
1111111111111111
1111133333311111
1111122222211111
1111111111111111
""",
    'rug': """
1111111111111111
1222222222222221
1232222222222321
1223222332223221
1222232222322221
1222223223222221
1223222332223221
1232232222322321
1232232222322321
1223222332223221
1222223223222221
1222232222322221
1223222332223221
1232222222222321
1222222222222221
1111111111111111
""",
    'lava': """
2222223322222222
2222233332222222
2222333113322222
2233311111133222
3331111111111333
1111111111111111
1111122111111111
1111222211111111
2222222222222222
2222222222223322
2222222222233332
2222222223331133
3322222333111111
1133333311111111
1111111111111111
1111111111111111
""",
    'paving': """
2222222122222221
2333333023333330
2333333023333330
2333333023333330
2333333023333330
2333333023333330
2333333023333330
1000000010000000
2222222122222221
2333333023333330
2333333023333330
2333333023333330
2333333023333330
2333333023333330
2333333023333330
1000000010000000
""",
}

# --------------------------------------------------------------------------- tilesets
# town: original town tiles (bank 7). 3c-3f window, 40-41 door planks, 42 brick wall, 43 bricks,
# 45 roof, 47-4a door frame, 4b ground, 4c-4f bush, 54 white brick, 5a stone, ff dark.
TOWN = [
    ('void', 'X', [0xF4] * 4, 0, 3),
    ('grass', '.', 'grass', 1, 0),
    ('path', ':', 'cobble', 3, 0),
    ('tree', 'T', [('ow', 0x68), ('ow', 0x6A), ('ow', 0x69), ('ow', 0x6B)], 1, 3),
    ('wall', '#', [0x43, 0x43, 0x43, 0x43], 2, 3),
    ('roof', '^', [0x45, 0x45, 0x45, 0x45], 2, 3),
    ('eave', '=', [0x45, 0x45, 0xFF, 0xFF], 2, 3),
    ('window', 'W', [0x3C, 0x3E, 0x3D, 0x3F], 2, 3),
    ('door', 'D', [0x41, 0x40, 0x47, 0x48], 2, 0),           # META_DOOR = 8
    ('doortop', 'd', [0x49, 0x4A, 0x40, 0x40], 2, 3),
    ('winlow', 'w', [0x3D, 0x3F, 0x42, 0x42], 2, 3),
    ('house', 'H', [0x42, 0x42, 0x42, 0x42], 2, 3),
    ('water', '~', 'water', 0, 1),
    ('fence', 'F', 'fence', 1, 3),
    ('bush', 'B', 'bush', 1, 3),
    ('flowers', '*', 'flowers', 1, 0),
    ('stone', 'S', [0x5A, 0x5A, 0x5A, 0x5A], 3, 3),
    ('floor', '_', 'floor', 2, 0),
    ('boulder', 'O', [('ow', 0x56), ('ow', 0x58), ('ow', 0x57), ('ow', 0x59)], 2, 3),
    ('cellarwall', 'C', 'cellarwall', 3, 3),
    ('cellarfloor', ',', 'cellarfloor', 3, 0),
    ('table', 't', 'table', 2, 3),
    ('doorway', 'o', 'doorway', 2, 0),
    ('brick', 'b', [0x54, 0x54, 0x54, 0x54], 3, 3),
]
TOWN_COPIES = [(17, 0x56, 4), (17, 0x68, 4)]   # overworld boulder, forest
TOWN_FREE = list(range(0x00, 0x37))

# field: the overworld terrain blocks (bank 0 $87A3, TL BL TR BR) with their palettes.
OW_PAL = {0: 1, 1: 2, 3: 3}
FIELD = [
    ('desert', ':', 4, 0),
    ('grass', '.', 5, 0),
    ('forest', 'T', 6, 3),
    ('swamp', ',', 7, 0),
    ('grave', '+', 8, 3),
    ('road', '=', 9, 0),
    ('lava', 'L', 10, 3 | 0x40),   # $40: burns Link
    ('mountain', 'M', 11, 3),
    ('water', '~', 12, 1),
    ('boulder', 'O', 14, 3),
    ('bridge', 'H', 3, 0),
    ('cave', 'X', 1, 3),
]

# palace: original palace tiles (bank 9): 64/65 bricks, 68/69 dark bricks, ba-bd breakable
# block, 34-37 locked door, a5/a6 column, 8e-91 capital, 84-87 drapes. MtSolid bits: 1 walk,
# 2 hop, $40 burns (lava), 4 breakable (sword), 8 locked door (key), $10 stairs down, $20 stairs up.
PALACE = [
    ('wall', '#', [0x64, 0x65, 0x65, 0x64], 1, 3),
    ('floor', '.', [0x68, 0x69, 0x69, 0x68], 1, 0),
    ('block', 'B', [0xBA, 0xBC, 0xBB, 0xBD], 1, 3 | 4),
    ('door', 'D', [0x34, 0x36, 0x35, 0x37], 1, 3 | 8),
    ('column', '|', [0xA5, 0xA6, 0xA5, 0xA6], 1, 3),
    ('statue', 'S', [0x8E, 0x90, 0x8F, 0x91], 1, 3),
    ('drapes', 'w', [0x84, 0x86, 0x85, 0x87], 3, 3),
    ('rug', 'c', 'rug', 2, 0),
    ('lava', 'L', 'lava', 2, 3 | 0x40),
    ('down', 'v', 'stairs_down', 1, 0x10),
    ('up', '^', 'stairs_up', 1, 0x20),
    ('paving', ',', 'paving', 3, 0),
    ('crystal', 'K', [0x8E, 0x90, 0x8F, 0x91], 3, 3),
    ('fakewall', 'F', [0x64, 0x65, 0x65, 0x64], 1, 0),   # looks like wall, walk through
]
PALACE_FREE = list(range(0x00, 0x34))

LEGACY_CHARS = {'void': 'X', 'grass': '.', 'path': ':', 'tree': 'T', 'wall': '#', 'roof': '^',
                'house': 'H', 'window': 'W', 'door': 'D', 'water': '~', 'fence': 'F', 'bush': 'B',
                'flower': '*', 'stone': 'S', 'floor': '_'}
LEGACY_PAL = [0, 1, 2, 1, 2, 2, 2, 2, 2, 3, 2, 1, 1, 3, 2]
LEGACY_SOLID = [3, 0, 0, 3, 3, 3, 3, 3, 0, 1, 3, 3, 0, 3, 0]

BASE = {'town': 0, 'field': 64, 'palace': 128}
CHR_PAIR = {'town': 26, 'field': 28, 'palace': 30}
CHR_PALACE4 = 8                 # palaces 3, 4 and 6: own sprites, the palace background
CHR_PALACE5 = 10                # the Great Palace


def chr_rom(rom_path):
    return open(rom_path, 'rb').read()[16 + 0x20000:]


def ow_blocks(rom_path):
    prg = open(rom_path, 'rb').read()[16:]
    t = prg[0x07A3:0x07A3 + 64]
    p = prg[0x07E3:0x07E3 + 16]
    return [(t[4 * k], t[4 * k + 2], t[4 * k + 1], t[4 * k + 3], p[k]) for k in range(16)]


def build(rom_path):
    """-> {tileset: (bg_bank_bytes, [(name, char, (tl,tr,bl,br), pal, solid)])}"""
    c = chr_rom(rom_path)
    out = {}

    # town
    bank = bytearray(c[7 * 0x1000:8 * 0x1000])
    free = list(TOWN_FREE)
    copied = {}
    for src, start, n in TOWN_COPIES:
        for i in range(len(free) - n + 1):
            if free[i + n - 1] - free[i] == n - 1:
                break
        dst = free[i]
        del free[i:i + n]
        bank[dst * 16:(dst + n) * 16] = c[src * 0x1000 + start * 16:src * 0x1000 + (start + n) * 16]
        for k in range(n):
            copied[start + k] = dst + k
    seen = {}

    def new_tile(b):
        if b in seen:
            return seen[b]
        t = free.pop(0)
        bank[t * 16:t * 16 + 16] = b
        seen[b] = t
        return t

    metas = []
    for name, ch, spec, pal, solid in TOWN:
        if isinstance(spec, str):
            g = gfx.grid(ART[spec])
            assert len(g) == 16 and all(len(r) == 16 for r in g), name
            tl = [new_tile(gfx.tile_bytes(g, x, y)) for x, y in ((0, 0), (8, 0), (0, 8), (8, 8))]
        else:
            tl = [copied[t[1]] if isinstance(t, tuple) else t for t in spec]
        metas.append((name, ch, tuple(tl), pal, solid))
    out['town'] = (bytes(bank), metas)

    # field
    bank = bytearray(c[17 * 0x1000:18 * 0x1000])
    # the HUD's tiles as the town bank has them (incl. $C5, the sprite-0 marker under "LIFE")
    bank[0xC4 * 16:0x1000] = c[7 * 0x1000 + 0xC4 * 16:8 * 0x1000]
    bank = bytes(bank)
    blocks = ow_blocks(rom_path)
    metas = []
    for name, ch, k, solid in FIELD:
        tl, tr, bl, br, p = blocks[k]
        metas.append((name, ch, (tl, tr, bl, br), OW_PAL.get(p, 1), solid))
    out['field'] = (bank, metas)

    # palace: the original palace bank (9) with new tiles for stairs, rugs, lava and paving
    bank = bytearray(c[9 * 0x1000:10 * 0x1000])
    free = list(PALACE_FREE)
    seen = {}

    def new_tile_p(b):
        if b in seen:
            return seen[b]
        t = free.pop(0)
        bank[t * 16:t * 16 + 16] = b
        seen[b] = t
        return t

    metas = []
    for name, ch, spec, pal, solid in PALACE:
        if isinstance(spec, str):
            g = gfx.grid(ART[spec])
            assert len(g) == 16 and all(len(r) == 16 for r in g), name
            tl = [new_tile_p(gfx.tile_bytes(g, x, y)) for x, y in ((0, 0), (8, 0), (0, 8), (8, 8))]
        else:
            tl = spec
        metas.append((name, ch, tuple(tl), pal, solid))
    out['palace'] = (bytes(bank), metas)
    return out


def legends():
    """{tileset: {char: metatile id}}"""
    res = {'town': {m[1]: i for i, m in enumerate(TOWN)},
           'field': {m[1]: BASE['field'] + i for i, m in enumerate(FIELD)},
           'palace': {m[1]: BASE['palace'] + i for i, m in enumerate(PALACE)}}
    for ts, leg in res.items():
        assert len(leg) == len({'town': TOWN, 'field': FIELD, 'palace': PALACE}[ts]), ts
    return res


def chr_banks(rom_path):
    """24 KB for CHR 4 KB banks 26-31: sprites + background for each tileset; and 8 KB for
    banks 8-9 and 10-11 (once palaces 1 and 2's side-view tiles): sprites for palaces 3, 4
    and 6 and for the Great Palace, each with the palace background."""
    spr = gfx.build(rom_path)[:0x1000]
    ts = build(rom_path)
    # fields and palaces have no townspeople: their sprite bank holds the enemies there
    import enemies
    sprs = {'town': spr}
    for bank in ('field', 'palace', 'palace4', 'palace5'):
        en = bytearray(spr)
        tl, _, _, end, _ = enemies.tiles(gfx.PEOPLE_TILE, bank)
        en[gfx.PEOPLE_TILE * 16:end * 16] = bytes((end - gfx.PEOPLE_TILE) * 16)
        for t, g in tl.items():
            en[t * 16:(t + 1) * 16] = gfx.tile_bytes(g, 0, 0)
        sprs[bank] = bytes(en)
    return (b''.join(sprs[name] + ts[name][0] for name in ('town', 'field', 'palace')),
            sprs['palace4'] + ts['palace'][0], sprs['palace5'] + ts['palace'][0])


def write_inc(rom_path, path):
    ts = build(rom_path)
    tabs = {k: [0] * 192 for k in ('TL', 'TR', 'BL', 'BR', 'Pal', 'Solid')}
    lines = ['; generated by tools/tilesets.py -- do not edit']
    for name, (_, metas) in ts.items():
        for i, (mname, ch, t, pal, solid) in enumerate(metas):
            mid = BASE[name] + i
            for k, v in zip(('TL', 'TR', 'BL', 'BR'), t):
                tabs[k][mid] = v
            tabs['Pal'][mid] = pal
            tabs['Solid'][mid] = solid
            lines.append('MT_%s_%s = %d' % (name.upper(), mname.upper(), mid))
    for k, v in tabs.items():
        lines.append('Mt%s:' % k)
        for r in range(0, 192, 16):
            lines.append('  .byte ' + ','.join('$%02X' % x for x in v[r:r + 16]))
    lines.append('; per palette set (td_pal): 32 palette bytes, CHR pair')
    lines.append('Palettes:')
    for p in PALSET_ORDER + ['great']:
        lines.append('  .byte ' + ','.join('$%02X' % x for x in PALSETS[p]))
    lines.append('PAL_GREAT = %d' % len(PALSET_ORDER))
    moods = list(TOWN_MOODS)
    lines.append('; towns (region 1 areas below TOWN_AREAS): background palettes by mood')
    lines.append('TownMoods:')
    for m in moods:
        lines.append('  .byte ' + ','.join('$%02X' % x for x in TOWN_MOODS[m]))
    lines.append('TOWN_AREAS = %d' % TOWN_AREAS)
    lines.append('TownPal: .byte ' + ','.join(
        '%d' % (1 + moods.index(TOWN_MOOD[a]) if a in TOWN_MOOD else 0) for a in range(TOWN_AREAS)))
    lines.append('; palaces by region (3, 4, 5): CHR pair')
    lines.append('PalaceChr: .byte %d, %d, %d' % (CHR_PAIR['palace'], CHR_PALACE4, CHR_PALACE5))
    lines.append('PalChr:')
    lines.append('  .byte ' + ','.join('%d' % CHR_PAIR[PALSET_TILESET[p]] for p in PALSET_ORDER))
    import people
    lines.append('; townspeople (tools/people.py): original figure -> design; design -> tile, palette')
    lines.append('FigureDesign: .byte ' + ','.join('%d' % d for d in people.FIGURE_DESIGN))
    lines.append('FIGURES = %d' % len(people.FIGURE_DESIGN))
    lines.append('DesignTile: .byte ' + ','.join('%d' % (gfx.PEOPLE_TILE + 8 * d) for d in range(len(people.DESIGNS))))
    lines.append('DesignPal: .byte ' + ','.join('%d' % people.PAL[p] for _, p, _ in people.DESIGNS))
    import enemies
    enemies.write_inc(lines, gfx.PEOPLE_TILE)
    open(path, 'w').write('\n'.join(lines) + '\n')


# --------------------------------------------------------------------------- previews
def jspal():
    import re
    s = open(os.path.join(os.path.dirname(__file__), 'jsnes', 'ppu', 'palette-table.js')).read()
    v = [int(x, 16) for x in re.search(r'Uint32Array\(\[(.*?)\]', s).group(1).split(',')]
    return [(x & 255, (x >> 8) & 255, (x >> 16) & 255) for x in v]


def render(rows, tsname, palset, rom_path, ts=None):
    from PIL import Image
    ts = ts or build(rom_path)
    bank, metas = ts[tsname]
    leg = {ch: m for m in metas for ch in [m[1]]}
    pal = PALSETS[palset]
    rgb = jspal()
    im = Image.new('RGB', (len(rows[0]) * 16, len(rows) * 16))
    for my, r in enumerate(rows):
        for mx, ch in enumerate(r):
            _, _, t, p, _ = leg[ch]
            for q, (dx, dy) in enumerate(((0, 0), (8, 0), (0, 8), (8, 8))):
                b = bank[t[q] * 16:t[q] * 16 + 16]
                for y in range(8):
                    for x in range(8):
                        v = ((b[y] >> (7 - x)) & 1) | (((b[y + 8] >> (7 - x)) & 1) << 1)
                        im.putpixel((mx * 16 + dx + x, my * 16 + dy + y), rgb[pal[p * 4 + v] if v else pal[0]])
    return im


if __name__ == '__main__':
    rom = os.path.join(os.path.dirname(__file__), '..', 'rom', 'z2.nes')
    if sys.argv[1] == 'inc':
        write_inc(rom, sys.argv[2])
    elif sys.argv[1] == 'preview':
        import maps
        os.makedirs(sys.argv[3], exist_ok=True)
        ts = build(rom)
        for name, (tsname, palset, rows) in maps.read_rooms(sys.argv[2]).items():
            render(rows, tsname, palset, rom, ts).resize((512, 384)).save(os.path.join(sys.argv[3], name + '.png'))
