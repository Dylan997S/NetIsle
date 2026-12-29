'use strict';
// A dependency-free data model used in the browser and by the loopback host.
const NetIsle = (() => {
  // Node keeps canonical messages. Each HTTP response chooses its own locale.
  const { tr } = typeof module !== 'undefined' ? require('./i18n.js') : NetIsleText;
  const hardware = {
    nas: 'NAS',
    get server() {
      return tr('服务器');
    },
    get router() {
      return tr('路由器');
    },
    get tower() {
      return tr('工作站');
    },
    get mac() {
      return tr('迷你主机');
    },
    get laptop() {
      return tr('笔记本');
    },
    get monitor() {
      return tr('台式机');
    },
    get hub() {
      return tr('交换机');
    },
    get other() {
      return tr('其他');
    },
  };
  const ports = { https: 443, http: 80, ssh: 22, rdp: 3389, vnc: 5900, smb: 445 };
  const protocols = {
    https: 'HTTPS',
    http: 'HTTP',
    get ssh() {
      return tr('SSH 终端');
    },
    get rdp() {
      return tr('远程桌面');
    },
    get vnc() {
      return tr('屏幕共享');
    },
    get smb() {
      return tr('文件共享');
    },
  };
  const outcomes = {
    get reachable() {
      return tr('可达');
    },
    get timeout() {
      return tr('超时');
    },
    get refused() {
      return tr('被拒绝');
    },
    get failed() {
      return tr('连接失败');
    },
    get denied() {
      return tr('权限受限');
    },
    get dns() {
      return tr('解析失败');
    },
    get noRoute() {
      return tr('网络不通');
    },
  };
  const paths = {
    tailscale: 'Tailscale',
    get subnet() {
      return tr('子网路由');
    },
    get backup() {
      return tr('备用地址');
    },
    get lan() {
      return tr('局域网');
    },
  };
  const uuid = () => crypto.randomUUID().toUpperCase();
  function ensure(c, msg) {
    if (!c) throw Error(msg);
  }
  function id(x) {
    ensure(
      typeof x === 'string' && /^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/i.test(x),
      tr('条目标识无效'),
    );
    return x.toUpperCase();
  }
  function text(x, max = 253, min = 0) {
    ensure(
      typeof x === 'string' && ![...x].some((a) => /[\p{Cc}\p{Cf}]/u.test(a) && a !== '\u200d'),
      tr('请移除隐藏字符'),
    );
    const s = x.trim();
    ensure([...s].length >= min && [...s].length <= max, tr('请核对必填字段与名称长度'));
    return s;
  }
  function canon(h) {
    if (!h.includes(':')) return h;
    try {
      return new URL('http://[' + h + ']/').hostname.slice(1, -1);
    } catch {
      return '';
    }
  }
  function host(val) {
    let h = text(val, 253, 1)
      .toLowerCase()
      .replace(/^\[(.+)\]$/, '$1')
      .replace(/\.$/, '');
    const msg = tr('请填写有效的 IP 或主机名，不含协议、端口或账号');
    if (h.includes(':')) {
      let clean = canon(h);
      ensure(/^[\da-f:.]+$/.test(h) && clean && clean !== '::' && !/^(ff|::ffff:|fe80:)/.test(clean), msg);
    } else if (/^[\d.]+$/.test(h)) {
      let a = h.split('.');
      ensure(
        a.length === 4 &&
          a.every((p) => /^(0|[1-9]\d{0,2})$/.test(p) && +p < 256) &&
          +a[0] > 0 &&
          +a[0] < 224 &&
          +a[3] !== 255,
        msg,
      );
    } else {
      let a = h.split('.');
      ensure(/[a-z]/.test(a.at(-1)) && a.every((p) => /^(?!0x)(?!-)[a-z0-9-]{1,63}(?<!-)$/.test(p)), msg);
    }
    return h;
  }
  function tail(h = '') {
    h = h.trim().toLowerCase().replace(/\.$/, '');
    const a = h.split('.');
    return (
      h.endsWith('.ts.net') ||
      (a.length === 4 && a[0] === '100' && +a[1] >= 64 && +a[1] <= 127 && a.every((s) => /^\d+$/.test(s))) ||
      canon(h).startsWith('fd7a:115c:a1e0:')
    );
  }
  function port(p) {
    ensure(Number.isInteger(p) && p > 0 && p <= 65535, tr('端口应为 1 至 65535 的整数'));
    return p;
  }
  function validateService(raw) {
    const { kind } = raw;
    ensure(typeof kind === 'string' && Object.hasOwn(ports, kind), tr('不支持这个协议'));
    const path = text(raw.path, 256);
    ensure(
      !path ||
        (['https', 'http', 'smb'].includes(kind) &&
          /^\/(?!\/)/.test(path) &&
          !/[?&#@\\%]/.test(path) &&
          !path.includes('..')),
      tr('路径应以 / 开头，请移除账号、参数、片段或转义字符'),
    );
    const s = { id: id(raw.id), kind, title: text(raw.title, 24), port: port(raw.port), path };
    if (raw.taskPath != null && raw.taskPath !== '') {
      let p = text(raw.taskPath, 256, 1);
      ensure(
        kind === 'https' && /^\/(?!\/)/.test(p) && !/[?&#@\\%]/.test(p) && !p.includes('..'),
        tr('只读任务路径仅支持 HTTPS，且以 / 开头'),
      );
      s.taskPath = p;
    }
    if (raw.pinned === true) s.pinned = true;
    if (raw.tailPort != null) s.tailPort = port(raw.tailPort);
    return s;
  }
  function validateDevice(raw) {
    const d = {
      id: id(raw.id),
      hardware: raw.hardware,
      name: text(raw.name, 32, 1),
      group: text(raw.group, 16, 1),
      host: host(raw.host),
      vpn: raw.vpn ? host(raw.vpn) : '',
      favorite: raw.favorite === true,
      useVPN: raw.useVPN === true && !!raw.vpn,
    };
    ensure(typeof d.hardware === 'string' && Object.hasOwn(hardware, d.hardware), tr('未知设备类型'));
    ensure(
      typeof raw.favorite === 'boolean' && typeof raw.useVPN === 'boolean' && typeof raw.vpn === 'string',
      tr('缺少条目字段'),
    );
    for (const [role, addr] of [
      ['vpnRole', 'vpn'],
      ['hostRole', 'host'],
    ]) {
      if (!d[addr] || !raw[role]) continue;
      ensure(
        raw[role] === 'tailscale' || (role === 'vpnRole' && ['subnet', 'backup'].includes(raw[role])),
        tr('无效路径'),
      );
      if (raw[role] === 'tailscale')
        ensure(
          tail(d[addr]) || !/[:.]/.test(d[addr]),
          tr('Tailscale 路径请填节点 IP 或 MagicDNS 名称，普通内网请选子网路由'),
        );
      d[role] = raw[role];
    }
    ensure(!d.vpn || canon(d.vpn) !== canon(d.host) || d.vpnRole === 'subnet', tr('两个地址重复'));
    ensure(
      Array.isArray(raw.services) && raw.services.length > 0 && raw.services.length <= 8,
      tr('每台设备应有 1 至 8 个入口'),
    );
    d.services = raw.services.map(validateService);
    for (const key of [
      (s) => s.id,
      (s) => [s.kind, s.port, s.path].join('|'),
      (s) => [s.kind, s.tailPort ?? s.port, s.path].join('|'),
    ])
      ensure(
        new Set(d.services.map(key)).size === d.services.length,
        tr('同一入口重复，请检查协议、端口与路径'),
      );
    return d;
  }
  function identity(d) {
    let s = d.services[0];
    return [d.group, d.host, s.port, s.kind, s.path].join('\x1f');
  }
  function read(data, saved = []) {
    ensure(new TextEncoder().encode(JSON.stringify(data)).length <= 1048576, tr('清单不能超过 1 MB'));
    ensure(
      [1, 2].includes(data.version) &&
        Array.isArray(data.devices) &&
        data.devices.length > 0 &&
        data.devices.length <= 120,
      tr('请选择网屿 1.0 或 2.0 清单，最多 120 台设备'),
    );
    const known = new Set(saved.map(identity)),
      out = [];
    data.devices.forEach((row, i) => {
      try {
        const d = validateDevice(row),
          key = identity(d);
        if (!known.has(key)) {
          d.id = uuid();
          out.push(d);
          known.add(key);
        }
      } catch (err) {
        throw Error(tr('第 {0} 台设备 · {1}', i + 1, err.message));
      }
    });
    return out;
  }
  function review(input, saved) {
    const changes = [];
    for (const d of read(input)) {
      const old = saved.find((x) => identity(x) === identity(d));
      if (old) {
        d.id = old.id;
        d.useVPN = old.useVPN && !!d.vpn;
        for (const s of d.services) {
          const matching = old.services.find(
            (p) => p.kind === s.kind && p.port === s.port && p.path === s.path,
          );
          if (matching) s.id = matching.id;
        }
        if (JSON.stringify(validateDevice(old)) === JSON.stringify(d)) continue;
      }
      changes.push(d);
    }
    return changes;
  }
  const initial = (d) => d.hostRole === 'tailscale' || tail(d.host);
  const alternate = (d) => d.vpnRole || (tail(d.vpn) ? 'tailscale' : 'backup');
  const hasTail = (d) => initial(d) || (!!d.vpn && alternate(d) !== 'backup');
  const route = (d) => (d.useVPN && d.vpn ? alternate(d) : initial(d) ? 'tailscale' : 'lan');
  const inTail = (d) => ['tailscale', 'subnet'].includes(route(d));
  const address = (d) => (d.useVPN && d.vpn ? d.vpn : d.host);
  const portOf = (d, s) => (inTail(d) ? (s.tailPort ?? s.port) : s.port);
  const display = (h) => (h.includes(':') ? '[' + h + ']' : h);
  const target = (d, s) => display(address(d)) + ':' + portOf(d, s);
  const label = (s) => s.title || protocols[s.kind];
  const sites = (data) => [...new Set(data.devices.map((d) => d.group))];
  const select = (d, site) => ({ ...d, useVPN: d.group !== site && !!d.vpn && alternate(d) !== 'backup' });
  function place(data, site) {
    ensure(site === '' || sites(data).includes(site), tr('所选地点不存在'));
    data.site = site;
    data.devices = data.devices.map((d) => select(d, site));
    return data;
  }
  function blocked(data, d) {
    if (
      route(d) === 'subnet' &&
      data.devices.some(
        (q) => q.group !== d.group && [q.host, q.vpn].some((h) => canon(h) === canon(address(d))),
      )
    )
      return tr('子网地址跨地点重复，请用独立 Tailscale IP 或已配置的 4via6 地址');
    if (
      route(d) === 'tailscale' &&
      data.devices.some(
        (q) =>
          q.group !== d.group &&
          ((initial(q) && canon(q.host) === canon(address(d))) ||
            (alternate(q) === 'tailscale' && canon(q.vpn) === canon(address(d)))),
      )
    )
      return tr('不同地点使用同一 Tailscale 地址，请核对节点');
    if (!inTail(d) && data.site != null && data.site !== d.group)
      return hasTail(d)
        ? tr('请切换至 Tailscale，或在到达该地点后更新所在网络')
        : tr('缺少跨地点地址，请补充 Tailscale 或选择所在地点');
    return '';
  }
  function needsAway(data) {
    return !!data.site && (sites(data).length > 1 || data.devices.some(hasTail));
  }
  function reconcile(data) {
    const groups = sites(data);
    if (!groups.length) {
      data.site = null;
      return data;
    }
    if (
      (data.site == null && (groups.length > 1 || data.devices.some(hasTail))) ||
      (data.site && !groups.includes(data.site))
    )
      place(data, '');
    if (data.site != null)
      data.devices = data.devices.map((d) => (d.group !== data.site && !inTail(d) ? select(d, data.site) : d));
    return data;
  }
  function clean(config) {
    ensure(Array.isArray(config.devices) && config.devices.length <= 120, tr('最多管理 120 台设备'));
    const devices = config.devices.map(validateDevice);
    ensure(new Set(devices.map(identity)).size === devices.length, tr('同一地点已有相同主入口'));
    ensure(new Set(devices.map((d) => d.id)).size === devices.length, tr('重复设备标识'));
    return reconcile({ devices, site: config.site == null ? null : text(config.site, 16) });
  }
  const url = (d, s) => {
    let h = display(address(d)),
      p = portOf(d, s);
    if (s.kind === 'rdp') return 'rdp://full%20address=' + encodeURIComponent('s:' + h + ':' + p);
    return (
      s.kind +
      '://' +
      h +
      (p === ports[s.kind] ? '' : ':' + p) +
      s.path.split('/').map(encodeURIComponent).join('/')
    );
  };
  const copyTarget = (d, s) =>
    s.kind === 'ssh'
      ? 'ssh ' + (portOf(d, s) !== 22 ? '-p ' + portOf(d, s) + ' ' : '') + address(d)
      : s.kind === 'rdp'
        ? target(d, s)
        : url(d, s);
  const key = (d, s) => d.id + '|' + s.id;
  const entryKey = (d, s) => [key(d, s), route(d), target(d, s)].join('|');
  function index(data) {
    let ix = new Map();
    for (let r of data.samples) {
      let k = [r.device, r.service, r.route, r.target].join('|');
      if (!ix.has(k)) ix.set(k, []);
      ix.get(k).push(r);
    }
    return ix;
  }
  function entries(data, list = data.devices, now = Date.now()) {
    let ix = index(data);
    return list.flatMap((d) => {
      const hold = blocked(data, d);
      return d.services.map((s) => {
        const series = ix.get(entryKey(d, s)) || [],
          last = series[0],
          fresh = last && (data.demo || (now >= last.date && now - last.date < 180000));
        const status = hold ? 'held' : !fresh ? 'wait' : last.outcome === 'reachable' ? 'ok' : 'bad';
        return {
          d,
          s,
          hold,
          series,
          last,
          status,
          tag:
            status === 'held'
              ? tr('待配置')
              : status === 'wait'
                ? last
                  ? tr('待刷新')
                  : tr('未检测')
                : outcomes[last.outcome],
        };
      });
    });
  }
  function tally(rows) {
    const result = { ok: 0, bad: 0, wait: 0, held: 0, total: rows.length };
    rows.forEach((r) => result[r.status]++);
    return result;
  }
  function fold(rows) {
    let events = [];
    for (let e of rows) {
      let run = [];
      const end = (restored) => {
        if (run.length)
          events.push({
            e,
            start: run[0],
            last: run.at(-1),
            count: run.length,
            restored,
            date: (restored || run.at(-1)).date,
          });
        run = [];
      };
      for (let s of [...e.series].reverse()) {
        if (run.length && s.date - run.at(-1).date > 180000) end(null);
        if (s.outcome === 'reachable') end(s);
        else run.push(s);
      }
      end(null);
    }
    return events.sort((a, b) => b.date - a.date);
  }
  function record(data, results) {
    const count = new Map();
    data.samples = results
      .concat(data.samples)
      .sort((a, b) => b.date - a.date)
      .filter((r) => {
        const k = [r.device, r.service, r.route, r.target].join('|');
        count.set(k, (count.get(k) || 0) + 1);
        return count.get(k) <= 48;
      })
      .slice(0, 6000);
  }
  function taskURL(d, s) {
    if (!s.taskPath || s.kind !== 'https') return null;
    return url(d, { ...s, path: s.taskPath });
  }
  function taskDoc(raw, now = Date.now()) {
    ensure(typeof raw === 'string' && new TextEncoder().encode(raw).length <= 16384, tr('摘要超过 16 KB'));
    const msg = tr('任务字段或采样时间无效');
    const t = JSON.parse(raw);
    ensure(
      t && ['running', 'done', 'failed', 'paused'].includes(t.state) && typeof t.updatedAt === 'string',
      msg,
    );
    const updatedAt = Date.parse(t.updatedAt);
    ensure(
      /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(Z|[+-]\d{2}:\d{2})$/.test(t.updatedAt) &&
        Number.isFinite(updatedAt) &&
        updatedAt > 0 &&
        updatedAt <= now + 5000,
      msg,
    );
    ensure(t.percent == null || (Number.isInteger(t.percent) && t.percent >= 0 && t.percent <= 100), msg);
    return { title: text(t.title, 48, 1), state: t.state, percent: t.percent ?? null, updatedAt };
  }
  function putBrief(data, d, s, brief) {
    const record = { device: d.id, service: s.id, route: route(d), target: target(d, s), brief };
    data.briefs = [
      record,
      ...(data.briefs || []).filter(
        (b) => [b.device, b.service, b.route, b.target].join('|') !== entryKey(d, s),
      ),
    ];
  }
  function brief(data, d, s) {
    return data.briefs?.find((b) => [b.device, b.service, b.route, b.target].join('|') === entryKey(d, s))
      ?.brief;
  }
  function apply(data, config) {
    const next = clean(config),
      old = new Map(data.devices.map((d) => [d.id, d])),
      keep = new Set();
    for (const d of next.devices) {
      let former = old.get(d.id);
      if (!former || ['group', 'host', 'vpn', 'vpnRole', 'hostRole'].some((k) => d[k] !== former[k])) continue;
      for (let s of d.services) {
        if (former.services.some((p) => ['id', 'kind', 'path', 'port', 'tailPort'].every((k) => p[k] === s[k])))
          keep.add(key(d, s));
      }
    }
    data.samples = data.samples.filter((r) => keep.has(r.device + '|' + r.service));
    data.visits = data.visits.filter((r) => keep.has(r.device + '|' + r.service));
    data.briefs = (data.briefs || []).filter((r) => {
      if (!keep.has(r.device + '|' + r.service)) return false;
      const path = (d) => d?.services.find((s) => s.id === r.service)?.taskPath;
      return path(old.get(r.device)) === path(next.devices.find((d) => d.id === r.device));
    });
    Object.assign(data, next);
    return data;
  }
  function visit(data, d, s) {
    data.visits = [
      { device: d.id, service: s.id, date: Date.now() },
      ...data.visits.filter((v) => v.device !== d.id || v.service !== s.id),
    ].slice(0, 16);
  }
  const empty = () => ({ devices: [], site: null, samples: [], visits: [], briefs: [], revision: 0 });
  function service(kind, port = ports[kind], title = '', pinned = false) {
    return { kind, port, title, pinned, id: uuid(), path: '' };
  }
  function example(includeHistory = true) {
    const data = empty();
    data.demo = true;
    data.site = '';
    let h = (port, title, pin = false) => service('https', port, title, pin);
    const ssh = () => service('ssh'),
      rdp = () => service('rdp', 3389, '', true),
      vnc = () => service('vnc');
    data.devices = [
      [
        tr('港湾 NAS'),
        'nas',
        tr('港湾'),
        '192.0.2.4',
        '100.64.10.4',
        [h(5001, 'DSM', true), service('smb'), ssh()],
      ],
      ['Atlas PVE', 'server', tr('港湾'), '192.0.2.16', '100.64.10.16', [h(8006, 'Proxmox', true), ssh()]],
      [tr('港湾路由'), 'router', tr('港湾'), '192.0.2.1', '100.64.10.1', [h(443, 'Router UI'), ssh()]],
      ['Pixel Tower', 'tower', tr('工作室'), '198.51.100.28', '100.64.20.28', [rdp(), ssh()]],
      [
        tr('山屋 NAS'),
        'nas',
        tr('山屋'),
        '192.0.2.4',
        '100.64.30.4',
        [ssh(), h(5001, 'DSM'), service('smb', 445, '', true)],
      ],
      ['Tide Mini', 'mac', tr('山屋'), '192.0.2.10', '100.64.30.10', [vnc(), ssh()]],
      [tr('山屋网关'), 'router', tr('山屋'), '192.0.2.1', '100.64.30.1', [h(443, 'Router UI'), ssh()]],
      ['DriftBook', 'laptop', tr('工作室'), '198.51.100.36', '100.64.20.36', [vnc(), ssh()]],
    ].map(([name, hardware, group, host, vpn, services], i) =>
      validateDevice({ id: uuid(), name, hardware, group, host, vpn, services, favorite: i < 6, useVPN: true }),
    );
    let now = Date.now(),
      results = [];
    for (let n = 0; includeHistory && n < 24; n++)
      data.devices.forEach((d, i) =>
        d.services.forEach((s, j) => {
          const bad =
            j === 0 && ((i === 4 && n < 3) || (i === 1 && n >= 7 && n <= 9) || (i === 6 && n >= 15 && n <= 16));
          results.push({
            device: d.id,
            service: s.id,
            target: target(d, s),
            route: route(d),
            date: now - (n * 60 + 14 - i - j) * 1000,
            outcome: bad ? 'timeout' : 'reachable',
            ms: bad
              ? null
              : [8, 12, 9, 19, 24, 26, 25, 16][i] +
                Math.floor(4 * Math.abs(Math.sin(i + n + j))) +
                (n % 7 === 4 ? 9 : 0),
          });
        }),
      );
    record(data, results);
    const nas = data.devices[0],
      server = data.devices[1];
    nas.services[0].taskPath = '/isle/backup.json';
    server.services[0].taskPath = '/isle/task.json';
    putBrief(data, nas, nas.services[0], {
      title: tr('相册备份'),
      state: 'done',
      percent: 100,
      updatedAt: now - 57000,
    });
    putBrief(data, server, server.services[0], {
      title: tr('虚拟机快照'),
      state: 'running',
      percent: 68,
      updatedAt: now - 26000,
    });
    if (!includeHistory) return data;
    data.visits = [
      [1, 0],
      [5, 0],
      [4, 1],
      [3, 1],
    ].map(([i, j], n) => ({
      device: data.devices[i].id,
      service: data.devices[i].services[j].id,
      date: now - (n * 410 + 45) * 1000,
    }));
    return data;
  }
  return {
    hardware,
    ports,
    protocols,
    outcomes,
    paths,
    uuid,
    id,
    host,
    tail,
    identity,
    read,
    review,
    validateDevice,
    initial,
    alternate,
    hasTail,
    route,
    inTail,
    address,
    portOf,
    target,
    label,
    sites,
    select,
    place,
    blocked,
    needsAway,
    reconcile,
    clean,
    url,
    copyTarget,
    key,
    entries,
    tally,
    fold,
    record,
    brief,
    putBrief,
    taskDoc,
    taskURL,
    apply,
    visit,
    empty,
    service,
    example,
  };
})();
if (typeof module !== 'undefined') module.exports = NetIsle;
