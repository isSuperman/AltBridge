// server/node-server.mjs — 把 Cloudflare Worker 跑在 Node 上
//
// Worker 的入口签名是 export default { fetch(request, env, ctx) }，
// 这里用 Node 内置 http 构造出等价的 Request/Response：
//   - 请求体流式透传
//   - 响应支持流式、重定向、自定义头
//   - ctx.waitUntil 用计数跟踪，进程退出前会等缓存写完
//
// 环境变量只保留启动必需的，其余配置项一律在管理页（/admin）里改：
//   PORT            监听端口，默认 8080
//   ADMIN_KEY       管理页密钥；不设置则自动生成、打印并存入 DATA_DIR/admin.key
//   GH_TOKEN        GitHub token，避免每小时 60 次的匿名限额（强烈建议配）
//   DATA_DIR        数据目录，默认 ./data（配置 + 缓存都在这里）
//   CACHE_DIR       缓存目录，默认 <DATA_DIR>/cache
//
// 源名称、仓库列表、外部源、镜像、刷新间隔、预发布开关 → 全部在管理页设置

import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { createFileKV } from './kv.mjs';
import worker from './worker-entry.mjs';

const PORT = Number(process.env.PORT) || 8080;
const DATA_DIR = path.resolve(process.env.DATA_DIR || './data');
const CACHE_DIR = path.resolve(process.env.CACHE_DIR || path.join(DATA_DIR, 'cache'));

fs.mkdirSync(DATA_DIR, { recursive: true });

// ---------- 管理密钥：没配就生成一个，存盘保证重启后不变 ----------
function resolveAdminKey() {
  if (process.env.ADMIN_KEY) return process.env.ADMIN_KEY.trim();
  const f = path.join(DATA_DIR, 'admin.key');
  try {
    const k = fs.readFileSync(f, 'utf8').trim();
    if (k) return k;
  } catch {}
  const k = crypto.randomBytes(12).toString('hex');
  fs.writeFileSync(f, k + '\n', { mode: 0o600 });
  return k;
}

const ADMIN_KEY = resolveAdminKey();
const CACHE = createFileKV(CACHE_DIR);

// 只保留「启动时必须知道」的两项，其余配置全在管理页里改（存在 /data 下）
// GH_TOKEN 作为初始值：管理页没设时用它，设了就优先用管理页的
const env = {
  ADMIN_KEY,
  GH_TOKEN: process.env.GH_TOKEN || '',
  CACHE,
  // 运行环境标记：Node/Docker 版没有 Cloudflare 的 50 子请求上限，
  // worker.js 据此启用「不限预算 + 并发构建」，不再出现 deferred / PARTIAL
  SELF_HOSTED: true,
};

// ---------- 后台任务（对应 ctx.waitUntil） ----------
const pending = new Set();
let shuttingDown = false;

const ctx = {
  waitUntil(p) {
    const t = Promise.resolve(p).catch((e) => console.error('[waitUntil]', e?.message || e));
    pending.add(t);
    t.finally(() => pending.delete(t));
  },
  passThroughOnException() {},
};

// ---------- Node req → Web Request ----------
function toWebRequest(req, host) {
  const url = `http://${host}${req.url}`;
  const headers = new Headers();
  for (const [k, v] of Object.entries(req.headers)) {
    if (Array.isArray(v)) v.forEach((x) => headers.append(k, x));
    else if (v !== undefined) headers.set(k, v);
  }
  const hasBody = !['GET', 'HEAD'].includes(req.method);
  let body;
  if (hasBody) {
    // 流式透传：不把上传内容整个读进内存
    body = new ReadableStream({
      start(controller) {
        req.on('data', (c) => controller.enqueue(new Uint8Array(c)));
        req.on('end', () => controller.close());
        req.on('error', (e) => controller.error(e));
      },
    });
  }
  return new Request(url, { method: req.method, headers, body, duplex: 'half' });
}

// ---------- Web Response → Node res ----------
async function sendWebResponse(webRes, res) {
  const headers = {};
  webRes.headers.forEach((v, k) => {
    headers[k] = v;
  });
  res.writeHead(webRes.status, headers);

  if (!webRes.body) {
    res.end();
    return;
  }
  const reader = webRes.body.getReader();
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      // 背压：写不进去就等 drain
      if (!res.write(Buffer.from(value))) {
        await new Promise((r) => res.once('drain', r));
      }
    }
  } catch (e) {
    console.error('[stream]', e?.message || e);
  } finally {
    res.end();
  }
}

// ---------- 启动时记录代理与来源，便于排错 ----------
const server = http.createServer(async (req, res) => {
  const host = req.headers.host || `127.0.0.1:${PORT}`;
  try {
    const request = toWebRequest(req, host);
    const webRes = await worker.fetch(request, env, ctx);
    await sendWebResponse(webRes, res);
  } catch (e) {
    console.error('[error]', e?.stack || e);
    if (!res.headersSent) {
      res.writeHead(500, { 'content-type': 'application/json; charset=utf-8' });
      res.end(JSON.stringify({ error: String(e?.message || e) }, null, 2));
    } else {
      res.end();
    }
  }
});

// 长连接（读 IPA、拉外部源）可能很慢，别被默认超时掐断
server.requestTimeout = 0;
server.headersTimeout = 60_000;

server.listen(PORT, '0.0.0.0', () => {

  console.log(`AltBridge 已启动`);
  console.log(`  地址     http://0.0.0.0:${PORT}/`);
  console.log(`  管理页   http://<你的IP>:${PORT}/admin   （密钥见下）`);
  console.log(`  管理密钥 ${ADMIN_KEY}`);
  console.log(`  数据     ${DATA_DIR}`);
  console.log(`  缓存     ${CACHE_DIR}`);
  if (!process.env.ADMIN_KEY) {
    console.log(`  提示     未设置 ADMIN_KEY，已自动生成并保存，重启后不变`);
  }
  if (!process.env.GH_TOKEN) {
    console.log(`  提示     未设 GH_TOKEN，受 GitHub 每小时 60 次限额 —— 可稍后在管理页填写`);
  }
});

// ---------- 优雅退出：等后台缓存写完 ----------
for (const sig of ['SIGTERM', 'SIGINT']) {
  process.on(sig, async () => {
    if (shuttingDown) process.exit(1);
    shuttingDown = true;
    console.log(`\n收到 ${sig}，等待 ${pending.size} 个后台任务...`);
    server.close();
    await Promise.allSettled([...pending]);
    process.exit(0);
  });
}
