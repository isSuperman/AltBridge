// src/feeds.mjs — 合并外部源（别人已经做好的 apps.json）
//
// 用户给一个链接（如 raw.githubusercontent.com/xxx/altsource.json），
// 我们直接把它当源读出来，把里面的 apps 原样并进主源。
//
// 为什么不做「解析」：
//   这些源本来就是标准 AltStore 格式，字段和我们输出的一致，
//   重新构建一遍既费 CPU、费子请求，还可能因为上游写法差异丢信息。
//   原样合并最省、最稳。

import { fetchGithub } from './proxy.mjs';

const UA = { 'user-agent': 'gh-source/1.0' };
const TTL = 600;          // 外部源整体缓存 10 分钟
const MAX_BYTES = 2 * 1024 * 1024;  // 单个源上限 2MB，防止拉爆

/** 拉一个外部源，返回 { apps, meta } 或 { error } */
export async function fetchFeed(url, cache, proxy = '') {
  const key = `feed:${url}`;
  if (cache) {
    try {
      const hit = await cache.get(key);
      if (hit) {
        try {
          const parsed = JSON.parse(hit);
          parsed.cached = true;   // 命中缓存不占子请求预算
          return parsed;
        } catch {}
      }
    } catch {}
  }

  let out;
  try {
    // 外部源大多在 raw.githubusercontent.com，走镜像能明显加速
    const r = await fetchGithub(url, { headers: UA, redirect: 'follow' }, proxy);
    if (!r.ok) throw new Error(`HTTP ${r.status}`);
    const text = await r.text();
    if (text.length > MAX_BYTES) throw new Error('源太大（超过 2MB）');
    const j = JSON.parse(text);
    if (!j || !Array.isArray(j.apps)) throw new Error('不是 AltStore 源格式（缺少 apps）');

    out = {
      apps: j.apps,
      meta: {
        url,
        name: j.name || '',
        subtitle: j.subtitle || '',
        iconURL: j.iconURL || '',
        identifier: j.identifier || '',
        count: j.apps.length,
      },
    };
  } catch (e) {
    out = { apps: [], error: String((e && e.message) || e), meta: { url } };
  }

  // 失败也缓存一小会，避免反复打坏链接
  if (cache) {
    try {
      await cache.put(key, JSON.stringify(out), { expirationTtl: out.error ? 120 : TTL });
    } catch {}
  }
  return out;
}

/**
 * 把多个外部源的 apps 合并进来。
 * 去重规则：bundleIdentifier 重复时保留先出现的，后面的跳过。
 */
export function mergeFeeds(localApps, feedResults) {
  const apps = [...localApps];
  const seen = new Set(apps.map((a) => a && a.bundleIdentifier).filter(Boolean));
  const errors = [];
  let added = 0;

  for (const res of feedResults) {
    if (!res) continue;
    if (res.error) {
      errors.push({ feed: res.meta && res.meta.url, error: res.error });
      continue;
    }
    for (const app of res.apps) {
      if (!app || !app.bundleIdentifier) continue;
      if (seen.has(app.bundleIdentifier)) continue;
      seen.add(app.bundleIdentifier);
      apps.push(app);
      added++;
    }
  }

  return { apps, added, errors };
}
