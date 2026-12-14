// watch.mjs — WATCH 列表的读写（三种粒度，越靠前优先级越高）
//
// 1) KV 键 `config:watch`    —— 运行时覆盖，改完立刻生效，无需重新部署
// 2) 环境变量 WATCH          —— 部署时绑定
// 3) 默认值                  —— 都没有时用的示例
//
// 另外支持「单仓库黑名单」KV 键 `config:exclude`，
// 这样即使 WATCH 里有它，也照样不出现。

const DEFAULT_WATCH = '';
const CACHE_KEY = 'config:watch';
const EXCLUDE_KEY = 'config:exclude';
// 外部源：直接引用别人已经做好的 apps.json，不做任何解析，原样合并
const FEEDS_KEY = 'config:feeds';
// GitHub 镜像加速前缀，如 https://ghproxy.net/ （空 = 不使用镜像）
const PROXY_KEY = 'config:proxy';

async function getWatch(env) {
  if (env.CACHE) {
    try {
      const v = await env.CACHE.get(CACHE_KEY);
      if (v !== null) return v.split(',').map((s) => s.trim()).filter(Boolean);
    } catch {}
  }
  const raw = (env.WATCH || DEFAULT_WATCH || '').trim();
  return raw ? raw.split(',').map((s) => s.trim()).filter(Boolean) : [];
}

async function getExclude(env) {
  if (!env.CACHE) return [];
  try {
    const v = await env.CACHE.get(EXCLUDE_KEY);
    return v ? v.split(',').map((s) => s.trim()).filter(Boolean) : [];
  } catch {
    return [];
  }
}

async function getFeeds(env) {
  if (!env.CACHE) return [];
  try {
    const v = await env.CACHE.get(FEEDS_KEY);
    if (!v) return [];
    const arr = JSON.parse(v);
    return Array.isArray(arr) ? arr.filter((u) => typeof u === 'string' && u) : [];
  } catch {
    return [];
  }
}

async function setFeeds(env, list) {
  if (!env.CACHE) throw new Error('没有绑定 KV，无法运行时修改');
  const clean = [...new Set((list || []).map((s) => String(s).trim()).filter(Boolean))];
  await env.CACHE.put(FEEDS_KEY, JSON.stringify(clean));
}

async function getProxy(env) {
  if (!env.CACHE) return '';
  try {
    const v = await env.CACHE.get(PROXY_KEY);
    if (v !== null) return String(v).trim();
  } catch {}
  // 回退到环境变量 PROXY（Worker 绑定名与 Node 版保持一致）
  return String(env.PROXY || env.GH_MIRROR || '').trim();
}

async function setProxy(env, prefix) {
  if (!env.CACHE) throw new Error('没有绑定 KV，无法运行时修改');
  await env.CACHE.put(PROXY_KEY, String(prefix || '').trim());
}

async function setWatch(env, list) {
  if (!env.CACHE) throw new Error('没有绑定 KV，无法运行时修改');
  await env.CACHE.put(CACHE_KEY, list.join(','));
}
async function setExclude(env, list) {
  if (!env.CACHE) throw new Error('没有绑定 KV，无法运行时修改');
  await env.CACHE.put(EXCLUDE_KEY, list.join(','));
}

export { getWatch, getExclude, setWatch, setExclude, getFeeds, setFeeds, getProxy, setProxy };
