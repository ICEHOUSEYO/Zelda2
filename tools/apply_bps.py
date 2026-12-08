#!/usr/bin/env python3
"""Apply a BPS patch:  apply_bps.py original.nes patch.bps out.nes"""
import sys, zlib


def apply(src, patch):
    assert patch[:4] == b'BPS1', 'not a BPS patch'
    pos = 4

    def num():
        nonlocal pos
        data, shift = 0, 1
        while True:
            x = patch[pos]
            pos += 1
            data += (x & 0x7f) * shift
            if x & 0x80:
                return data
            shift <<= 7
            data += shift

    src_size, dst_size, meta = num(), num(), num()
    pos += meta
    assert len(src) == src_size, 'source size mismatch'
    assert zlib.crc32(src) & 0xffffffff == int.from_bytes(patch[-12:-8], 'little'), 'source CRC mismatch'
    out = bytearray()
    src_rel = dst_rel = 0
    end = len(patch) - 12
    while pos < end:
        d = num()
        cmd, length = d & 3, (d >> 2) + 1
        if cmd == 0:
            out += src[len(out):len(out) + length]
        elif cmd == 1:
            out += patch[pos:pos + length]
            pos += length
        elif cmd == 2:
            o = num()
            src_rel += -(o >> 1) if o & 1 else (o >> 1)
            out += src[src_rel:src_rel + length]
            src_rel += length
        else:
            o = num()
            dst_rel += -(o >> 1) if o & 1 else (o >> 1)
            for _ in range(length):
                out.append(out[dst_rel])
                dst_rel += 1
    assert len(out) == dst_size
    assert zlib.crc32(out) & 0xffffffff == int.from_bytes(patch[-8:-4], 'little'), 'output CRC mismatch'
    return bytes(out)


if __name__ == '__main__':
    src = open(sys.argv[1], 'rb').read()
    open(sys.argv[3], 'wb').write(apply(src, open(sys.argv[2], 'rb').read()))
    print('ok')
