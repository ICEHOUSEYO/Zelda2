#!/usr/bin/env python3
"""Generate the top-down CHR bank (8 KB: 4 KB sprites + 4 KB background).

usage: gfx.py out.bin original.nes [preview.png]

All art here is original. The only tiles taken from the original ROM are the HUD
font/icon/bar tiles (upper part of the town background bank), copied at build time from the
user's own ROM so the HUD text code can reuse the game's tile numbering.
(tiles $60-$FF are copied; new metatile art must stay below $60)

Pixel keys: '.'=0 (transparent / background colour), then 1,2,3 per palette.
Letters are aliases so art is easier to read:
  sprites (Link palette):  b=1 brown, s=2 skin, g=3 green
  sword palette:           w=1 white, l=2 light grey, d=3 dark
  background:              1,2,3 directly
"""
import sys

ALIAS = {'.': 0, '0': 0, '1': 1, '2': 2, '3': 3, 'b': 1, 's': 2, 'g': 3, 'w': 1, 'l': 2, 'd': 3}


def grid(text):
    rows = [r.strip() for r in text.strip('\n').split('\n')]
    rows = [r for r in rows if r]
    return [[ALIAS[c] for c in r] for r in rows]


def tile_bytes(g, x0, y0):
    """8x8 tile from grid g at (x0,y0) -> 16 bytes of NES planar data."""
    lo, hi = bytearray(8), bytearray(8)
    for y in range(8):
        for x in range(8):
            v = g[y0 + y][x0 + x]
            lo[y] |= (v & 1) << (7 - x)
            hi[y] |= ((v >> 1) & 1) << (7 - x)
    return bytes(lo + hi)


# --------------------------------------------------------------------------- sprites
# 16x16 metasprites; stored as two 8x16 halves (tiles n,n+1 = left, n+2,n+3 = right).
LINK_DOWN_0 = """
......gggg......
....gggggggg....
...gggggggggg...
...bbbbbbbbbb...
..sbssssssssbs..
..sbsbssssbsbs..
...ssssssssss...
....ssssssss....
..gggggggggggg..
.sggggbbbbggggs.
.ssgggbbbbgggss.
..gggggggggggg..
...gggg..gggg...
...bbb....bbb...
...bbb....bbb...
................
"""
LINK_DOWN_1 = """
......gggg......
....gggggggg....
...gggggggggg...
...bbbbbbbbbb...
..sbssssssssbs..
..sbsbssssbsbs..
...ssssssssss...
....ssssssss....
..gggggggggggg..
.sggggbbbbggggs.
.ssgggbbbbgggss.
..gggggggggggg..
...gggg..gggg...
....bb....bbb...
..........bbb...
................
"""
LINK_UP_0 = """
......gggg......
....gggggggg....
...gggggggggg...
...gggggggggg...
..bbbbbbbbbbbb..
..bbbbbbbbbbbb..
...bbbbbbbbbb...
....bbbbbbbb....
..gggggggggggg..
.sggggggggggggs.
.ssggggggggggss.
..gggggbbggggg..
...gggg..gggg...
...bbb....bbb...
...bbb....bbb...
................
"""
LINK_UP_1 = """
......gggg......
....gggggggg....
...gggggggggg...
...gggggggggg...
..bbbbbbbbbbbb..
..bbbbbbbbbbbb..
...bbbbbbbbbb...
....bbbbbbbb....
..gggggggggggg..
.sggggggggggggs.
.ssggggggggggss.
..gggggbbggggg..
...gggg..gggg...
...bbb....bb....
...bbb..........
................
"""
LINK_RIGHT_0 = """
.....gggggg.....
...gggggggggg...
..gggggggggggg..
.gggggbbbbbbg...
ggg..bbsssssss..
gg...bssssbsss..
.....bsssssssss.
......sssssss...
.....gggggggg...
....gggggsssg...
....ggggbbbbgg..
....gggggggggg..
.....ggg.ggg....
.....bbb.bbbb...
.....bbb.bbbb...
................
"""
LINK_RIGHT_1 = """
.....gggggg.....
...gggggggggg...
..gggggggggggg..
.gggggbbbbbbg...
ggg..bbsssssss..
gg...bssssbsss..
.....bsssssssss.
......sssssss...
.....gggggggg...
....gggggsssg...
....ggggbbbbgg..
....gggggggggg..
....ggg...ggg...
...bbb.....bbb..
...bb......bbb..
................
"""
LINK_ATK_DOWN = """
......gggg......
....gggggggg....
...gggggggggg...
...bbbbbbbbbb...
..sbssssssssbs..
..sbsbssssbsbs..
...ssssssssss...
....ssssssss....
..gggggggggggg..
.sggggbbbbgggg..
.ssgggbbbbgggg..
..ggggggggggss..
...gggg..gggss..
...bbb....bbb...
...bbb....bbb...
................
"""
LINK_ATK_UP = """
......gggg....ss
....gggggggg..ss
...gggggggggg.g.
...gggggggggg.g.
..bbbbbbbbbbbbg.
..bbbbbbbbbbbbg.
...bbbbbbbbbb.g.
....bbbbbbbb.gg.
..ggggggggggggg.
.sgggggggggggg..
.ssgggggggggg...
..gggggbbggggg..
...gggg..gggg...
...bbb....bbb...
...bbb....bbb...
................
"""
LINK_ATK_RIGHT = """
.....gggggg.....
...gggggggggg...
..gggggggggggg..
.gggggbbbbbbg...
ggg..bbsssssss..
gg...bssssbsss..
.....bsssssssss.
......sssssss...
.....ggggggggss.
....ggggggggggss
....ggggbbbbgg..
....gggggggggg..
.....ggg.ggg....
.....bbb.bbbb...
.....bbb.bbbb...
................
"""
# sword pointing down (8x16): tip at bottom
SWORD_V = """
...dd...
.dddddd.
..dwwd..
...ww...
...lw...
...lw...
...lw...
...lw...
...lw...
...lw...
...lw...
...lw...
...lw...
...lw...
...ll...
....l...
"""
# sword pointing right (16x16, blade in rows 7-8); hilt at left
SWORD_H = """
................
................
................
................
................
................
.d..............
.dd.............
dddwlllllllllll.
dwwwwwwwwwwwwwwl
.dd.............
.d..............
................
................
................
................
"""


