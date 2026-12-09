#!/usr/bin/env python3
"""Build the top-down Zelda II hack.

  python3 tools/build.py [path/to/Zelda II (USA).nes]

Inputs:  the user's own ROM (default rom/z2.nes, never committed), src/*.s, tools/gfx.py
Outputs: build/z2td.nes  (playable ROM)
         build/z2td.bps  (patch; contains only new data, copies the rest from the original)

ROM layout after expansion (MMC1 / SKROM, 256 KB PRG + 128 KB CHR):
  PRG banks 0-6   original game banks (with small hook patches)
  PRG bank  7     original fixed bank (left unpatched; only mapped for a moment at reset)
  PRG banks 8-14  new code/data for the top-down engine
  PRG bank  15    copy of bank 7 = the new fixed bank at $C000, with hook patches
  CHR             original 128 KB; empty 4 KB banks 26-31 hold the tilesets (tools/tilesets.py),
                  banks 8-11 (palaces 1 and 2's side-view tiles) the other palaces' sprites

Patches are ca65 segments named P<bank>_<addr>_<maxlen> (hex), e.g. P15_FF4B_25.
"""
import hashlib, os, re, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC, BUILD = os.path.join(ROOT, 'src'), os.path.join(ROOT, 'build')
EXPECTED_SHA1 = '353489a57f24a429572e76bd455bc51d821f7036'  # Zelda II (USA) iNES, with header
NEW_BANKS = range(8, 15)


def run(*cmd):
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode:
        sys.exit('command failed: %s\n%s%s' % (' '.join(cmd), r.stdout, r.stderr))


def main():
    rom_path = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, 'rom', 'z2.nes')
    orig = open(rom_path, 'rb').read()
    if hashlib.sha1(orig).hexdigest() != EXPECTED_SHA1:
        sys.exit('ROM does not match Zelda II (USA): sha1 %s' % hashlib.sha1(orig).hexdigest())
    os.makedirs(BUILD, exist_ok=True)
    hdr, prg, chr_ = bytearray(orig[:16]), orig[16:16 + 0x20000], bytearray(orig[16 + 0x20000:])
    banks = [bytearray(prg[i * 0x4000:(i + 1) * 0x4000]) for i in range(8)]
    banks += [bytearray(b'\xff' * 0x4000) for _ in NEW_BANKS]
    banks.append(bytearray(banks[7]))  # bank 15 = fixed

    # graphics
    sys.path.insert(0, os.path.join(ROOT, 'tools'))
    import tilesets
    gfx, gfx4, gfx5 = tilesets.chr_banks(rom_path)
    assert len(gfx) == 6 * 0x1000 and len(gfx4) == len(gfx5) == 2 * 0x1000
    chr_[26 * 0x1000:26 * 0x1000 + len(gfx)] = gfx
    for bank, g in ((tilesets.CHR_PALACE4, gfx4), (tilesets.CHR_PALACE5, gfx5)):
        chr_[bank * 0x1000:bank * 0x1000 + len(g)] = g   # palaces 1 and 2's side-view banks
    tilesets.write_inc(rom_path, os.path.join(SRC, 'gen_tiles.inc'))

    # maps -> src/gen_maps.inc
    run(sys.executable, os.path.join(ROOT, 'tools', 'maps.py'), os.path.join(SRC, 'gen_maps.inc'))

    # assemble
    sources = sorted(f for f in os.listdir(SRC) if f.endswith('.s'))
    patch_segs = []
    for f in sources:
        patch_segs += re.findall(r'\.segment\s+"(P\d+_[0-9A-Fa-f]{4}_[0-9A-Fa-f]+)"', open(os.path.join(SRC, f)).read())
    objs = []
    for f in sources:
        o = os.path.join(BUILD, f[:-2] + '.o')
        run('ca65', '-I', SRC, '-g', '-o', o, os.path.join(SRC, f))
        objs.append(o)
    cfg = ['MEMORY {']
    for b in NEW_BANKS:
        cfg.append('  B%d: start=$8000, size=$4000, file="%s/bank%02d.bin", fill=yes, fillval=$FF;' % (b, BUILD, b))
    for s in patch_segs:
        _, addr, mx = s.split('_')
        cfg.append('  M%s: start=$%s, size=$%s, file="%s/%s.bin";' % (s, addr, mx, BUILD, s))
    cfg.append('}\nSEGMENTS {')
    for b in NEW_BANKS:
        cfg.append('  BANK%d: load=B%d, type=ro, optional=yes;' % (b, b))
    for s in patch_segs:
        cfg.append('  %s: load=M%s, type=ro;' % (s, s))
    cfg.append('}')
    cfgp = os.path.join(BUILD, 'link.cfg')
    open(cfgp, 'w').write('\n'.join(cfg) + '\n')
    run('ld65', '-C', cfgp, '-o', os.path.join(BUILD, 'unused.bin'), '-Ln', os.path.join(BUILD, 'labels.txt'),
        '-m', os.path.join(BUILD, 'map.txt'), *objs)

    for b in NEW_BANKS:
        banks[b][:] = open(os.path.join(BUILD, 'bank%02d.bin' % b), 'rb').read()
    for s in patch_segs:
        _, addr, mx = s.split('_')
        bank, addr = int(s[1:s.index('_')]), int(addr, 16)
        data = open(os.path.join(BUILD, s + '.bin'), 'rb').read()
        base = 0xC000 if bank == 15 else 0x8000
        off = addr - base
        assert 0 <= off and off + len(data) <= 0x4000, s
        banks[bank][off:off + len(data)] = data

    hdr[4] = 16  # 16 x 16 KB PRG
    out = bytes(hdr) + b''.join(bytes(b) for b in banks) + bytes(chr_)
    open(os.path.join(BUILD, 'z2td.nes'), 'wb').write(out)
    open(os.path.join(BUILD, 'z2td.bps'), 'wb').write(make_bps(orig, out))
    print('built build/z2td.nes (%d bytes), build/z2td.bps' % len(out))


