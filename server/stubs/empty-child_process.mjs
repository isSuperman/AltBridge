// Cloudflare Worker 里没有 child_process（没有子进程）。
// 图标合成（rsvg-convert）只在 Docker/Node 版做，Worker 版会走到这里 → 直接失败，
// resolveIcon 会回退到头像。
export function execFile() { throw new Error('child_process is not available in Cloudflare Workers'); }
export function spawn() { throw new Error('child_process is not available in Cloudflare Workers'); }
export default { execFile, spawn };
