'use strict';
/* The web host only accepts this local browser origin. Its check operation takes IDs, never an address. */
const http = require('node:http'),
  net = require('node:net'),
  os = require('node:os');
const fs = require('node:fs'),
  path = require('node:path'),
  { execFile } = require('node:child_process');
const Text = require('./i18n.js');
const Core = require('./core.js'),
  https = require('node:https');
const ip = '127.0.0.1',
  defaultPort = 47852;
const files = new Map([
  ['/', 'index.html'],
  ['/index.html', 'index.html'],
  ['/style.css', 'style.css'],
  ['/i18n.js', 'i18n.js'],
  ['/core.js', 'core.js'],
  ['/app.js', 'app.js'],
  ['/icons.js', 'icons.js'],
  ['/effects.js', 'effects.js'],
  ['/assets/switch.wav', 'assets/switch.wav'],
  ['/assets/confirm.wav', 'assets/confirm.wav'],
  ...Object.keys(Core.hardware).map((k) => ['/assets/' + k + '.png', 'assets/' + k + '.png']),
  ...['harbor', 'morning', 'aurora'].map((k) => ['/assets/' + k + '.jpg', 'assets/' + k + '.jpg']),
  ['/assets/netisle.svg', 'assets/netisle.svg'],
]);
const type = {
  html: 'text/html; charset=utf-8',
  css: 'text/css; charset=utf-8',
  js: 'text/javascript; charset=utf-8',
  jpg: 'image/jpeg',
  png: 'image/png',
  wav: 'audio/wav',
  svg: 'image/svg+xml',
};
const headers = {
  'Cache-Control': 'no-store',
  'X-Content-Type-Options': 'nosniff',
  'X-Frame-Options': 'DENY',
  'Referrer-Policy': 'no-referrer',
  'Permissions-Policy': 'camera=(), microphone=(), geolocation=(), payment=(), usb=()',
  'Cross-Origin-Opener-Policy': 'same-origin',
  'Cross-Origin-Resource-Policy': 'same-origin',
  'Content-Security-Policy':
    "default-src 'none'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data:; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'; object-src 'none'",
};
function check(d, s, signal) {
  return new Promise((resolve) => {
    if (signal.aborted) return resolve(null);
    const start = performance.now(),
      sock = new net.Socket();
    let finished = false;
    const done = (outcome) => {
      if (finished) return;
      finished = true;
      clearTimeout(timer);
      signal.removeEventListener('abort', abort);
      sock.destroy();
      resolve(
        outcome
          ? {
              device: d.id,
              service: s.id,
              route: Core.route(d),
              target: Core.target(d, s),
              date: Date.now(),
              outcome,
              ms: outcome === 'reachable' ? Math.max(1, Math.round(performance.now() - start)) : null,
            }
          : null,
      );
    };
    const timer = setTimeout(() => done('timeout'), 4000),
      abort = () => done(null);
    signal.addEventListener('abort', abort, { once: true });
    sock.once('error', (err) =>
      done(
        {
          ECONNREFUSED: 'refused',
          ENOTFOUND: 'dns',
          EAI_AGAIN: 'dns',
          ETIMEDOUT: 'timeout',
          EHOSTUNREACH: 'noRoute',
          ENETUNREACH: 'noRoute',
          ENETDOWN: 'noRoute',
          EACCES: 'denied',
          EPERM: 'denied',
        }[err.code] || 'failed',
      ),
    );
    sock.connect({ host: Core.address(d), port: Core.portOf(d, s) }, () => done('reachable'));
  });
}
function documentRead(d, s, signal) {
  return new Promise((resolve, reject) => {
    const url = Core.taskURL(d, s);
    if (!url) return reject(Error('缺少任务路径'));
    const req = https.get(url, { signal, headers: { Accept: 'application/json' }, agent: false }, (res) => {
      if (
        res.statusCode !== 200 ||
        res.headers['content-type']?.split(';')[0].trim().toLowerCase() !== 'application/json' ||
        Number(res.headers['content-length']) > 16384
      ) {
        res.destroy();
        reject(Error('来源或格式无效'));
        return;
      }
      const chunks = [];
      let count = 0;
      res.on('data', (chunk) => {
        count += chunk.length;
        if (count > 16384) {
          req.destroy();
          reject(Error('摘要过大'));
          return;
        }
        chunks.push(chunk);
      });
      res.on('error', reject);
      res.on('aborted', () => reject(Error('来源中断')));
      res.on('end', () => {
        try {
          resolve(Core.taskDoc(Buffer.concat(chunks).toString('utf8')));
        } catch (err) {
          reject(err);
        }
      });
    });
    req.on('error', reject);
  });
}
function localState() {
  const executable = [
    '/usr/local/bin/tailscale',
    '/opt/homebrew/bin/tailscale',
    '/Applications/Tailscale.app/Contents/MacOS/Tailscale',
    '/usr/bin/tailscale',
  ].find((p) => fs.existsSync(p));
  if (!executable) return Promise.resolve('unavailable');
  return new Promise((resolve) =>
    execFile(
      executable,
      ['status', '--json', '--peers=false'],
      { timeout: 4200, maxBuffer: 1024 * 1024 },
      (error, out) => {
        try {
          // Never persist or send CLI output, addresses, accounts, peer lists, or profile data.
          const { BackendState, Self } = JSON.parse(out);
          if (BackendState === 'Running') return resolve(Self?.Online === true ? 'ready' : 'running');
          if (['Stopped', 'NeedsLogin', 'NeedsMachineAuth', 'NoState'].includes(BackendState))
            return resolve('stopped');
        } catch {}
        resolve('unknown');
      },
    ),
  );
}
function repository(directory) {
  const file = path.join(directory, 'library.json');
  function requireDirectory() {
    const dir = fs.lstatSync(directory, { throwIfNoEntry: false });
    if (dir && !dir.isDirectory()) throw Error('读取清单失败，原文件已保护');
  }
  function get() {
    requireDirectory();
    const meta = fs.lstatSync(file, { throwIfNoEntry: false });
    if (!meta) return Core.empty();
    if (!meta.isFile()) throw Error('读取清单失败，原文件已保护');
    const fd = fs.openSync(file, fs.constants.O_RDONLY | (fs.constants.O_NOFOLLOW ?? 0));
    let state;
    try {
      if (!fs.fstatSync(fd).isFile()) throw Error('读取清单失败，原文件已保护');
      state = JSON.parse(fs.readFileSync(fd, 'utf8'));
    } finally {
      fs.closeSync(fd);
    }
    if (!Number.isSafeInteger(state.revision) || !Array.isArray(state.visits) || !Array.isArray(state.samples))
      throw Error('读取清单失败，原文件已保护');
    return {
      ...Core.clean(state),
      visits: state.visits,
      samples: state.samples,
      briefs: state.briefs ?? [],
      revision: state.revision,
    };
  }
  function put(state) {
    fs.mkdirSync(directory, { mode: 0o700, recursive: true });
    const next = file + '.' + Core.uuid() + '.tmp';
    requireDirectory();
    const fd = fs.openSync(next, 'wx', 0o600);
    let complete = false;
    try {
      try {
        fs.writeFileSync(fd, JSON.stringify(state));
        fs.fsyncSync(fd);
      } finally {
        fs.closeSync(fd);
      }
      fs.renameSync(next, file);
      complete = true;
    } finally {
      if (!complete) fs.rmSync(next, { force: true });
    }
  }
  return { get, put };
}
async function json(req) {
  let bytes = [],
    length = 0;
  for await (const chunk of req) {
    length += chunk.length;
    if (length > 1100000) throw Error('请求超过上限');
    bytes.push(chunk);
  }
  let input;
  try {
    input = JSON.parse(Buffer.concat(bytes).toString());
  } catch {
    throw Error('请求格式错误');
  }
  if (!input || typeof input !== 'object' || Array.isArray(input)) throw Error('无效请求');
  return input;
}
function create({
  directory = process.env.ISLE_LIBRARY ||
    path.join(os.homedir(), 'Library', 'Application Support', 'IsleConsoleV2'),
  probe = check,
  status = localState,
  reader = documentRead,
} = {}) {
  const repo = repository(directory);
  let busy = false;
  const server = http.createServer(async (req, res) => {
    const authority = ip + ':' + server.address().port,
      origin = 'http://' + authority;
    const send = (code, message) => {
      if (!res.destroyed) {
        res.writeHead(code, { ...headers, 'Content-Type': 'application/json; charset=utf-8' });
        res.end(JSON.stringify(message));
      }
    };
    const locale = /^en(?:$|[-_,;])/i.test(req.headers['accept-language'] || '') ? 'en' : 'zh-Hans';
    const fail = (code, message) => send(code, { error: Text.message(locale, message) });
    if (
      req.headers.host !== authority ||
      (req.headers.origin && req.headers.origin !== origin) ||
      req.socket.remoteAddress !== ip
    )
      return fail(403, '仅允许本机访问');
    if (req.method === 'GET' && files.has(req.url)) {
      const file = files.get(req.url);
      try {
        const content = fs.readFileSync(path.join(__dirname, file));
        res.writeHead(200, { ...headers, 'Content-Type': type[file.split('.').pop()] });
        res.end(content);
      } catch {
        fail(404, '缺少资源');
      }
      return;
    }
    if (req.url === '/api/version' && req.method === 'GET')
      return send(200, { app: 'isle-console', version: 2 });
    if (
      req.method !== 'POST' ||
      req.headers.origin !== origin ||
      req.headers['x-isle-client'] !== '2' ||
      req.headers['content-type'] !== 'application/json'
    )
      return fail(403, '请从网屿控制台打开');
    try {
      const input = await json(req);
      if (req.url === '/api/client') return send(200, { client: await status() });
      let state;
      try {
        state = repo.get();
      } catch {
        return fail(500, '清单无法读取，未覆盖原数据');
      }
      if (req.url === '/api/state') return send(200, state);
      if (busy) return fail(409, '另一个窗口正在检测，请稍后重试');
      if (input.revision !== state.revision) return fail(409, '清单已有更新，请刷新页面再操作');
      if (req.url === '/api/save') Core.apply(state, input);
      else if (req.url === '/api/visit') {
        const d = state.devices.find((x) => x.id === input.device),
          s = d?.services.find((x) => x.id === input.service);
        if (!d || !s || Core.blocked(state, d)) return fail(400, '无可用路径');
        Core.visit(state, d, s);
      } else if (req.url === '/api/clear') {
        state.samples = [];
        state.visits = [];
        state.briefs = [];
      } else if (req.url === '/api/brief') {
        const d = state.devices.find((x) => x.id === input.device),
          s = d?.services.find((x) => x.id === input.service);
        if (!d || !s || !Core.taskURL(d, s) || Core.blocked(state, d)) return fail(400, '无可用任务路径');
        const ctrl = new AbortController(),
          abort = () => ctrl.abort(),
          limit = setTimeout(abort, 8000);
        res.once('close', abort);
        busy = true;
        try {
          const doc = await reader(d, s, ctrl.signal);
          if (ctrl.signal.aborted) return fail(408, '读取已结束');
          Core.putBrief(state, d, s, doc);
        } catch {
          return fail(400, '无法读取任务。请核对 HTTPS 证书、数据格式与允许的访问范围。');
        } finally {
          clearTimeout(limit);
          res.off('close', abort);
          busy = false;
        }
      } else if (req.url === '/api/check') {
        if (!Array.isArray(input.entries) || !input.entries.length || input.entries.length > 960)
          return fail(400, '请先选择服务');
        const keys = new Set(input.entries),
          targets = Core.entries(state).filter(({ d, s, hold }) => !hold && keys.has(Core.key(d, s)));
        if (targets.length !== input.entries.length) return fail(400, '目标不在当前可用清单');
        busy = true;
        const task = new AbortController(),
          results = [];
        const abort = () => task.abort();
        res.once('close', abort);
        let next = 0;
        const work = async () => {
          while (!task.signal.aborted && next < targets.length) {
            const { d, s } = targets[next++],
              sample = await probe(d, s, task.signal);
            if (sample) results.push(sample);
          }
        };
        try {
          await Promise.all(Array.from({ length: Math.min(targets.length, 5) }, work));
          if (task.signal.aborted) return;
          Core.record(state, results);
        } finally {
          busy = false;
          res.off('close', abort);
        }
      } else return fail(404, '没有这个功能');
      if (state.revision !== repo.get().revision) return fail(409, '清单已有更新，请刷新');
      state.revision++;
      try {
        repo.put(state);
      } catch {
        return fail(500, '未能写入本机清单');
      }
      send(200, state);
    } catch (err) {
      // Only known validation messages belong in the browser. Never return raw Node or system errors.
      const message = err instanceof Error && !err.code ? err.message : '';
      const key = message.replace(/^第 \d+ 台设备 · /, '');
      return fail(400, Text.keys().includes(key) ? message : '无法处理该请求');
    }
  });
  return server;
}
if (require.main === module) {
  const cliLocale = Text.resolve(process.env.ISLE_LANGUAGE, [process.env.LC_ALL || process.env.LANG || 'en']);
  const tr = (key, ...values) => Text.format(cliLocale, key, ...values);
  const port = Number(process.env.ISLE_PORT || defaultPort);
  if (!Number.isInteger(port) || port < 1024 || port > 65535) throw Error(tr('请输入 1024 到 65535 的端口'));
  const addr = 'http://' + ip + ':' + port;
  const server = create();
  server.on('error', async (err) => {
    if (err.code === 'EADDRINUSE') {
      let existing;
      try {
        existing = await (
          await fetch(addr + '/api/version', { redirect: 'error', signal: AbortSignal.timeout(1800) })
        ).json();
      } catch {}
      if (existing?.app === 'isle-console' && existing.version === 2) {
        console.log(tr('控制台已在本机运行。'));
        if (process.argv.includes('--open')) execFile('/usr/bin/open', [addr]);
        return;
      }
    }
    console.error(tr('控制台无法启动，端口可能已被占用。'));
    process.exitCode = 1;
  });
  server.listen(port, ip, () => {
    console.log(tr('网屿 2.2.0   ') + addr + tr('\n仅在这台电脑上运行。按 Control + C 停止。'));
    if (process.argv.includes('--open')) execFile('/usr/bin/open', [addr]);
  });
}
module.exports = { create, check, localState, documentRead };
