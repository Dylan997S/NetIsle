'use strict';
const { test } = require('node:test'),
  assert = require('node:assert/strict');
const fs = require('node:fs'),
  os = require('node:os'),
  path = require('node:path'),
  net = require('node:net');
const C = require('./core.js'),
  { create } = require('./server.cjs');
const fixture = () => C.example();
function local(name = 'Test', group = 'Lab', port = 443) {
  return C.validateDevice({
    id: C.uuid(),
    name,
    group,
    hardware: 'server',
    host: '127.0.0.1',
    vpn: '',
    useVPN: false,
    favorite: true,
    services: [C.service('https', port)],
  });
}
async function listen(server) {
  return new Promise((resolve, reject) => {
    server.once('error', reject);
    server.listen(0, '127.0.0.1', () => resolve(server.address().port));
  });
}
async function withConsole(t, opts = {}) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'NetIsle-LocalTests-'));
  const server = create({ directory: dir, ...opts }),
    base = 'http://127.0.0.1:' + (await listen(server));
  t.after(() => {
    server.closeAllConnections();
    server.close();
    fs.rmSync(dir, { recursive: true, force: true });
  });
  const send = async (action, body = {}, headers = {}) => {
    let r = await fetch(base + '/api/' + action, {
      method: 'POST',
      body: JSON.stringify(body),
      headers: { Origin: base, 'X-Isle-Client': '2', 'Content-Type': 'application/json', ...headers },
    });
    return { code: r.status, json: await r.json() };
  };
  return { base, send, dir };
}
test('demo is internally consistent, with grouped failure and recovery', () => {
  const d = fixture(),
    rows = C.entries(d),
    events = C.fold(rows);
  assert.deepEqual(C.tally(rows), { total: 18, ok: 17, bad: 1, held: 0, wait: 0 });
  assert.equal(events.length, 3);
  assert.equal(events[0].count, 3);
  assert.equal(events[0].restored, null);
  assert.equal(events.filter((e) => e.restored).length, 2);
  assert.equal(rows.filter((e) => e.s.pinned).length, 4);
});
test('Tailscale, IPv6, subnet and MagicDNS address hints', () => {
  for (let h of [
    '100.64.0.1',
    '100.127.254.250',
    'fd7a:115c:a1e0::4',
    'node.demo.ts.net',
    'fd7a:115c:a1e0:b1a:0:2:c000:204',
  ])
    assert.equal(C.tail(h), true, h);
  for (let h of [
    '100.63.0.1',
    '100.128.1.1',
    'example.ts.net.invalid',
    '172.16.0.1',
    'notts.net',
    'fd7a:115c:0::1',
  ])
    assert.equal(C.tail(h), false, h);
  assert.equal(C.host('[fd00::1]'), 'fd00::1');
  assert.equal(C.host(' Mac.LOCAL. '), 'mac.local');
});
test('reject unsafe addresses, malformed imports and destinations', () => {
  const d = local();
  for (const h of [
    '127.1',
    '0.0.0.0',
    'fe80::1',
    '192.168.3.255',
    '::ffff:127.0.0.1',
    'bad /name',
    'host:22',
    'http://hi',
    '@bad',
    '?',
    '192.000.0.2',
    '224.0.0.9',
    '0x1',
  ])
    assert.throws(() => C.host(h));
  for (const p of ['//a', '/foo?a=123', '../file', '/%2f', '/b#c', '/a\\b'])
    assert.throws(() => C.validateDevice({ ...d, services: [{ ...d.services[0], path: p }] }));
  for (const k of [0, 65536, -1, 2.5, '9'])
    assert.throws(() => C.validateDevice({ ...d, services: [{ ...d.services[0], tailPort: k }] }));
  for (const a of [
    { version: 4, devices: [d] },
    { version: 1, devices: [] },
    { version: 2, devices: Array(121).fill(d) },
  ])
    assert.throws(() => C.read(a));
  assert.throws(() => C.clean({ devices: [d, d] }));
});
test('roaming never silently chooses the other LAN', () => {
  const d = fixture(),
    a = d.devices[0],
    b = d.devices[4];
  assert.equal(a.host, b.host);
  assert.notEqual(a.vpn, b.vpn);
  C.place(d, '港湾');
  assert.equal(C.address(d.devices[0]), a.host);
  assert.equal(C.address(d.devices[4]), b.vpn);
  assert(C.blocked(d, { ...d.devices[4], useVPN: false }));
  C.place(d, '山屋');
  assert.equal(C.address(d.devices[4]), b.host);
  assert.equal(C.address(d.devices[0]), a.vpn);
  d.devices[0].vpn = '';
  C.place(d, '');
  assert(C.blocked(d, d.devices[0]));
  assert.equal(C.tally(C.entries(d)).held, 3);
});
test('prevent cross-site duplicate tail or subnet targets', () => {
  const d = fixture();
  d.devices[0].vpn = d.devices[4].vpn;
  assert(C.blocked(d, d.devices[0]));
  assert(C.blocked(d, d.devices[4]));
  d.devices[0].vpn = d.devices[0].host;
  d.devices[0].vpnRole = 'subnet';
  assert(C.blocked(d, d.devices[0]));
  d.devices[0].vpn = 'fd7a:115c:a1e0:b1a:0:2:c000:204';
  assert.equal(C.blocked(d, d.devices[0]), '');
});
test('service history isolation and freshness at 180 s', () => {
  const data = fixture(),
    d = data.devices[0],
    s = d.services[0];
  data.demo = false;
  const last = C.entries(data)[0].last;
  assert.equal(C.entries(data, [d], last.date + 179999)[0].status, 'ok');
  assert.equal(C.entries(data, [d], last.date + 180000)[0].status, 'wait');
  assert.equal(C.entries(data, [d], last.date - 1)[0].status, 'wait');
  C.place(data, '港湾');
  assert.equal(C.entries(data)[0].status, 'wait');
  C.place(data, '');
  for (let n = 0; n < 60; n++) C.record(data, [{ ...last, date: last.date + n }]);
  assert.equal(C.entries(data)[0].series.length, 48);
  const config = structuredClone(data);
  config.devices[0].services[0].tailPort = 9443;
  C.apply(data, config);
  assert.equal(C.entries(data)[0].series.length, 0);
  assert.equal(C.entries(data)[1].series.length, 24);
  assert.equal(C.target(data.devices[0], data.devices[0].services[0]), d.vpn + ':9443');
  assert.equal(C.url(d, s), 'https://' + d.vpn + ':5001');
});
test('native-compatible archive round trip with pinned entries', () => {
  const data = fixture();
  for (const version of [1, 2]) {
    const read = C.read({ version, devices: data.devices });
    assert.deepEqual(read.map(C.identity), data.devices.map(C.identity));
    assert.deepEqual(C.read({ version, devices: read }, data.devices), []);
    assert.equal(read.flatMap((d) => d.services).filter((s) => s.pinned).length, 4);
  }
});
test('loopback host checks only explicitly registered services without sending a payload', async (t) => {
  let traffic = 0;
  const receiver = net.createServer((socket) => socket.on('data', (b) => (traffic += b.length))),
    port = await listen(receiver);
  t.after(() => receiver.close());
  const closed = net.createServer(),
    unused = await listen(closed);
  await new Promise((done) => closed.close(done));
  const { send, dir } = await withConsole(t);
  let d = local('Loopback', 'Lab', port);
  d.services.push(C.service('http', unused));
  const cfg = await send('save', { devices: [d], site: null, revision: 0 });
  assert.equal(cfg.code, 200);
  assert.equal((await send('check', { entries: ['unknown'], revision: 1 })).code, 400);
  const response = await send('check', { entries: d.services.map((s) => C.key(d, s)), revision: 1 });
  assert.equal(response.code, 200);
  const result = C.entries(response.json);
  assert.equal(result[0].status, 'ok');
  assert.equal(result[1].last.outcome, 'refused');
  assert.equal(traffic, 0);
  assert.equal((await send('state')).json.samples.length, 2);
  assert.equal(fs.statSync(path.join(dir, 'library.json')).mode & 0o777, 0o600);
});
test('origin, revision and local state controls', async (t) => {
  let n = 0;
  const { send, base } = await withConsole(t, {
    status: async () => {
      n++;
      return 'ready';
    },
  });
  assert.equal((await send('state', {}, { Origin: 'https://elsewhere.test' })).code, 403);
  assert.equal((await send('state', {}, { 'X-Isle-Client': '0' })).code, 403);
  assert.equal((await send('state', {}, { 'Content-Type': 'text/plain' })).code, 403);
  assert.equal((await send('save', { devices: [], revision: 55 })).code, 409);
  assert.equal((await fetch(base + '/server.cjs')).status, 403);
  assert.equal((await fetch(base + '/assets/nas.png')).status, 200);
  assert.equal(n, 0);
  assert.deepEqual((await send('client')).json, { client: 'ready' });
  assert.equal(n, 1);
});
test('undeclared routes never enter the checker or recent opens', async (t) => {
  let count = 0;
  const { send } = await withConsole(t, {
    probe: async () => {
      count++;
      throw Error('unexpected');
    },
  });
  const devices = [local('Box', '山屋'), local('Box', '港湾')];
  const { json } = await send('save', { devices, revision: 0 });
  assert.equal(json.site, '');
  assert.equal(
    (await send('visit', { revision: 1, device: devices[0].id, service: devices[0].services[0].id })).code,
    400,
  );
  assert.equal(
    (await send('check', { revision: 1, entries: [C.key(devices[0], devices[0].services[0])] })).code,
    400,
  );
  assert.equal(count, 0);
});
test('review locates changes by scoped endpoint, preserving local service identity', () => {
  const data = fixture(),
    file = JSON.parse(JSON.stringify({ version: 2, devices: data.devices }));
  file.devices[0].useVPN = false;
  file.devices[0].services[0].id = C.uuid();
  assert.equal(C.review(file, data.devices).length, 0);
  file.devices[0].services[0].tailPort = 8443;
  const changed = C.review(file, data.devices);
  assert.equal(changed.length, 1);
  assert.equal(changed[0].id, data.devices[0].id);
  assert.equal(changed[0].useVPN, true);
  assert.equal(changed[0].services[0].id, data.devices[0].services[0].id);
});

