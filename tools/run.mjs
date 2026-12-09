// Headless NES runner for testing builds.
// usage: node run.js rom.nes script.txt outdir
// script lines:  <frames> [buttons...]   e.g. "60 START", "30 RIGHT A", "shot name", "ram name", "save name", "load name"
import fs from 'fs';
import path from 'path';
import * as jsnes from './jsnes/index.js';
import pngjs from 'pngjs';
const { PNG } = pngjs;

const [romPath, scriptPath, outDir = 'out'] = process.argv.slice(2);
fs.mkdirSync(outDir, { recursive: true });
let fb = new Uint32Array(256 * 240);
const nes = new jsnes.NES({
  onFrame: (b) => { fb = b.slice ? b.slice() : b; },
  onAudioSample: () => {},
  emulateSound: false,
});
const romBuf = fs.readFileSync(romPath);
nes.loadROM(romBuf.toString('binary'));
const prgSize = romBuf[4] * 0x4000;
const nBanks = romBuf[4];
let bankAt8000 = 0, bankAtC000 = nBanks - 1;
const cdl = new Uint8Array(prgSize);
const mm = nes.mmap;
const origLRB = mm.loadRomBank.bind(mm);
mm.loadRomBank = (bank, addr) => { bank %= nBanks; if (addr === 0x8000) bankAt8000 = bank; else bankAtC000 = bank; origLRB(bank, addr); };
const chrUsed = new Map();
// irqlog: report which line raises an IRQ (the game never expects one)
const origSIS = nes.cpu.setIrqSource.bind(nes.cpu);
let irqSeen = 0;
nes.cpu.setIrqSource = (src, on) => { if (on && irqSeen++ < 3) console.log('irqlog source', src, 'frame', frameNo, 'I', nes.cpu.F_INTERRUPT); origSIS(src, on); };
const origLVB = mm.loadVromBank.bind(mm);
mm.loadVromBank = (bank, addr) => { const k = bank % 32; chrUsed.set(k, (chrUsed.get(k) || 0) + 1); origLVB(bank, addr); };
mm.loadRomBank(0, 0x8000); mm.loadRomBank(nBanks - 1, 0xc000);
let cdlOn = false;
const jsrLog = new Set();
const ring = new Array(20000).fill(0); let ringI = 0;
let trapAddr = -1, trapVal = -1, trapped = false;
function onOp(pc) {
  if (pc < 0x6000 && process.env.LOWPC && !globalThis.lowSeen) { globalThis.lowSeen = 1; const o = []; for (let k = 60; k >= 1; k--) { const e = ring[(ringI - k + ring.length) % ring.length]; o.push(((e >> 16) & 15).toString(16) + ':' + (e & 0xffff).toString(16)); } fs.writeSync(2, 'LOWPC ' + pc.toString(16) + ' sp ' + nes.cpu.REG_SP.toString(16) + ' after ' + o.join(' ') + '\n'); }
  ring[ringI] = pc | ((pc < 0xc000 ? bankAt8000 : bankAtC000) << 16); ringI = (ringI + 1) % ring.length;
  if (!cdlOn || pc < 0x8000) return;
  const off = pc < 0xc000 ? bankAt8000 * 0x4000 + (pc - 0x8000) : bankAtC000 * 0x4000 + (pc - 0xc000);
  const op = nes.cpu.mem[pc];
  cdl[off] |= 2;
  // mark operand bytes as code
  const len = OPLEN[op];
  for (let i = 0; i < len; i++) cdl[off + i] |= 1;
}
const OPLEN = new Uint8Array(256).fill(1);
{
  // 6502 instruction lengths by addressing mode
  const two = [0x09,0x29,0x49,0x69,0xA0,0xA2,0xA9,0xC0,0xC9,0xE0,0xE9,0x05,0x06,0x24,0x25,0x26,0x45,0x46,0x65,0x66,0x84,0x85,0x86,0xA4,0xA5,0xA6,0xC4,0xC5,0xC6,0xE4,0xE5,0xE6,0x15,0x16,0x35,0x36,0x55,0x56,0x75,0x76,0x94,0x95,0x96,0xB4,0xB5,0xB6,0xD5,0xD6,0xF5,0xF6,0x01,0x21,0x41,0x61,0x81,0xA1,0xC1,0xE1,0x11,0x31,0x51,0x71,0x91,0xB1,0xD1,0xF1,0x10,0x30,0x50,0x70,0x90,0xB0,0xD0,0xF0];
  const three = [0x0D,0x0E,0x20,0x2C,0x2D,0x2E,0x4C,0x4D,0x4E,0x6C,0x6D,0x6E,0x8C,0x8D,0x8E,0xAC,0xAD,0xAE,0xCC,0xCD,0xCE,0xEC,0xED,0xEE,0x19,0x1D,0x1E,0x39,0x3D,0x3E,0x59,0x5D,0x5E,0x79,0x7D,0x7E,0x99,0x9D,0xB9,0xBC,0xBD,0xBE,0xD9,0xDD,0xDE,0xF9,0xFD,0xFE];
  for (const o of two) OPLEN[o] = 2; for (const o of three) OPLEN[o] = 3;
}
nes.cpu.onOp = onOp;
const wmap = new Uint8Array(0x8000);
function dumpRing(a, v) {
  const out = [];
  for (let k = 0; k < ring.length; k++) { const e = ring[(ringI + k) % ring.length]; out.push(((e >> 16) & 15).toString(16) + ':' + (e & 0xffff).toString(16)); }
  console.log('TRAP write $' + a.toString(16) + '=' + v.toString(16) + ' at frame ' + frameNo + '\n' + out.join(' '));
}
let logw = new Set(); let logwN = 0;
const onWriteFn = (a, v) => { if (logw.has(a) && logwN++ < 400) console.log('W $' + a.toString(16) + '=' + v.toString(16) + ' pc ' + (ring[(ringI + ring.length - 1) % ring.length] & 0xffff).toString(16) + ' f' + frameNo + ' line ' + nes.ppu.line + ' ron ' + nes.ppu.renderingOn + ' md ' + nes.ppu.maskDelay + ' v ' + nes.ppu.vramAddress.toString(16));
   if (a === trapAddr && !trapped && (trapVal === -1 || (trapVal === -2 ? v !== 0 : v === trapVal))) { trapped = true; dumpRing(a, v); }
   if (a < 0x2000) wmap[a & 0x7ff] = 1; else if (a >= 0x6000 && a < 0x8000) wmap[a] = 1; };
