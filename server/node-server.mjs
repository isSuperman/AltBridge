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
  // 本地磁盘路径：IPA 备份写在 DATA_DIR/ipa-backups/（见 src/backup.mjs）
  DATA_DIR,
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
  startPrefetch();
  startSweep();

  console.log(`AltBridge 已启动`);
  console.log(`  地址     http://0.0.0.0:${PORT}/`);
  console.log(`  管理页   http://<你的IP>:${PORT}/admin   （密钥见下）`);
  console.log(`  管理密钥 ${ADMIN_KEY}`);
  console.log(`  预热     缓存过期后自动重建（每 ${PREFETCH_CHECK_MS / 1000} 秒检查一次）`);
  console.log(`  数据     ${DATA_DIR}`);
  console.log(`  缓存     ${CACHE_DIR}`);
  if (!process.env.ADMIN_KEY) {
    console.log(`  提示     未设置 ADMIN_KEY，已自动生成并保存，重启后不变`);
  }
  if (!process.env.GH_TOKEN) {
    console.log(`  提示     未设 GH_TOKEN，受 GitHub 每小时 60 次限额 —— 可稍后在管理页填写`);
  }
});

// ---------- 后台定时预热主源 ----------
//
// 主源缓存 TTL 到期后，如果没人访问，缓存就一直是旧的；
// 第一个来访的客户端要么等重建（慢），要么拿到 STALE 的旧数据。
// 这里在后台按 TTL 的节奏主动刷一遍，让缓存始终是热的。
//
// 只预热**主源**（客户端实际会请求的那个），不预热单仓库预览。
// 注意：这只在 Node/Docker 版有效（Cloudflare 的 Worker 没有常驻进程）。
// 检查间隔：每 30 秒看一下缓存是不是该刷了（真正的刷新节奏由管理页的 TTL 决定）
const PREFETCH_CHECK_MS = 30 * 1000;
// 提前量：缓存还剩不到这么多秒就刷，避免刚好卡在过期那一瞬间
const PREFETCH_LEAD_SECONDS = 30;

let prefetchTimer = null;
let prefetching = false;

// 从 KV 里读主源的过期时间，判断要不要预热
async function mainCacheNeedsRefresh() {
  // 和 worker.js 里的读取侧保持一致：key = src:main:<预发布标志>
  let pre = '';
  try {
    const v = await CACHE.get('config:prerelease');
    if (v !== null) pre = v === '1' ? '1' : '';
  } catch {}
  const key = `src:main:${pre}`;
  // 没有 isExpired（比如 Cloudflare KV）就跳过
  if (typeof CACHE.isExpired !== 'function') return { need: true, key };
  try {
    const expired = CACHE.isExpired(key);
    // 文件不存在也当成需要（首次启动）
    const raw = await CACHE.get(key, null, { allowExpired: true });
    return { need: expired || !raw, key, expired, has: !!raw };
  } catch {
    return { need: true, key };
  }
}

async function prefetchMain() {
  if (prefetching) return;
  prefetching = true;
  const t0 = Date.now();
  try {
    const check = await mainCacheNeedsRefresh();
    if (!check.need) return; // 缓存还新鲜，什么都不做
    // 用 /refresh：它会绕过缓存直接重建并写回（走 / 的话只会拿到 STALE）
    const req = new Request(`http://127.0.0.1:${PORT}/refresh`, { headers: { 'user-agent': 'altbridge-prefetch' } });
    const res = await worker.fetch(req, env, ctx);
    const cacheState = res.headers.get('x-source-cache') || '';
    const bodyText = await res.text(); // 消费掉 body，避免泄漏
    console.log(`[预热] ${new Date().toISOString().slice(11, 19)} ${res.status} ${cacheState} ${Date.now() - t0}ms`);
    if (res.status >= 400) console.error('[预热] 错误内容:', bodyText.slice(0, 500));
  } catch (e) {
    console.error('[预热] 失败:', e?.message || e);
  } finally {
    prefetching = false;
  }
}

function startPrefetch() {
  if (prefetchTimer) return;
  // 启动后等一会儿再跑第一次，避免和刚启动的其他任务抢资源
  setTimeout(() => {
    prefetchMain();
    prefetchTimer = setInterval(prefetchMain, PREFETCH_CHECK_MS);
  }, 10 * 1000);
}

// 过期缓存清理：启动时跑一次，之后每小时一次。
// 只删「过期超过 1 天」的文件，不影响 stale-while-revalidate 读旧值。
const SWEEP_INTERVAL = 60 * 60 * 1000;
function startSweep() {
  const run = () => {
    try {
      const n = CACHE.sweep ? CACHE.sweep() : 0;
      if (n) console.log(`[清理] 删除了 ${n} 个过期缓存文件`);
    } catch (e) {
      console.error('[清理] 失败:', e?.message || e);
    }
  };
  setTimeout(run, 30 * 1000); // 启动后 30 秒先清一次
  setInterval(run, SWEEP_INTERVAL);
}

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
