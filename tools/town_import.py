#!/usr/bin/env python3
"""Draft top-down town rooms from the original side-view pages.

Runs the original game in the test emulator, loads each town area (region 1) and reads the
decoded page buffer (WRAM $6000 + page*$D0, 16 columns x 13 rows). Every building seen from
the side becomes a house along the top of the room, in the same columns; a door Link can
use (the original marks it with a door tile in the ground row) becomes its doorway, with a
path down to the street. The street keeps rows 4-7 open across the room (the townspeople's
lanes, and the way in from each side). The lower half is a garden made up per page. The
output is a map file to edit by hand afterwards.

usage: town_import.py ROM FIRST LAST [SKIP...] > maps/towns.txt
(areas $00 and $03 repeat $01 and $04: skip them)
"""
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
SKY = 0x40
GROUND_ROW = 11
DOOR_TILES = (0x54, 0x58, 0xEA)      # bank 3 $851A-$851C


def dump(rom, areas):
    base = open(os.path.join(HERE, 'tests', 'enemy.txt')).read().split('save arena')[0]
    out = tempfile.mkdtemp()
    lines = [base, 'save arena\nload arena\n',
             'poke 707 1\npoke 561 0\npoke 3b 0\npoke 736 0\npoke 73d 0\n200\nsave pal\n']
    for a in areas:
        lines.append('load pal\npoke 561 %x\npoke 3b 0\npoke 736 7\npoke 73d 0\n90\nwram a%02x\n' % (a, a))
    script = os.path.join(out, 's.txt')
    open(script, 'w').write(''.join(lines))
    subprocess.run(['node', os.path.join(HERE, 'run.mjs'), rom, script, out], check=True,
                   stdout=subprocess.DEVNULL, cwd=HERE)
    return {a: open(os.path.join(out, 'a%02x.wram' % a), 'rb').read() for a in areas}


# the side view's wall tiles -> the top-down wall: brick, white brick, or planks
BRICK = (0xCD, 0xCE, 0xCF, 0xD0, 0xD1, 0xD2)
WHITE = (0x4E, 0x4F, 0x86, 0x52, 0x57, 0x91)
PLANK = (0x80, 0x81, 0x82, 0x84, 0x85, 0x87, 0x88, 0x89)
FOUNTAIN = (0xD7, 0xD8, 0xD9)


def material(side, c0, c1):
    n = {'#': 0, 'b': 0, 'H': 0, 'f': 0}
    for r in range(6, 11):
        for c in range(c0, c1):
            t = side[r][c]
            if t in BRICK:
                n['#'] += 1
            elif t in WHITE:
                n['b'] += 1
            elif t in PLANK:
                n['H'] += 1
            elif t in FOUNTAIN:
                n['f'] += 3
    best = max(n, key=n.get)
    return best if n[best] else None


def spans(cols):
    """runs of True -> [(start, end)] (end exclusive)"""
    out, c = [], 0
    while c < len(cols):
        if not cols[c]:
            c += 1
            continue
        c0 = c
        while c < len(cols) and cols[c]:
            c += 1
        out.append((c0, c))
    return out


def garden(g, seed, wall):
    """the lower half (rows 8-11): one of a few layouts, varied by the page; a house from
    the back if the page has houses"""
    r = seed * 2654435761 & 0xFFFFFFFF

    def rnd(n):
        nonlocal r
        r = (r * 1103515245 + 12345) & 0x7FFFFFFF
        return (r >> 8) % n
    for c in range(16):
        g[11][c] = 'T'
    kind = rnd(6 if wall else 4)
    if kind >= 4:                       # a house seen from the back: roof, eave, wall
        x = 1 + rnd(8)
        for c in range(x, x + 6):
            g[8][c] = '^'
            g[9][c] = '^'
            g[10][c] = '='
            g[11][c] = wall
        g[11][x + 1] = g[11][x + 4] = 'W'
    elif kind == 0:                       # a fenced flower bed
        x = 2 + rnd(8)
        for c in range(x, x + 5):
            g[8][c] = 'F'
            g[10][c] = 'F'
        g[9][x] = g[9][x + 4] = 'F'
        for c in range(x + 1, x + 4):
            g[9][c] = '*'
    elif kind == 1:                     # a pond
        x = 3 + rnd(7)
        for c in range(x, x + 4):
            g[9][c] = '~'
        for c in range(x + 1, x + 3):
            g[8][c] = '~'
            g[10][c] = '~'
    elif kind == 2:                     # a stone square
        x = 2 + rnd(9)
        for rr in (9, 10):
            for c in range(x, x + 4):
                g[rr][c] = 'S'
    else:                               # a row of trees
        for c in range(1, 15, 3):
            g[9][c] = 'T'
    for _ in range(3):                  # bushes and flowers
        c = rnd(16)
        rr = 8 + rnd(3)
        if g[rr][c] == '.':
            g[rr][c] = 'B' if rnd(2) else '*'
    for c in (0, 15):                   # trees close the corners
        g[10][c] = 'T'