nes.cpu.onWrite = onWriteFn;
const C = jsnes.Controller;
const BTN = { A: C.BUTTON_A, B: C.BUTTON_B, SELECT: C.BUTTON_SELECT, START: C.BUTTON_START,
  UP: C.BUTTON_UP, DOWN: C.BUTTON_DOWN, LEFT: C.BUTTON_LEFT, RIGHT: C.BUTTON_RIGHT };
let frameNo = 0;
let watch = [], last = [];
function doWatch() {
  for (let k = 0; k < watch.length; k++) {
    const v = nes.cpu.mem[watch[k]];
    if (v !== last[k]) { console.log('f' + frameNo + ' $' + watch[k].toString(16) + '=' + v.toString(16)); last[k] = v; }
  }
}
const states = {};
function shot(name) {
  const png = new PNG({ width: 256, height: 240 });
  for (let i = 0; i < 256 * 240; i++) {
    const c = fb[i];
    png.data[i * 4] = c & 0xff; png.data[i * 4 + 1] = (c >> 8) & 0xff;
    png.data[i * 4 + 2] = (c >> 16) & 0xff; png.data[i * 4 + 3] = 255;
  }
  fs.writeFileSync(path.join(outDir, name + '.png'), PNG.sync.write(png));
}
function ram(name) {
  const b = Buffer.alloc(0x800);
  for (let i = 0; i < 0x800; i++) b[i] = nes.cpu.mem[i];
  fs.writeFileSync(path.join(outDir, name + '.ram'), b);
}
const lines = fs.readFileSync(scriptPath, 'utf8').split('\n');
for (let raw of lines) {
  const line = raw.replace(/#.*/, '').trim();
  if (!line) continue;
  const [cmd, ...args] = line.split(/\s+/);
  if (cmd === 'shot') { shot(args[0]); continue; }
  if (cmd === 'ram') { ram(args[0]); continue; }
  if (cmd === 'wram') { const b = Buffer.alloc(0x2000); for (let i = 0; i < 0x2000; i++) b[i] = nes.cpu.mem[0x6000 + i]; fs.writeFileSync(path.join(outDir, args[0] + '.wram'), b); continue; }
  if (cmd === 'save') { states[args[0]] = JSON.stringify(nes.toJSON()); continue; }
  if (cmd === 'load') { nes.fromJSON(JSON.parse(states[args[0]])); nes.cpu.onOp = onOp; nes.cpu.onWrite = onWriteFn; continue; }
  if (cmd === 'watch') { watch = args.map(a => parseInt(a, 16)); last = watch.map(() => -1); continue; }
  if (cmd === 'vram') { const b = Buffer.alloc(0x4000); for (let i = 0; i < 0x4000; i++) b[i] = nes.ppu.vramMem[nes.ppu.vramMirrorTable[i]]; fs.writeFileSync(path.join(outDir, args[0] + '.vram'), b); continue; }
  if (cmd === 'trap') { trapAddr = parseInt(args[0], 16); trapVal = args[1] === 'nz' ? -2 : (args[1] ? parseInt(args[1], 16) : -1); trapped = false; continue; }
  if (cmd === 'until') { // until ADDR VAL [max] [buttons...]
    const a = parseInt(args[0], 16), v = parseInt(args[1], 16), mx = parseInt(args[2] || '3000', 10);
    for (const b of Object.values(BTN)) nes.buttonUp(1, b);
    for (const bn of args.slice(3)) nes.buttonDown(1, BTN[bn]);
    let k = 0;
    while (nes.cpu.mem[a] !== v && k < mx) { try { nes.frame(); } catch (e) { dumpRing(0, 0); fs.writeSync(2, JSON.stringify(["mmc1 area", nes.mmap.prgSwitchingArea, "size", nes.mmap.prgSwitchingSize, "c000bank", bankAtC000, "8000bank", bankAt8000, "sp", nes.cpu.REG_SP.toString(16), "I", nes.cpu.F_INTERRUPT, "irqFlags", nes.cpu.irqFlags, "nmi", nes.cpu.needNmi, nes.cpu.prevNeedNmi, nes.cpu.forcedNmi]) + "\n"); throw e; } frameNo++; k++; if (watch.length) doWatch(); }
    if (k >= mx) console.log('until timeout', args.join(' '));
    continue;
  }
  if (cmd === 'logw') { logw = new Set(args.map(x => parseInt(x, 16))); logwN = 0; continue; }
  if (cmd === 'savefile') { fs.writeFileSync(args[0], JSON.stringify(nes.toJSON())); continue; }
  if (cmd === 'loadfile') { // load a state (possibly from another build) and remap PRG from this ROM
    nes.fromJSON(JSON.parse(fs.readFileSync(args[0], 'utf8')));
    { const m = nes.ppu.currentMirroring; nes.ppu.currentMirroring = -1; nes.ppu.setMirroring(m); } // rebuild the mirror table
    mm.loadRomBank(nes.cpu.mem[0x769] & 15, 0x8000); mm.loadRomBank(nBanks - 1, 0xc000);
    nes.cpu.onOp = onOp; nes.cpu.onWrite = onWriteFn;
    continue;
  }
  if (cmd === 'chrlog') { console.log('chr', [...chrUsed.keys()].sort((a, b) => a - b).join(' ')); chrUsed.clear(); continue; }
  if (cmd === 'ppu') { console.log('mirroring', nes.ppu.currentMirroring, 'mapper', nes.mmap.mirroring); continue; }
  if (cmd === 'ringdump') { dumpRing(0, 0); continue; }
  if (cmd === 'cdl') { cdlOn = args[0] === 'on'; continue; }
  if (cmd === 'copy') { nes.cpu.mem[parseInt(args[1], 16)] = nes.cpu.mem[parseInt(args[0], 16)]; continue; } // copy SRC DST
  if (cmd === 'poke') { nes.cpu.mem[parseInt(args[0], 16)] = parseInt(args[1], 16); continue; }
  if (cmd === 'peek') { console.log(args.map(a => a + '=' + nes.cpu.mem[parseInt(a, 16)].toString(16).padStart(2, '0')).join(' ')); continue; }
  const n = parseInt(cmd, 10);
  for (const b of Object.values(BTN)) nes.buttonUp(1, b);
  for (const a of args) nes.buttonDown(1, BTN[a]);
  for (let i = 0; i < n; i++) { try { nes.frame(); } catch (e) { dumpRing(0, 0); fs.writeSync(2, JSON.stringify(["mmc1 area", nes.mmap.prgSwitchingArea, "size", nes.mmap.prgSwitchingSize, "c000bank", bankAtC000, "8000bank", bankAt8000, "sp", nes.cpu.REG_SP.toString(16), "I", nes.cpu.F_INTERRUPT, "irqFlags", nes.cpu.irqFlags, "nmi", nes.cpu.needNmi, nes.cpu.prevNeedNmi, nes.cpu.forcedNmi]) + "\n"); throw e; } frameNo++; if (watch.length) doWatch(); }
}
for (const b of Object.values(BTN)) nes.buttonUp(1, b);
console.log('frames', frameNo);
if (process.env.WMAP) {
  const prev = fs.existsSync(process.env.WMAP) ? fs.readFileSync(process.env.WMAP) : null;
  if (prev) for (let i = 0; i < wmap.length; i++) wmap[i] |= prev[i];
  fs.writeFileSync(process.env.WMAP, wmap);
}
if (process.env.CDL) {
  const prev = fs.existsSync(process.env.CDL) ? fs.readFileSync(process.env.CDL) : null;
  if (prev && prev.length === cdl.length) for (let i = 0; i < cdl.length; i++) cdl[i] |= prev[i];
  fs.writeFileSync(process.env.CDL, cdl);
}
