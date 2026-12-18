// Workers 里没有文件系统。bplist-parser 只有 parseFile(fileName) 会用到 fs，
// 我们只用 parseBuffer(buf)，所以这里给一个会明确报错的空实现即可。
//
// 另外 src/backup.mjs 会检查 fs.mkdirSync / fs.readdirSync 是否存在
// （isAvailable 用它判断「这个环境有没有磁盘」）——这里故意不导出这两个函数，
// 于是 Worker 里 isAvailable() === false，备份逻辑直接跳过。
function unavailable() {
  throw new Error('fs is not available in Cloudflare Workers; use parseBuffer');
}

export default {
  readFile: unavailable,
  readFileSync: unavailable,
};

export function readFile() { unavailable(); }
export function readFileSync() { unavailable(); }
export function existsSync() { unavailable(); }
export function mkdirSync() { unavailable(); }
export function readdirSync() { unavailable(); }
export function statSync() { unavailable(); }
export function writeFileSync() { unavailable(); }
export function unlinkSync() { unavailable(); }
export function renameSync() { unavailable(); }
export function createWriteStream() { unavailable(); }