# enemies (palette 3: 1 = dark red, 2 = orange, 3 = white); all original designs
SLIME_0 = """
................
................
................
................
................
......1111......
....11222211....
...1222222221...
..122332233221..
..122332233221..
.12222222222221.
.12222222222221.
.12222222222221.
..122222222221..
...1111111111...
................
"""
SLIME_1 = """
................
................
................
................
................
................
................
.....111111.....
...1122222211...
..122332233221..
.1222332233222 1
1222222222222221
1222222222222221
.12222222222221.
..111111111111..
................
"""
BRUTE_0 = """
..1..........1..
..11........11..
...12111111211..
....12222221....
...1233223321...
...1233223321...
...1222222221...
....12111121....
..112222222211..
.12212222221221.
.12212222221221.
.33.12222221.33.
....12222221....
....121..121....
...111....111...
................
"""
BRUTE_1 = """
..1..........1..
..11........11..
...12111111211..
....12222221....
...1233223321...
...1233223321...
...1222222221...
....12111121....
..112222222211..
.12212222221221.
.12212222221221.
.33.12222221.33.
....12222221....
....121..121....
....11....111...
...111..........
"""
PUFF = """
................
.....3....3.....
..3...3..3...3..
...3..2..2..3...
....2.2222.2....
.....222222.....
.33.22233222.33.
...222333322....
....223333222...
.33.22233222.33.
.....222222.....
....2.2222.2....
...3..2..2..3...
..3...3..3...3..
.....3....3.....
................
"""


# townsfolk (palette: b=hair, s=skin, g=clothes); right-facing side view, left = flipped
VILL_DOWN_0 = """
................
.....bbbbbb.....
....bbbbbbbb....
...bbbssssbbb...
...bbsssssssb...
...bbsbsssbsb...
...bbssssssbb...
....bssssssb....
.....gggggg.....
....gggggggg....
...sgggggggggs..
...sgggggggggs..
....gggggggg....
....gggggggg....
.....bb..bb.....
................
"""
VILL_DOWN_1 = """
................
.....bbbbbb.....
....bbbbbbbb....
...bbbssssbbb...
...bbsssssssb...
...bbsbsssbsb...
...bbssssssbb...
....bssssssb....
.....gggggg.....
....gggggggg....
...sgggggggggs..
...sgggggggggs..
....gggggggg....
....gggggggg....
....bb....bb....
................
"""
VILL_SIDE_0 = """
................
.....bbbbbb.....
....bbbbbbbbb...
...bbbbsssss....
...bbbssssbs....
...bbbsssssss...
....bbssssss....
.....bsssss.....
.....ggggggg....
....gggggsgg....
....ggggggsg....
....ggggggg.....
....ggggggg.....
....ggggggg.....
.....bb..bb.....
................
"""
VILL_SIDE_1 = """
................
.....bbbbbb.....
....bbbbbbbbb...
...bbbbsssss....
...bbbssssbs....
...bbbsssssss...
....bbssssss....
.....bsssss.....
.....ggggggg....
....gggggsgg....
....ggggggsg....
....ggggggg.....
....ggggggg.....
....ggggggg.....
....bb....bb....
................
"""