# ---- BPS patch writer (source-copy aware, so the patch carries no original game data) ----
def _num(n):
    out = bytearray()
    while True:
        x = n & 0x7f
        n >>= 7
        if n == 0:
            out.append(0x80 | x)
            return out
        out.append(x)
        n -= 1


def _crc(b):
    import zlib
    return zlib.crc32(b) & 0xffffffff


def make_bps(src, dst):
    BLK = 32
    index = {}
    for i in range(0, len(src) - BLK + 1):
        index.setdefault(src[i:i + BLK], i)
    out = bytearray(b'BPS1') + _num(len(src)) + _num(len(dst)) + _num(0)
    src_rel = 0
    lit = bytearray()
    i = 0

    def flush():
        nonlocal lit
        if lit:
            out.extend(_num(((len(lit) - 1) << 2) | 1))  # TargetRead
            out.extend(lit)
            lit = bytearray()

    while i < len(dst):
        if i < len(src) and src[i] == dst[i]:  # SourceRead run
            j = i
            while j < len(dst) and j < len(src) and src[j] == dst[j]:
                j += 1
            if j - i >= 4:
                flush()
                out.extend(_num(((j - i - 1) << 2) | 0))
                i = j
                continue
        m = index.get(dst[i:i + BLK]) if i + BLK <= len(dst) else None
        if m is not None:
            j = 0
            while i + j < len(dst) and m + j < len(src) and src[m + j] == dst[i + j]:
                j += 1
            flush()
            out.extend(_num(((j - 1) << 2) | 2))  # SourceCopy
            d = m - src_rel
            out.extend(_num((abs(d) << 1) | (1 if d < 0 else 0)))
            src_rel = m + j
            i += j
            continue
        lit.append(dst[i])
        i += 1
    flush()
    out += _crc(src).to_bytes(4, 'little') + _crc(dst).to_bytes(4, 'little')
    out += _crc(bytes(out)).to_bytes(4, 'little')
    return bytes(out)


if __name__ == '__main__':
    main()
