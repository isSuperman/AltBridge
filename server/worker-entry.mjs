// server/worker-entry.mjs — 让一份 worker.js 同时能在 Cloudflare 和 Node 下跑
//
// 打包后这里直接 re-export 同一个默认对象，
// 所以 Cloudflare 侧行为完全不变，Node 侧由 node-server.mjs 调用同一个 fetch。

import worker from '../worker.js';

export default worker;