test('task snapshots enforce bounded, time-stamped, same HTTPS service data', () => {
  const rich = fixture(),
    d = rich.devices[0],
    s = d.services[0];
  assert.equal(C.taskURL(d, s), 'https://' + d.vpn + ':5001/isle/backup.json');
  const task = { state: 'running', title: '快照', percent: 72, updatedAt: '2024-01-01T10:20:30Z' };
  assert.equal(C.taskDoc(JSON.stringify(task)).percent, 72);
  for (let bad of [
    { state: 'none' },
    { updatedAt: '2099-08-01T00:00:00Z' },
    { percent: -1 },
    { title: 'a'.repeat(56) },
    { title: 'a'.repeat(17000) },
  ])
    assert.throws(() => C.taskDoc(JSON.stringify({ ...task, ...bad })));
  for (let bad of [{ taskPath: '//evil.test' }, { taskPath: '/?arg' }, { taskPath: '/a#b' }, { kind: 'http' }])
    assert.throws(() => C.validateDevice({ ...d, services: [{ ...s, ...bad }] }));
  assert.equal(C.brief(rich, d, s).percent, 100);
  C.place(rich, '港湾');
  assert.equal(C.brief(rich, rich.devices[0], s), undefined);
});
test('task updates are explicit, scoped and independent of TCP samples', async (t) => {
  let calls = 0;
  const { send } = await withConsole(t, {
    reader: async (d, s) => {
      calls++;
      assert.equal(s.taskPath, '/job');
      return { title: '快照', state: 'done', updatedAt: Date.now() };
    },
  });
  const d = local();
  d.services[0].taskPath = '/job';
  const response = await send('save', { devices: [d], revision: 0 });
  assert.equal(response.json.briefs.length, 0);
  assert.equal(calls, 0);
  const { json } = await send('brief', { device: d.id, service: d.services[0].id, revision: 1 });
  assert.equal(calls, 1);
  assert.equal(json.samples.length, 0);
  assert.equal(C.brief(json, d, d.services[0]).title, '快照');
  d.services[0].taskPath = '/different';
  assert.equal((await send('save', { devices: [d], revision: 2 })).json.briefs.length, 0);
});
test('leaving local mode and replacing the last inventory are independent', () => {
  const list = fixture();
  assert.equal(C.needsAway(list), false);
  C.place(list, '港湾');
  assert.equal(C.needsAway(list), true);
  C.place(list, '');
  assert.ok(list.devices.every(C.inTail));
  C.apply(list, { devices: [], site: list.site });
  assert.equal(list.site, null);
  C.apply(list, { devices: [local()], site: list.site });
  assert.equal(C.blocked(list, list.devices[0]), '');
  C.place(list, 'Lab');
  assert.equal(C.needsAway(list), false);
  const d = local('remote', 'Office');
  d.vpn = '100.86.20.3';
  C.apply(list, { devices: [d], site: 'Office' });
  assert.equal(C.needsAway(list), true);
});

