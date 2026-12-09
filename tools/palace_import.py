#!/usr/bin/env python3
"""Draft top-down palace rooms from the original side-view pages.

Runs the original game in the test emulator, loads each area of a palace and reads the
decoded page buffer (WRAM $6000 + page*$D0, 16 columns x 13 rows) and the area links
($6AFC + area*4: left, down, up, right). Each page becomes one room seen from above: the
side-view cross-section is used as the floor plan (walls stay walls, open space becomes
floor), so corridors, platforms, block walls and locked doors keep their places. Elevator
shafts become stairs (v down, ^ up). The output is a map file to edit by hand afterwards.

usage: palace_import.py ROM REGION FIRST LAST NAME > maps/NAME.txt
"""
import os
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))

# original metatile -> top-down map character (tools/tilesets.py PALACE)
SYM = {0x40: ',', 0x42: ',', 0x4B: '#', 0x85: ',', 0x43: '|', 0x44: '|', 0x46: 'D',
       0x49: 'S', 0x4A: 'S', 0xD1: 'S', 0x4C: 'B', 0x4E: '.', 0x83: 'L', 0x84: 'L',
       0x80: 'c', 0x81: 'c', 0xCF: 'w', 0xD0: 'w', 0xC2: ',', 0xC3: ',', 0xC4: ',', 0x47: 'F', 0x45: ','}
# the Great Palace (region 5) has its own tiles: 4C is its brick, 49 the crumbling block,
# 45 / 4F a bridge over the lava, C0 / C1 hanging drapes, 43 / 44 torches, C2-C6 clouds
SYM_GREAT = {0x40: ',', 0x42: ',', 0x4C: '#', 0x88: '#', 0x46: '|', 0x47: '|', 0x82: ',',
             0x49: 'B', 0x4A: 'S', 0x4B: 'S', 0x45: '.', 0x4F: '.', 0x4E: '.', 0x50: ',',
             0x83: 'L', 0x84: 'L', 0x80: 'c', 0x81: 'c', 0xC0: 'w', 0xC1: 'w', 0x43: ',',
             0x44: ',', 0xC2: ',', 0xC3: ',', 0xC4: ',', 0xC5: ',', 0xC6: ','}
WALLS = (0x4B, 0x85)
WALK = set('.,cF')


def dump(rom, region, areas):
    base = open(os.path.join(HERE, 'tests', 'enemy.txt')).read().split('save arena')[0]
    out = tempfile.mkdtemp()
    lines = [base, 'save arena\nload arena\n',
             'poke 707 %x\npoke 561 0\npoke 3b 0\npoke 736 0\npoke 73d 0\n200\nsave pal\n' % region]
    for a in areas:
        lines.append('load pal\npoke 561 %x\npoke 3b 0\npoke 736 7\npoke 73d 0\n90\nwram a%02x\n' % (a, a))
    script = os.path.join(out, 's.txt')
    open(script, 'w').write(''.join(lines))
    subprocess.run(['node', os.path.join(HERE, 'run.mjs'), rom, script, out], check=True,
                   stdout=subprocess.DEVNULL, cwd=HERE)
    return {a: open(os.path.join(out, 'a%02x.wram' % a), 'rb').read() for a in areas}


def links(w, area):
    o = 0x6AFC - 0x6000 + area * 4
    return list(w[o:o + 4])


def room(w, page, down, up):
    side = [[w[page * 0xD0 + r * 16 + c] for c in range(16)] for r in range(13)]
    g = [[SYM.get(side[r][c], 'K' if 0xC0 <= side[r][c] <= 0xCE else '#') for c in range(16)]
         for r in range(12)]
    if SYM is SYM_GREAT:
        g = [[SYM.get(side[r][c], '#') for c in range(16)] for r in range(12)]
    # background columns span the corridor in side view: keep a pillar at each end only
    for c in range(16):
        r = 0
        while r < 12:
            if g[r][c] != '|':
                r += 1
                continue
            r1 = r
            while r1 < 12 and g[r1][c] == '|':
                r1 += 1
            for rr in range(r + 1, r1 - 1):
                g[rr][c] = ','
            r = r1
    # locked doors fill their corridor downward
    for r in range(12):
        for c in range(16):
            if g[r][c] == 'D':
                rr = r + 1
                while rr < 11 and g[rr][c] in WALK:
                    g[rr][c] = 'D'
                    rr += 1
    # elevator shafts (columns 7-8): open floor = down, open ceiling = up. The stairs go
    # where the shaft meets the corridor beside it; the rest of the shaft is wall.
    shaft_down = side[12][7] not in WALLS and down
    shaft_up = side[0][7] not in WALLS and up

    def meets(r):
        return g[r][7] in WALK and (g[r][6] in WALK or g[r][9] in WALK)
    if shaft_down:
        rows = [r for r in range(1, 11) if meets(r)]
        if rows:
            r0 = max(rows)
            for c in (7, 8):
                g[r0][c] = 'v'
                for r in range(r0 + 1, 12):
                    g[r][c] = '#'
    if shaft_up:
        rows = [r for r in range(1, 11) if meets(r)]
        if rows:
            r0 = min(rows)
            for c in (7, 8):
                g[r0][c] = '^'
                for r in range(0, r0):
                    g[r][c] = '#'
    # closed bottom and top rows
    for c in range(16):
        if g[11][c] in WALK:
            g[11][c] = '#'
    return [''.join(r) for r in g]


def main():
    rom, region, first, last, name = os.path.abspath(sys.argv[1]), int(sys.argv[2], 0), int(sys.argv[3], 0), \
        int(sys.argv[4], 0), sys.argv[5]
    areas = list(range(first, last + 1))
    if region == 5:
        global SYM, WALLS
        SYM, WALLS = SYM_GREAT, (0x4C, 0x88)
    ws = dump(rom, region, areas)
    print('# %s: drafted by tools/palace_import.py from the side-view pages, then edited.' % name)
    print('# Legend (tools/tilesets.py PALACE): # wall  . floor  , paving  | column  S statue')
    print('#   B breakable block (sword)  D locked door (key)  v / ^ stairs down / up  c rug')
    print('#   w drapes  L lava  K crystal statue  F wall Link can walk through')
    for a in areas:
        lk = links(ws[a], a)
        print('\n# area $%02X: left %02X down %02X up %02X right %02X' % (a, *lk))
        names = []
        for p in range(4):
            n = '%s_%02x_%d' % (name, a, p)
            names.append(n)
            print('room %s palace' % n)
            for row in room(ws[a], p, lk[1] != 0, lk[2] != 0):
                print(row)
        print('area %d 0x%02X palace %s' % (region, a, ' '.join(names)))


if __name__ == '__main__':
    main()
