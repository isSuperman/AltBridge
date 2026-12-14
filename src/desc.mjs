// desc.mjs — 描述文本处理
//
// 调研结论（SideStore/SideStore PR #897、altstoreio/AltStore 源码）：
//   SideStore ≥ 0.6.0  → 用 MarkdownKit 解析标题/列表/粗体/斜体/链接/代码
//   AltStore Classic   → 纯文本（只把裸 URL 变可点）
//   gnoix 等第三方    → 纯文本
// 所以默认保留 Markdown 原文，只做「不改变内容」的清理。

/**
 * 默认：保留 Markdown 原文，仅做安全的归一化。
 * - \r\n → \n（AltStore 不做归一化，CRLF 会显示成多余空行）
 * - 去掉 HTML 注释（无意义噪音，所有客户端都不渲染）
 * - 去掉行尾空白，压缩 3+ 连续空行
 */
function normalizeMarkdown(body) {
  if (!body) return '';
  return String(body)
    .replace(/\r\n?/g, '\n')
    .replace(/<!--[\s\S]*?-->/g, '')
    .replace(/[ \t]+$/gm, '')
    .replace(/\n{3,}/g, '\n\n')
    .trim();
}

/**
 * 可选：给不解析 Markdown 的客户端（gnoix / AltStore）用的纯文本版。
 * 由 ?plain=1 触发，不改变默认行为。
 */
function toPlainText(body, { maxLen = 2000 } = {}) {
  if (!body) return '';
  let s = normalizeMarkdown(body);

  s = s.replace(/^```[^\n]*\n([\s\S]*?)^```\s*$/gm, (_, code) => code.trim());
  s = s.replace(/<img[^>]*?alt="([^"]*)"[^>]*>/gi, '$1').replace(/<[^>]+>/g, '');
  s = s.replace(/!\[([^\]]*)\]\([^)]*\)/g, '$1');
  s = s.replace(/\[([^\]]+)\]\(([^)\s]+)[^)]*\)/g, (_, t, u) => (t.trim() === u ? u : `${t} (${u})`));
  // 标题：去掉 # 但保留单独成行
  s = s.replace(/^[ \t]{0,3}#{1,6}[ \t]+(.+?)[ \t]*#*$/gm, (_, t) => `\n${t.trim()}\n`);
  s = s.replace(/^[ \t]{0,3}([-*_])(?:[ \t]*\1){2,}[ \t]*$/gm, '');
  s = s.replace(/^[ \t]{0,3}>[ \t]?/gm, '');
  s = s.replace(/^([ \t]*)[*+-][ \t]+/gm, (m, i) => `${i}• `);
  s = s.replace(/`{1,3}([^`]+)`{1,3}/g, '$1');
  s = s.replace(/(\*\*|__)(?=\S)(.+?)(?<=\S)\1/g, '$2');
  s = s.replace(/\*(?=\S)([^*\n]+?)(?<=\S)\*/g, '$1');
  s = s.replace(/(^|[^A-Za-z0-9])_(?=\S)([^_\n]+?)(?<=\S)_(?![A-Za-z0-9])/gm, '$1$2');

  s = s.replace(/[ \t]+$/gm, '').replace(/\n{3,}/g, '\n\n').trim();

  if (s.length > maxLen) {
    const cut = s.slice(0, maxLen);
    const at = cut.lastIndexOf('\n');
    s = (at > maxLen * 0.6 ? cut.slice(0, at) : cut).trimEnd() + '\n…';
  }
  return s;
}

/**
 * 副标题：从完整描述里提炼一句话。
 * 客户端会把 subtitle 和 localizedDescription 都显示出来，
 * 如果两处填同一段话，用户就会看到「两遍应用简介」。
 *
 * 规则：取第一句（。！？.!? 或换行），去掉 Markdown 标记，超长截断。
 */
function toSubtitle(body, fallback = '', { maxLen = 60 } = {}) {
  let s = toPlainText(normalizeMarkdown(String(body || '')));
  // 只取第一段
  s = s.split(/\n\s*\n/)[0] || '';
  // 再取第一句
  const m = s.match(/^[\s\S]*?[。！？!?](?![^（(]*[)）])/);
  if (m) s = m[0];
  s = s.replace(/\s+/g, ' ').trim().replace(/[。．]$/, '');
  if (!s) return String(fallback || '').trim() || '来自 GitHub Release';
  if (s.length > maxLen) {
    const cut = s.slice(0, maxLen);
    // 尽量在空格处断开，不要切断英文单词；中文没有空格就直接截
    const sp = cut.lastIndexOf(' ');
    const at = sp > maxLen * 0.6 ? cut.slice(0, sp) : cut;
    s = at.trimEnd().replace(/[,，、;；:：\-]+$/, '') + '…';
  }
  return s;
}

export { normalizeMarkdown, toPlainText, toSubtitle };