test('language choice, fallback and single-pass placeholders', () => {
  const I = require('./i18n.js');
  assert.equal(I.resolve('system', ['en-GB', 'zh-Hans']), 'en');
  assert.equal(I.resolve('system', ['zh-HK', 'en']), 'zh-Hans');
  assert.equal(I.resolve('system', ['fr-CA']), 'en');
  assert.equal(I.resolve('zh-Hans', ['en-US']), 'zh-Hans');
  assert.equal(I.resolve('en', ['zh']), 'en');
  assert.equal(I.format('en', '第 {0} 台设备 · {1}', '🌊 {1} %d', 'DSM'), 'Device 🌊 {1} %d · DSM');
  assert.equal(I.format('zh-Hans', '第 {0} 台设备 · {1}', '🌊 {1} %d', 'DSM'), '第 🌊 {1} %d 台设备 · DSM');
  assert.equal(I.message('en', '第 3 台设备 · 两个地址重复'), 'Device 3 · Addresses must be different');
});
test('language hints are per request and cannot change data or a concurrent response', async (t) => {
  const { base, send } = await withConsole(t);
  const file = await fetch(base + '/i18n.js');
  assert.equal(file.status, 200);
  assert.ok((await file.text()).includes('NetIsleText'));
  const d = local('港湾 NAS', '山屋');
  d.services[0].title = '相册备份';
  const before = await send('save', { devices: [d], site: null, revision: 0 }, { 'Accept-Language': 'en-US' });
  assert.equal(before.code, 200);
  const replies = await Promise.all(
    ['en', 'zh-Hans', 'en-GB', 'zh-CN'].map((k) => send('save', { revision: 0 }, { 'Accept-Language': k })),
  );
  assert.deepEqual(
    replies.map((v) => v.code),
    [409, 409, 409, 409],
  );
  assert.equal(replies[0].json.error, 'Library changed. Reload before continuing.');
  assert.equal(replies[1].json.error, '清单已有更新，请刷新页面再操作');
  assert.equal(replies[0].json.error, replies[2].json.error);
  assert.equal(replies[1].json.error, replies[3].json.error);
  const after = (await send('state', {}, { 'Accept-Language': 'zh' })).json;
  assert.equal(after.devices[0].group, '山屋');
  assert.equal(after.devices[0].name, '港湾 NAS');
  assert.equal(after.devices[0].services[0].title, '相册备份');
  assert.equal(after.revision, before.json.revision);
  assert.deepEqual(after.devices, before.json.devices);
  assert.ok(!('language' in after));
});