# --------------------------------------------------------------------------- background
# Each metatile is 16x16 built from four 8x8 tiles; we draw it as one 16x16 grid.
MT_ART = {
 'grass': """
1111111111111111
1111111211111111
1111112121111111
1111111111111111
1111111111111211
1111111111112121
1121111111111111
1212111111111111
1111111111111111
1111111111111111
1111111112111111
1111111121211111
1111111111111111
1211111111111111
2121111111111121
1111111111111212
""",
 'path': """
1111111111111111
1111111111111111
1111211111111111
1111111111111111
1111111111111211
1111111111111111
1111111111111111
1111111111111111
1111111112111111
1111111111111111
1111111111111111
1121111111111111
1111111111111111
1111111111111111
1111111111112111
1111111111111111
""",
 'tree': """
.....222222.....
...2222222222...
..222322223222..
.22223222232222.
.22222222222222.
2222232222322222
2232222222222322
2222222232222222
2222322222222222
.22222222223222.
.22232222222222.
..222222222222..
...2222332222...
.....33333......
....3333333.....
................
""",
 'wall': """
3333333333333333
2222222322222223
2222222322222223
2222222322222223
3333333333333333
2223222222232222
2223222222232222
2223222222232222
3333333333333333
2222222322222223
2222222322222223
2222222322222223
3333333333333333
2223222222232222
2223222222232222
3333333333333333
""",
 'roof': """
2222222222222222
2112211221122112
2112211221122112
2222222222222222
1221122112211221
1221122112211221
2222222222222222
2112211221122112
2112211221122112
2222222222222222
1221122112211221
1221122112211221
2222222222222222
2112211221122112
2112211221122112
3333333333333333
""",
 'house': """
1111111111111111
1111111111111111
1113111111131111
1111111111111111
1111111111111111
1111111111111111
1111111311111111
1111111111111111
1111111111111111
1111111111111111
1131111111111131
1111111111111111
1111111111111111
1111111111111111
1111111111111111
3333333333333333
""",
 'window': """
1111111111111111
1111111111111111
1113333333311111
1113000300311111
1113000300311111
1113000300311111
1113333333311111
1113000300311111
1113000300311111
1113000300311111
1113333333311111
1111111111111111
1111111111111111
1111111111111111
1111111111111111
3333333333333333
""",
 'door': """
1111111111111111
1111333333331111
1113222222223111
1132222222222311
1132232222322311
1132222222222311
1132222222222311
1132232222322311
1132222222222311
1132222222233311
1132222222233311
1132232222322311
1132222222222311
1132222222222311
1132222222222311
3333333333333333
""",
 'water': """
1111111111111111
1111111111111111
1122211111111111
1211121111111111
1111111111111111
1111111111222111
1111111112111211
1111111111111111
1111111111111111
1112221111111111
1121112111111111
1111111111111111
1111111111111111
1111111111112221
1111111111121112
1111111111111111
""",
 'fence': """
1111111111111111
1111111111111111
1113311111133111
1113331111133311
1113331111133311
3333333333333333
2223332222233322
1113331111133311
1113331111133311
3333333333333333
2223332222233322
1113331111133311
1113331111133311
1112221111122211
1111111111111111
1111111111111111
""",
 'bush': """
1111111111111111
1111222222211111
1122222222222111
1222232222232211
1222222222222221
2222222322222222
2232222222222322
2222222222222222
2222222223222222
2222322222222222
1222222222222221
1222222222232221
1122222222222211
1111222222221111
1111111111111111
1111111111111111
""",
 'flower': """
1111111111111111
1111111111111111
1113111111111111
1132311111111111
1113111111111111
1111111111113111
1111111111132311
1111111111113111
1111111111111111
1111111111111111
1111311111111111
1113231111111111
1111311111111111
1111111111111311
1111111111113231
1111111111111311
""",
 'void': """
0000000000000000
0000000000000000
0000000000000000
0000000000000000
0000000000000000
0000000000000000
0000000000000000
0000000000000000
0000000000000000
0000000000000000
0000000000000000
0000000000000000
0000000000000000
0000000000000000
0000000000000000
0000000000000000
""",
 'stone': """
3333333333333333
3222222332222223
3211112332111123
3211112332111123
3222222332222223
3333333333333333
3322222222222333
3321111111112333
3321111111112333
3322222222222333
3333333333333333
3222222332222223
3211112332111123
3211112332111123
3222222332222223
3333333333333333
""",
 'floor': """
1111111211111112
1111111211111112
1111111211111112
2222222222222222
1112111111121111
1112111111121111
1112111111121111
2222222222222222
1111111211111112
1111111211111112
1111111211111112
2222222222222222
1112111111121111
1112111111121111
1112111111121111
2222222222222222
""",
}
# metatile order defines the metatile id used in maps (must match src/td_tiles.inc)
MT_ORDER = ['void', 'grass', 'path', 'tree', 'wall', 'roof', 'house', 'window', 'door', 'water',
            'fence', 'bush', 'flower', 'stone', 'floor']