def room(w, page, seed):
    side = [[w[page * 0xD0 + r * 16 + c] for c in range(16)] for r in range(13)]
    g = [['.'] * 16 for _ in range(12)]
    # a building: something other than sky in rows 6-10 of that column
    built = [any(side[r][c] != SKY for r in range(6, 11)) for c in range(16)]
    doors = [c for c in range(16) if side[GROUND_ROW][c] in DOOR_TILES]
    if not doors:                       # a door the original keeps shut until a townsperson
        doors = [c for c in range(16) if side[10][c] == 0x8B][:1]    # opens it (wise men)
    fountain = None
    for c0, c1 in spans(built):
        mat = material(side, c0, c1)
        if mat == 'f':
            fountain = c0
            continue
        if c1 - c0 < 3 or mat is None:  # posts, bushes, trees: a tree
            for c in range(c0, c1):
                g[0][c] = 'T'
                g[1][c] = 'T'
            continue
        for c in range(c0, c1):
            g[0][c] = '^'
            g[1][c] = '='
            edge = c in (c0, c1 - 1)
            g[2][c] = mat if edge else 'W'
            g[3][c] = mat if edge else 'w'
        if c1 - c0 >= 8:                # long fronts: a stretch of plain wall between windows
            for c in range(c0 + 3, c1 - 3, 4):
                g[2][c] = g[3][c] = mat
        for d in doors:
            if c0 <= d < c1:
                if d == c0:             # a door at the very edge: move it in a column
                    d += 1
                elif d == c1 - 1:
                    d -= 1
                g[2][d] = 'd'
                g[3][d] = 'D'
                g[4][d] = ':'
    walls = [material(side, c0, c1) for c0, c1 in spans(built)]
    walls = [m for m in walls if m in ('#', 'b', 'H')]
    for c in range(16):                 # empty ground above the houses: trees behind
        if g[0][c] == '.':
            g[0][c] = 'T'
    for c in range(16):
        g[5][c] = ':'
        g[6][c] = ':'
    garden(g, seed, walls[0] if walls else None)
    if fountain is not None:            # the town's fountain, in the middle of the square
        x = min(max(fountain, 2), 10)
        for c in range(x, x + 4):
            g[8][c] = g[10][c] = 'S'
        g[9][x] = g[9][x + 3] = 'S'
        g[9][x + 1] = g[9][x + 2] = '~'
    return [''.join(r) for r in g]


def main():
    rom, first, last = os.path.abspath(sys.argv[1]), int(sys.argv[2], 0), int(sys.argv[3], 0)
    skip = set(int(a, 0) for a in sys.argv[4:])
    areas = [a for a in range(first, last + 1) if a not in skip]
    ws = dump(rom, areas)
    print('# Towns (region 1): drafted by tools/town_import.py from the side-view pages, then edited.')
    print('# Legend (tools/tilesets.py town): . grass  : street  T tree  ^ roof  = eave  H wall')
    print('#   W window (w its lower half)  d door top  D doorway  ~ water  F fence  B bush')
    print('#   * flowers  S stone')
    print('bank 10')
    for a in areas:
        names = []
        print('\n# area $%02X' % a)
        for p in range(4):
            n = 'town_%02x_%d' % (a, p)
            names.append(n)
            print('room %s' % n)
            for row in room(ws[a], p, a * 4 + p):
                print(row)
        print('area 1 0x%02X town %s' % (a, ' '.join(names)))


if __name__ == '__main__':
    main()