test('browser session has no remote assets, framing or device permission requests', async (t) => {
  const { base } = await withConsole(t);
  const r = await fetch(base + '/');
  assert.equal(r.status, 200);
  assert.equal(r.headers.get('cache-control'), 'no-store');
  assert.equal(r.headers.get('referrer-policy'), 'no-referrer');
  assert.match(r.headers.get('permissions-policy'), /microphone=\(\)/);
  assert.match(r.headers.get('content-security-policy'), /connect-src 'self'/);
  assert.match(r.headers.get('content-security-policy'), /frame-ancestors 'none'/);
  assert.match(r.headers.get('content-security-policy'), /script-src 'self'/);
  for (const name of ['switch', 'confirm']) {
    const response = await fetch(base + '/assets/' + name + '.wav');
    assert.equal(response.status, 200);
    assert.equal(response.headers.get('content-type'), 'audio/wav');
    const bytes = Buffer.from(await response.arrayBuffer());
    assert.equal(bytes.toString('ascii', 0, 4), 'RIFF');
    assert.equal(bytes.readUInt16LE(22), 1);
    assert.equal(bytes.readUInt32LE(24), 24000);
    const duration = bytes.readUInt32LE(40) / bytes.readUInt32LE(28);
    assert.ok(duration > 0.05 && duration < 0.2);
    let peak = 0;
    for (let i=44; i<bytes.length; i+=2) peak = Math.max(peak, Math.abs(bytes.readInt16LE(i)));
    assert.ok(peak > 500 && peak < 3300);
  }
});

test('new inventory files stay private and bad local data is left untouched', async (t) => {
  const { send, dir } = await withConsole(t);
  const file = path.join(dir, 'library.json');
  const first = await send('save', { devices: [local('Island')], revision: 0 });
  assert.equal(first.code, 200);
  if (process.platform !== 'win32') assert.equal(fs.statSync(file).mode & 0o077, 0);
  assert.deepEqual(fs.readdirSync(dir), ['library.json']);
  const original = '{unfinished';
  fs.writeFileSync(file, original);
  assert.equal((await send('save', { devices: [], revision: 1 })).code, 500);
  assert.equal(fs.readFileSync(file,'utf8'), original);
});

test('a linked inventory is outside the storage contract', { skip: process.platform === 'win32' }, async (t) => {
  const { send, dir } = await withConsole(t);
  const original = path.join(dir,'other.json');
  const saved = JSON.stringify(C.empty());
  fs.writeFileSync(original, saved);
  fs.symlinkSync(original, path.join(dir,'library.json'));
  assert.equal((await send('state')).code, 500);
  assert.equal((await send('save', { devices: [], revision: 0 })).code, 500);
  assert.equal(fs.readFileSync(original,'utf8'),saved);
});

test('unexpected service errors are not copied into the UI', async (t) => {
  const { send } = await withConsole(t, { status: async () => { throw Error('private local detail'); } });
  const reply = await send('client');
  assert.equal(reply.code, 400);
  assert.doesNotMatch(JSON.stringify(reply.json), /private local detail/);
});
