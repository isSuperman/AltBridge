// Workers 里没有文件系统。bplist-parser 只有 parseFile(fileName) 会用到 fs，
// 我们只用 parseBuffer(buf)，所以这里给一个会明确报错的空实现即可。
export default {
  readFile() {
    throw new Error('fs is not available in Cloudflare Workers; use parseBuffer');
  },
  readFileSync() {
    throw new Error('fs is not available in Cloudflare Workers; use parseBuffer');
  },
};

export function readFile() {
  throw new Error('fs is not available in Cloudflare Workers; use parseBuffer');
}

export function readFileSync() {
  throw new Error('fs is not available in Cloudflare Workers; use parseBuffer');
}
