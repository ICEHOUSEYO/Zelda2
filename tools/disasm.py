#!/usr/bin/env python3
"""CDL-guided 6502 disassembler for the Zelda II ROM (study aid, output is not shipped).

usage: disasm.py rom.nes cdl bank out.s [--labels names.txt]
  Bytes the CDL marks as executed opcodes are decoded as instructions; everything
  else is emitted as .byte. Inline jump tables after `jsr $D385` are shown as .word.
"""
import sys, struct

OPS = {}
def _o(mn, mode, codes):
    for c in codes.split():
        OPS[int(c, 16)] = (mn, mode)
# modes: imp imm zp zpx zpy abs abx aby ind izx izy rel acc
for mn, tbl in {
 'adc': '69imm 65zp 75zpx 6Dabs 7Dabx 79aby 61izx 71izy', 'and': '29imm 25zp 35zpx 2Dabs 3Dabx 39aby 21izx 31izy',
 'asl': '0Aacc 06zp 16zpx 0Eabs 1Eabx', 'bit': '24zp 2Cabs', 'cmp': 'C9imm C5zp D5zpx CDabs DDabx D9aby C1izx D1izy',
 'cpx': 'E0imm E4zp ECabs', 'cpy': 'C0imm C4zp CCabs', 'dec': 'C6zp D6zpx CEabs DEabx',
 'eor': '49imm 45zp 55zpx 4Dabs 5Dabx 59aby 41izx 51izy', 'inc': 'E6zp F6zpx EEabs FEabx',
 'jmp': '4Cabs 6Cind', 'jsr': '20abs', 'lda': 'A9imm A5zp B5zpx ADabs BDabx B9aby A1izx B1izy',
 'ldx': 'A2imm A6zp B6zpy AEabs BEaby', 'ldy': 'A0imm A4zp B4zpx ACabs BCabx', 'lsr': '4Aacc 46zp 56zpx 4Eabs 5Eabx',
 'ora': '09imm 05zp 15zpx 0Dabs 1Dabx 19aby 01izx 11izy', 'rol': '2Aacc 26zp 36zpx 2Eabs 3Eabx',
 'ror': '6Aacc 66zp 76zpx 6Eabs 7Eabx', 'sbc': 'E9imm E5zp F5zpx EDabs FDabx F9aby E1izx F1izy',
 'sta': '85zp 95zpx 8Dabs 9Dabx 99aby 81izx 91izy', 'stx': '86zp 96zpy 8Eabs', 'sty': '84zp 94zpx 8Cabs',
 'bpl': '10rel', 'bmi': '30rel', 'bvc': '50rel', 'bvs': '70rel', 'bcc': '90rel', 'bcs': 'B0rel', 'bne': 'D0rel', 'beq': 'F0rel',
 'brk': '00imp', 'rti': '40imp', 'rts': '60imp', 'php': '08imp', 'plp': '28imp', 'pha': '48imp', 'pla': '68imp',
 'clc': '18imp', 'sec': '38imp', 'cli': '58imp', 'sei': '78imp', 'clv': 'B8imp', 'cld': 'D8imp', 'sed': 'F8imp',
 'dey': '88imp', 'dex': 'CAimp', 'iny': 'C8imp', 'inx': 'E8imp', 'tay': 'A8imp', 'tya': '98imp', 'tax': 'AAimp',
 'txa': '8Aimp', 'tsx': 'BAimp', 'txs': '9Aimp', 'nop': 'EAimp'}.items():
    for t in tbl.split():
        OPS[int(t[:2], 16)] = (mn, t[2:])
LEN = {'imp': 1, 'acc': 1, 'imm': 2, 'zp': 2, 'zpx': 2, 'zpy': 2, 'izx': 2, 'izy': 2, 'rel': 2, 'abs': 3, 'abx': 3, 'aby': 3, 'ind': 3}

def main():
    rom, cdlp, bank, out = sys.argv[1], sys.argv[2], int(sys.argv[3]), sys.argv[4]
    d = open(rom, 'rb').read()[16:]
    nb = len(d) // 0x4000 if False else None
    prg_banks = open(rom, 'rb').read()[4]
    cdl = open(cdlp, 'rb').read()
    data = d[bank * 0x4000:(bank + 1) * 0x4000]
    c = cdl[bank * 0x4000:(bank + 1) * 0x4000]
    base = 0xC000 if bank == prg_banks - 1 else 0x8000
    names = {}
    if '--labels' in sys.argv:
        for line in open(sys.argv[sys.argv.index('--labels') + 1]):
            p = line.split()
            if len(p) >= 2 and not line.startswith('#'):
                names[int(p[0], 16)] = p[1]
    def nm(a):
        return names.get(a, 'L%04X' % a)
    # collect branch/jump targets for labels
    targets = set()
    i = 0
    while i < len(data):
        if c[i] & 2 and data[i] in OPS:
            mn, mode = OPS[data[i]]
            L = LEN[mode]
            if mode == 'rel' and i + 1 < len(data):
                targets.add((base + i + 2 + (data[i + 1] ^ 0x80) - 0x80) & 0xFFFF)
            elif mode in ('abs',) and mn in ('jsr', 'jmp') and i + 2 < len(data):
                targets.add(data[i + 1] | data[i + 2] << 8)
            i += L
        else:
            i += 1
    lines = []
    i = 0
    tbl_after = False
    while i < len(data):
        a = base + i
        lab = (nm(a) + ':') if (a in targets or a in names) else ''
        if c[i] & 2 and data[i] in OPS:
            mn, mode = OPS[data[i]]
            L = LEN[mode]
            ops = data[i + 1:i + L]
            v = ops[0] if L == 2 else (ops[0] | ops[1] << 8 if L == 3 else 0)
            arg = {'imp': '', 'acc': 'a', 'imm': '#$%02X' % v if L == 2 else '', 'zp': '$%02X' % v, 'zpx': '$%02X,x' % v,
                   'zpy': '$%02X,y' % v, 'izx': '($%02X,x)' % v, 'izy': '($%02X),y' % v,
                   'rel': nm((a + 2 + (v ^ 0x80) - 0x80) & 0xFFFF) if L == 2 else '',
                   'abs': (nm(v) if mn in ('jsr', 'jmp') else ('$%04X' % v)), 'abx': '$%04X,x' % v, 'aby': '$%04X,y' % v,
                   'ind': '($%04X)' % v}[mode]
            if mode == 'abs' and mn not in ('jsr', 'jmp') and v in names:
                arg = names[v]
            lines.append('%-10s%-4s %-24s; %04X %s' % (lab, mn, arg, a, ' '.join('%02X' % x for x in data[i:i + L])))
            i += L
            if mn == 'jsr' and v == 0xD385:
                # inline table: words until next executed code byte
                j = i
                while j + 1 < len(data) and not (c[j] & 2) and not (c[j + 1] & 2):
                    w = data[j] | data[j + 1] << 8
                    if w < 0x8000:
                        break
                    lines.append('%-10s.word %-23s; %04X' % ('', nm(w), base + j))
                    targets.add(w)
                    j += 2
                i = j
            if mn in ('rts', 'rti', 'jmp'):
                lines.append('')
        else:
            j = i + 1
            while j < len(data) and j - i < 16 and not (c[j] & 2) and (j == i or not (base + j in targets or base + j in names)):
                j += 1
            lines.append('%-10s.byte %s ; %04X' % (lab, ','.join('$%02X' % x for x in data[i:j]), a))
            i = j
    open(out, 'w').write('\n'.join(lines) + '\n')

if __name__ == "__main__":
    main()