def build(orig_rom):
    spr = bytearray(b'\x00' * 0x1000)
    bg = bytearray(b'\x00' * 0x1000)

    # sprites: 8x16 mode, tile pairs; metasprite k occupies tiles 4k..4k+3
    metas = [LINK_DOWN_0, LINK_DOWN_1, LINK_UP_0, LINK_UP_1, LINK_RIGHT_0, LINK_RIGHT_1,
             LINK_ATK_DOWN, LINK_ATK_UP, LINK_ATK_RIGHT, SWORD_H]
    for k, art in enumerate(metas):
        g = grid(art)
        assert len(g) == 16 and all(len(r) == 16 for r in g), k
        t = 4 * k
        spr[(t + 0) * 16:(t + 1) * 16] = tile_bytes(g, 0, 0)
        spr[(t + 1) * 16:(t + 2) * 16] = tile_bytes(g, 0, 8)
        spr[(t + 2) * 16:(t + 3) * 16] = tile_bytes(g, 8, 0)
        spr[(t + 3) * 16:(t + 4) * 16] = tile_bytes(g, 8, 8)
    g = grid(SWORD_V)
    t = 4 * len(metas)  # vertical sword: one 8x16 sprite
    spr[t * 16:(t + 1) * 16] = tile_bytes(g, 0, 0)
    spr[(t + 1) * 16:(t + 2) * 16] = tile_bytes(g, 0, 8)
    # townsfolk: metasprites 11-14 (tiles 44-59)
    for k, art in enumerate([VILL_DOWN_0, VILL_DOWN_1, VILL_SIDE_0, VILL_SIDE_1], start=11):
        g = grid(art)
        assert len(g) == 16 and all(len(r) == 16 for r in g), k
        t = 4 * k
        for q, (x, y) in enumerate([(0, 0), (0, 8), (8, 0), (8, 8)]):
            spr[(t + q) * 16:(t + q + 1) * 16] = tile_bytes(g, x, y)

    # enemies: metasprites 15-19 (tiles 60-79)
    for k, art in enumerate([SLIME_0, SLIME_1, BRUTE_0, BRUTE_1, PUFF], start=15):
        g = grid(art.replace(' ', '.'))
        assert len(g) == 16 and all(len(r) == 16 for r in g), k
        t = 4 * k
        for q, (x, y) in enumerate([(0, 0), (0, 8), (8, 0), (8, 8)]):
            spr[(t + q) * 16:(t + q + 1) * 16] = tile_bytes(g, x, y)

    # background: metatile m uses tiles 4m..4m+3 (TL, TR, BL, BR)
    for m, name in enumerate(MT_ORDER):
        g = grid(MT_ART[name])
        assert len(g) == 16 and all(len(r) == 16 for r in g), name
        for q, (x, y) in enumerate([(0, 0), (8, 0), (0, 8), (8, 8)]):
            bg[(4 * m + q) * 16:(4 * m + q + 1) * 16] = tile_bytes(g, x, y)
    assert 4 * len(MT_ORDER) <= 0x60
    # HUD font, icons and bars: copy tiles $60-$FF from the original town BG bank (CHR 4 KB bank 7)
    chr_rom = open(orig_rom, 'rb').read()[16 + 0x20000:]
    bg[0x600:0x1000] = chr_rom[7 * 0x1000 + 0x600:8 * 0x1000]
    return bytes(spr) + bytes(bg)


def preview(data, path):
    from PIL import Image
    pal = [(0, 0, 0), (200, 120, 40), (250, 200, 160), (40, 180, 40)]
    im = Image.new('RGB', (256, 128))
    for half in range(2):
        for t in range(256):
            b = data[half * 0x1000 + t * 16: half * 0x1000 + t * 16 + 16]
            for y in range(8):
                for x in range(8):
                    c = ((b[y] >> (7 - x)) & 1) | (((b[y + 8] >> (7 - x)) & 1) << 1)
                    im.putpixel((half * 128 + (t % 16) * 8 + x, (t // 16) * 8 + y), pal[c])
    im.resize((768, 384), Image.NEAREST).save(path)


if __name__ == '__main__':
    data = build(sys.argv[2])
    open(sys.argv[1], 'wb').write(data)
    if len(sys.argv) > 3:
        preview(data, sys.argv[3])
