// 合成测试字体（与 f_ui/src/FontFixtures_test.cj 的 makeUiFont 同构）：
// 6 个字形（空白、方框 A/B/占位、方框 中/文），映射空格、数字、ASCII 常用字母、中/文/你/好。
class BW {
  constructor() { this.buf = []; }
  u8(v) { this.buf.push(v & 0xff); }
  u16(v) { this.u8((v >> 8) & 0xff); this.u8(v & 0xff); }
  i16(v) { this.u16(v < 0 ? v + 65536 : v); }
  u32(v) { this.u16((v >>> 16) & 0xffff); this.u16(v & 0xffff); }
  bytes(arr) { for (const b of arr) this.buf.push(b); }
  toArray() { return Uint8Array.from(this.buf); }
  size() { return this.buf.length; }
}

function simpleGlyph(x0, y0, x1, y1) {
  if (x1 <= x0 || y1 <= y0) return new Uint8Array();
  const w = new BW();
  w.i16(1); w.i16(x0); w.i16(y0); w.i16(x1); w.i16(y1);
  w.u16(3); w.u16(0);
  w.u8(1); w.u8(1); w.u8(1); w.u8(1);
  const xs = [x0, x1, x1, x0];
  const ys = [y0, y0, y1, y1];
  let px = 0;
  for (let i = 0; i < 4; i++) { w.i16(xs[i] - px); px = xs[i]; }
  let py = 0;
  for (let i = 0; i < 4; i++) { w.i16(ys[i] - py); py = ys[i]; }
  return w.toArray();
}

export function makeUiFont() {
  const glyphs = [
    new Uint8Array(),
    simpleGlyph(0, 0, 500, 700),
    simpleGlyph(0, 0, 500, 700),
    new Uint8Array(),
    simpleGlyph(0, 0, 900, 900),
    simpleGlyph(0, 0, 900, 900),
  ];
  const advances = [600, 500, 500, 250, 1000, 1000];
  const glyphBytes = [];
  const offsets = [];
  for (const g of glyphs) {
    offsets.push(glyphBytes.length);
    for (const b of g) glyphBytes.push(b);
  }
  offsets.push(glyphBytes.length);
  const head = new BW();
  head.u32(0x00010000); head.u32(0); head.u32(0); head.u32(0x5F0F3CF5);
  head.u16(0); head.u16(1000);
  head.u32(0); head.u32(0); head.u32(0); head.u32(0);
  head.i16(0); head.i16(0); head.i16(1000); head.i16(1000);
  head.u16(0); head.u16(8); head.i16(2); head.i16(1); head.i16(0);
  const hhea = new BW();
  hhea.u32(0x00010000); hhea.i16(800); hhea.i16(-200); hhea.i16(0); hhea.u16(1000);
  hhea.i16(0); hhea.i16(0); hhea.i16(1000); hhea.i16(1); hhea.i16(0); hhea.i16(0);
  hhea.u16(0); hhea.u16(0); hhea.u16(0); hhea.u16(0); hhea.i16(0); hhea.u16(6);
  const maxp = new BW();
  maxp.u32(0x00010000); maxp.u16(6);
  for (let i = 0; i < 26; i++) maxp.u8(0);
  const hmtx = new BW();
  for (const a of advances) { hmtx.u16(a); hmtx.i16(0); }
  const loca = new BW();
  for (const o of offsets) loca.u32(o);
  const cmap = new BW();
  cmap.u16(0); cmap.u16(1); cmap.u16(3); cmap.u16(1); cmap.u32(12);
  const pairs = [[0x20, 3]];
  for (let d = 0; d <= 9; d++) pairs.push([0x30 + d, 1]);
  pairs.push([0x41, 1], [0x42, 2], [0x43, 1], [0x4E2D, 4], [0x4F60, 4], [0x597D, 5],
    [0x61, 1], [0x6587, 5], [0x6E, 1], [0x6F, 1], [0x74, 1], [0x75, 1]);
  const segCount = pairs.length + 1;
  const subLen = 16 + segCount * 8;
  cmap.u16(4); cmap.u16(subLen); cmap.u16(0); cmap.u16(segCount * 2);
  cmap.u16(0); cmap.u16(0); cmap.u16(0);
  for (const p of pairs) cmap.u16(p[0]);
  cmap.u16(0xFFFF);
  cmap.u16(0);
  for (const p of pairs) cmap.u16(p[0]);
  cmap.u16(0xFFFF);
  for (const p of pairs) cmap.i16(p[1] - p[0]);
  cmap.i16(1);
  for (let i = 0; i < segCount; i++) cmap.u16(0);
  const tables = ["head", "hhea", "maxp", "hmtx", "loca", "glyf", "cmap"];
  const datas = [head.toArray(), hhea.toArray(), maxp.toArray(), hmtx.toArray(), loca.toArray(),
    Uint8Array.from(glyphBytes), cmap.toArray()];
  const n = tables.length;
  const headerSize = 12 + n * 16;
  const offs = [];
  const lens = [];
  let cursor = headerSize;
  for (let i = 0; i < n; i++) {
    cursor = Math.floor((cursor + 3) / 4) * 4;
    offs.push(cursor);
    lens.push(datas[i].length);
    cursor += datas[i].length;
  }
  const out = new BW();
  out.u32(0x00010000); out.u16(n); out.u16(0); out.u16(0); out.u16(0);
  for (let i = 0; i < n; i++) {
    for (let k = 0; k < 4; k++) out.u8(tables[i].charCodeAt(k));
    out.u32(0); out.u32(offs[i]); out.u32(lens[i]);
  }
  for (let i = 0; i < n; i++) {
    while (out.size() < offs[i]) out.u8(0);
    out.bytes(datas[i]);
  }
  return out.toArray();
}
