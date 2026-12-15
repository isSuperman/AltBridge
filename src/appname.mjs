// src/appname.mjs — 决定显示用哪个名字
//
// 名字的来源：Release 里 IPA 的 CFBundleDisplayName → CFBundleName
// （仓库名只是兜底）。两者常常不一样：仓库叫 helix，IPA 里叫 Helix；
// 仓库叫 LiveContainer-Ultimate，IPA 里叫 LiveContainer。
//
// 但 IPA 里的名字有时会带构建后缀（Onsite / Test / Debug / Beta…），
// 这种直接显示很难看。这里把可识别的后缀剥掉；剥完为空就用原样。

// 常见的是「空格 / 连字符 / 下划线」分隔的构建后缀
const SUFFIX_RE = /(?:[\s\-_.()（）]+(?:onsite|on-?site|test|testing|debug|dev|develop(?:ment)?|beta|alpha|rc|internal|staging|preview|pre|canary|nightly|daily|local|demo|sample|sandbox|qa|uat|sdk))\s*$/i;

/**
 * 把 IPA 里的显示名清理成「能当 App 名用」的样子。
 * 例： "Onsite" → "Onsite"、"Foo Onsite" → "Foo"、"Bar-Test" → "Bar"
 * 清完为空（比如名字本身就是 "Test"）→ 原样返回。
 */
export function cleanAppName(raw) {
  let s = String(raw || '').trim();
  if (!s) return '';
  let prev;
  do {
    prev = s;
    s = s.replace(SUFFIX_RE, '').trim();
  } while (s !== prev); // 连续多个后缀时一次剥一层（Foo Test Beta → Foo）
  // 剥完没东西了：说明原名就是个「Test」之类的，还是用回原名
  return s || String(raw).trim();
}

/**
 * 决定最终显示名：
 *   IPA 名（清理后）→ 仓库名 → repo 的末段
 */
export function pickAppName(ipaName, repoName, repo) {
  const cleaned = cleanAppName(ipaName);
  if (cleaned) return cleaned;
  if (repoName && String(repoName).trim()) return String(repoName).trim();
  return String(repo || '').split('/')[1] || '';
}
