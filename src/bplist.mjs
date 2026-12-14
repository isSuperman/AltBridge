// src/bplist.mjs — 用 bplist-parser（纯 JS，无原生依赖）解析 XML / 二进制 plist

import { parseBuffer } from "bplist-parser";
import { Buf } from "./buffer.mjs";

// bplist-parser 内部直接调用全局 Buffer（toString('latin1')、readDoubleBE 等），
// Workers 里没有；这里在解析前补一个精简实现。
function ensureBuffer() {
  if (typeof globalThis.Buffer === "undefined") globalThis.Buffer = Buf;
}

// Workers 里没有 Buffer，统一成 Uint8Array
function toU8(data) {
  if (data instanceof Uint8Array) return data;
  if (data && data.buffer) return new Uint8Array(data.buffer, data.byteOffset, data.byteLength);
  return new Uint8Array(data);
}

async function parsePlist(data) {
  ensureBuffer();
  const buf = toU8(data);
  // bplist-parser 的 parseBuffer 同时支持 bplist00 与 <plist><dict> XML
  const out = await parseBuffer(Buf.from(buf));
  const d = Array.isArray(out) ? out[0] : out;
  const pick = ['CFBundleIdentifier', 'CFBundleShortVersionString', 'CFBundleVersion',
    'CFBundleDisplayName', 'CFBundleName', 'MinimumOSVersion', 'UIDeviceFamily'];
  const r = {};
  for (const k of pick) {
    if (!(k in d)) continue;
    let v = d[k];
    if (k === 'UIDeviceFamily') {
      if (v && typeof v === 'object' && !Array.isArray(v)) v = Object.values(v);
      v = Array.isArray(v) ? v.filter((x) => typeof x === 'number') : [1];
    }
    r[k] = typeof v === 'object' && !Array.isArray(v) ? String(v) : v;
  }
  return r;
}

export { parsePlist as default, parsePlist };
