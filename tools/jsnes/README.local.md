Local copy of jsnes 3.1.0 (Apache-2.0, https://github.com/bfirsh/jsnes) `src/`, with two hooks for testing:
- cpu.js: `this.onOp(pc)` before each opcode fetch (code/data log, traces)
- cpu.js: `this.onWrite(addr, value)` on every CPU write (RAM-usage map, write logs)
