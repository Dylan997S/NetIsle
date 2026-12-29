'use strict';
(() => {
  const $ = (s, p = document) => p.querySelector(s),
    $$ = (s, p = document) => [...p.querySelectorAll(s)];
  const { tr } = NetIsleText;
  const isEnglish = () => NetIsleText.current() === 'en';
  const C = NetIsle,
    root = $('#root'),
    modal = $('#sheet'),
    showcase = document.documentElement.dataset.showcase === 'true',
    preview = showcase || location.protocol === 'file:',
    assets = window.ISLE_ASSETS || {};
  const art = (kind) =>
    assets[kind] || 'assets/' + kind + (kind === 'harbor' ? '.jpg' : kind === 'netisle' ? '.svg' : '.png');
  const model = (d, cls = '') => `<img draggable="false" class="model ${cls}" alt="" src="${art(d.hardware)}">`;
  const esc = (s) =>
    String(s ?? '').replace(
      /[&<>"']/g,
      (m) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[m],
    );
  const attr = (action, id = '', title = '') =>
    `data-do="${action}" data-id="${esc(id)}"${title ? ` aria-label="${esc(title)}" title="${esc(title)}"` : ''}`;
  const button = (a, html, cls = '', id = '', title = '') =>
    `<button type="button" class="${cls}" ${attr(a, id, title)}>${html}</button>`;
  const iconBtn = (a, g, title, id = '', cls = '') => button(a, icon(g, 18), 'square ' + cls, id, title);
  const logo = () =>
    `<div class="brand"><img src="${art('netisle')}" alt=""><b>${tr('网屿')}</b>${isEnglish() ? '' : '<small>NETISLE</small>'}</div>`;
  const siteIcon = (g) =>
    /家|港湾|home|harbor/i.test(g)
      ? 'home'
      : /仓|山屋|warehouse|cabin/i.test(g)
        ? 'box'
        : /室|公司|studio|office/i.test(g)
          ? 'work'
          : 'pin';
  const kindIcon = (d, s) =>
    s.kind.startsWith('http')
      ? d.hardware === 'server'
        ? 'box'
        : d.hardware === 'nas'
          ? 'grid'
          : 'globe'
      : s.kind;
  const pathName = (d) => C.paths[C.route(d)];
  const pathIcon = (d) => (C.inTail(d) ? 'mesh' : 'wifi');
  const clock = (n, sec = true) =>
    new Date(n).toLocaleTimeString(isEnglish() ? 'en-GB' : 'zh-CN', {
      hour: '2-digit',
      minute: '2-digit',
      second: sec ? '2-digit' : undefined,
      hour12: false,
    });
  const stamp = (n) =>
    new Date(n).toLocaleDateString(isEnglish() ? 'en-GB' : 'zh-CN', {
      month: isEnglish() ? 'short' : '2-digit',
      day: '2-digit',
    }) +
    ' ' +
    clock(n, false);
  const routeLabel = () =>
    data.site == null ? tr('局域网') : data.site ? data.site + tr(' · 本地') : 'Tailscale';
  const themes = () => ({
    harbor: tr('暮色'),
    morning: tr('晨雾'),
    aurora: tr('极光'),
    automatic: tr('随时间'),
  });
  let theme = 'harbor';
  try {
    let saved = localStorage.getItem(showcase ? 'isle.demo.theme' : 'isle.theme');
    if (Object.hasOwn(themes(), saved)) theme = saved;
  } catch {}
  function mood() {
    const hour = new Date().getHours();
    const name =
      theme !== 'automatic'
        ? theme
        : hour >= 6 && hour < 16
          ? 'morning'
          : hour >= 16 && hour < 21
            ? 'harbor'
            : 'aurora';
    if (document.body.dataset.mood !== name) document.body.dataset.mood = name;
  }
  mood();
  const storageKey = 'isle.v2.offline';
  const tabs = () => [
    ['home', 'grid', tr('概览')],
    ['devices', 'devices', tr('设备')],
    ['atlas', 'map', tr('网络地图')],
    ['events', 'graph', tr('动态')],
  ];
  const stateText = () => ({
    ready: tr('客户端在线'),
    running: tr('客户端运行中'),
    stopped: tr('客户端未连接'),
    unknown: tr('未能确认'),
    unavailable: tr('未找到客户端'),
  });
  let data,
    actual = C.empty(),
    page = 'home',
    site = '',
    query = '',
    filter = 'all',
    kind = '',
    display = 'grid',
    swap = false,
    events = 'incidents';
  let rows = [],
    all = [],
    groups = [],
    visible = [],
    tailState = null,
    tailTime = 0,
    refreshTask,
    toastTimer,
    pending = false,
    auto = 0,
    lastCheck = Date.now(),
    sheetName = '',
    detailID = '',
    historyID = '',
    restoreFocus = null;
  let hiddenAt = 0,
    mustResume = false,
    reloadRequired = false;
  let draft,
    loaded = [],
    choices = new Set(),
    editID = '',
    paletteIndex = 0;
  const lookup = (id) => data.devices.find((d) => d.id === id);
  const find = (key) => all.find(({ d, s }) => C.key(d, s) === key);
  const entries = (d) => all.filter((r) => r.d.id === d.id);
  const tally = (d) => C.tally(entries(d));
  function notify(t) {
    const box = $('#toast');
    (modal.open ? modal : document.body).appendChild(box);
    box.textContent = t;
    box.classList.add('active');
    clearTimeout(toastTimer);
    toastTimer = setTimeout(() => box.classList.remove('active'), 2900);
  }
  async function api(action, payload = {}, signal) {
    if (preview) throw Error(tr('离线版没有本机检测服务，请使用「打开网屿」运行完整版'));
    const r = await fetch('/api/' + action, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        'X-Isle-Client': '2',
        'Accept-Language': NetIsleText.current(),
      },
      body: JSON.stringify(payload),
      signal,
    });
    const reply = await r.json();
    if (!r.ok) throw Error(reply.error || tr('本机服务无法访问'));
    return reply;
  }
  // Only a revision number crosses between full-console tabs. Each tab re-reads
  // the local file through the regular API, never a URL from another window.
  const channel =
    !preview && typeof BroadcastChannel === 'function' ? new BroadcastChannel('isle.console.v2') : null;
  let remoteRevision = -1;
  function announce() {
    if (!data.demo) channel?.postMessage(data.revision);
  }
  async function receiveChanges() {
    if (!data || pending || refreshTask || reloadRequired || actual.revision >= remoteRevision) return;
    if (!data.demo && ['editor', 'import'].includes(sheetName)) {
      auto = 0;
      reloadRequired = true;
      notify(tr('另一个窗口更新了清单，请保留需要的修改后刷新页面'));
      return;
    }
    pending = true;
    try {
      const fresh = await api('state');
      if (fresh.revision < remoteRevision) throw Error();
      const changed =
        actual.site !== fresh.site || JSON.stringify(actual.devices) !== JSON.stringify(fresh.devices);
      actual = fresh;
      if (data.demo) return;
      data = actual;
      if (changed) {
        auto = 0;
        close();
      }
      render();
      if (!changed && sheetName === 'detail') detail(detailID, historyID);
      if (!changed && sheetName === 'tasks') tasks();
      if (changed) notify(tr('已同步另一窗口的设备和连接路径'));
    } catch {
      auto = 0;
      reloadRequired = true;
      notify(tr('本机清单已更新，请刷新后核对连接路径'));
    } finally {
      pending = false;
    }
  }
  if (channel)
    channel.onmessage = (event) => {
      if (!Number.isSafeInteger(event.data) || event.data <= remoteRevision) return;
      remoteRevision = event.data;
      receiveChanges();
    };
  function index() {
    all = C.entries(data);
    groups = C.sites(data);
    if (site && !groups.includes(site)) site = '';
    visible = data.devices.filter((d) => !site || d.group === site);
    rows = all.filter(({ d }) => !site || d.group === site);
  }
  async function commit(action, payload) {
    if (pending || refreshTask) {
      notify(tr('请等待当前操作完成'));
      return false;
    }
    pending = true;
    try {
      let next;
      if (data.demo || preview) {
        next = structuredClone(data);
        if (action === 'save') C.apply(next, payload);
        if (action === 'clear') {
          next.samples = [];
          next.visits = [];
          next.briefs = [];
        }
        if (action === 'visit') C.visit(next, { id: payload.device }, { id: payload.service });
        if (preview && !data.demo) localStorage.setItem(storageKey, JSON.stringify(next));
      } else next = await api(action, { ...payload, revision: data.revision });
      data = next;
      if (!data.demo) actual = data;
      announce();
      lastCheck = Date.now();
      index();
      render();
      return true;
    } catch (e) {
      notify(e.message);
      return false;
    } finally {
      pending = false;
    }
  }
  const save = (conf) => commit('save', { devices: conf.devices, site: conf.site });
  async function mutate(id, fn) {
    const config = structuredClone({ site: data.site, devices: data.devices }),
      d = config.devices.find((z) => z.id === id);
    if (!d) return false;
    fn(d);
    return save(config);
  }
  function reset() {
    site = '';
    page = 'home';
    filter = 'all';
    kind = '';
    query = '';
    swap = false;
    events = 'incidents';
    close();
    render();
    window.scrollTo(0, 0);
  }
  function toggleDemo() {
    if (pending || refreshTask) return notify(tr('请先停止检测'));
    data = data.demo && !showcase ? actual : C.example();
    auto = 0;
    tailState = null;
    reset();
    if (mustResume && !data.demo) tick();
  }
  function nav(key, changeSite) {
    if (changeSite !== undefined) site = changeSite;
    if (page !== key || changeSite !== undefined) {
      query = '';
      kind = '';
      filter = 'all';
    }
    if (key === 'events') events = 'incidents';
    close();
    page = key;
    render();
    window.scrollTo(0, 0);
  }
  function badge(count, color = '') {
    return `<small class="count ${color}">${count}</small>`;
  }
  function sidebar() {
    const t = C.tally(rows);
    return `<aside>
    <div class="brand-row">${logo()}${languageButton()}</div>
    <nav aria-label="${tr('主导航')}">${tabs()
      .map(([id, g, label]) =>
        button(
          'nav',
          icon(g, 20) + label + (id === 'events' && t.bad ? badge(t.bad, 'orange') : ''),
          'nav ' + (page === id ? 'chosen' : ''),
          id,
        ),
      )
      .join('')}</nav>
    <div class="site-list"><h3>${isEnglish() ? 'Sites' : tr('地点')}</h3>
    ${['', ...groups]
      .map((g) =>
        button(
          'scope',
          icon(g ? siteIcon(g) : 'layers', 18) +
            `<span class="crop">${esc(g || tr('全部地点'))}</span>` +
            badge(g ? data.devices.filter((d) => d.group === g).length : data.devices.length),
          'nav loc ' + (site === g ? 'selected' : ''),
          g,
        ),
      )
      .join('')}</div>
    <div class="side-bottom">
    ${button('path', icon(data.site === null ? 'wifi' : 'mesh', 24) + `<span><b class="crop">${esc(routeLabel())}</b><small>${data.demo ? tr('演示路径') : tailState && Date.now() - tailTime < 180000 ? stateText()[tailState] : tr('切换连接路径')}</small></span>` + icon('swap', 16), 'route-switch')}
    ${button('settings', icon('settings', 19) + tr('设置'), 'nav')}
    ${data.demo ? button('demo', icon(showcase ? 'refresh' : 'exit', 18) + demoAction(), 'nav demo-exit') : ''}
    </div></aside>`;
  }
  function demoAction() {
    return showcase ? tr('重置演示') : tr('退出演示');
  }
  function toolbar() {
    const lbl = page === 'home' ? site || tr('我的网络') : tabs().find((i) => i[0] === page)[2];
    const destination = page === 'atlas' ? ['home', 'grid', tr('概览')] : ['atlas', 'map', tr('网络地图')];
    return `<header>
  <div class="head-title">${button('groups', `<h1 class="crop">${esc(lbl)}</h1>${icon('down', 16)}`, 'heading', '', tr('筛选地点'))}
  ${page !== 'home' && site ? button('scope', esc(site) + icon('close', 13), 'tag desktop-scope', '') : ''}
  ${data.demo ? button('demo', tr('演示') + icon(showcase ? 'refresh' : 'close', 12), 'tag demo', '', demoAction()) : preview ? `<span class="tag">${tr('离线')}</span>` : ''}</div>
  <div class="tools">
    ${button('search', icon('search', 17) + `<span>${tr('搜索设备或服务')}</span><kbd>⌘ K</kbd>`, 'search', '', tr('搜索设备或服务'))}
    ${button('check', icon(refreshTask ? 'stop' : 'refresh', 17) + `<span>${refreshTask ? tr('停止') : tr('检测')}</span>`, 'btn check' + (refreshTask ? ' checking' : ''), '', refreshTask ? tr('停止检测') : tr('检测当前范围'))}
    ${showcase ? button('nav', icon(destination[1], 19) + `<span>${destination[2]}</span>`, 'btn primary add', destination[0], destination[2]) : button('new', icon('plus', 19) + `<span>${tr('添加设备')}</span>`, 'btn primary add', '', tr('添加设备'))}
    ${iconBtn('settings', 'settings', tr('设置'), '', 'small-screen')}
  </div></header>`;
  }
  function hero() {
    let t = C.tally(rows),
      n = site ? 1 : groups.length,
      unknown = t.ok + t.bad === 0;
    const latest = rows.reduce((v, e) => (e.last?.date > v ? e.last.date : v), 0);
    return `<section class="panorama">
   <div class="hero-content">
     ${button('path', icon(data.site === null ? 'wifi' : 'mesh', 18) + esc(routeLabel()) + icon('down', 13), 'route-pill')}
     ${unknown ? button('filter-go', `<strong>${t.total}</strong><span>${t.total === 1 && isEnglish() ? 'service · unchecked' : tr('个服务 · 状态未知')}</span>`, 'hero-count', 'wait', tr('查看待检测服务')) : button('filter-go', `<strong>${t.ok}</strong><b>/ ${t.total}</b><span>${tr('服务可达')}</span>`, 'hero-count', 'ok', tr('查看有可达服务的设备'))}
     <div class="hero-meta">${button('nav', icon('pin', 16) + (n === 1 ? tr('1 个地点') : tr('{0} 个地点', n)), 'meta', 'atlas')}<i></i>${button('nav', icon('devices', 17) + (visible.length === 1 ? tr('1 台设备') : tr('{0} 台设备', visible.length)), 'meta', 'devices')}${latest ? `<i></i><span>${data.demo ? tr('演示数据') : tr('{0} 更新', clock(latest))}</span>` : ''}</div>
   </div>
   ${button('nav', icon('map', 16) + tr('网络地图') + icon('right', 12), 'hero-link', 'atlas')}
 </section>`;
  }
  const tiny = (s, c = '') => `<span class="dot ${c}"></span>${esc(s)}`;
  function serviceColor(d, s) {
    return (
      { rdp: 'lav', vnc: 'lav', smb: 'mint', ssh: 'mint', grid: 'blue', box: 'amber', globe: 'blue' }[
        kindIcon(d, s)
      ] || 'mint'
    );
  }
  function glyph(d, s) {
    return `<span class="glyph ${serviceColor(d, s)}">${icon(kindIcon(d, s), 20)}</span>`;
  }
  function describe(d) {
    let list = entries(d),
      t = C.tally(list),
      primary = list[0];
    if (t.bad) return ['bad', t.ok ? tr('部分异常') : tr('入口异常')];
    if (t.held) return ['held', tr('待配置')];
    if (t.wait)
      return [
        'wait',
        t.ok ? t.ok + '/' + t.total + tr(' 可达') : list.some((e) => e.last) ? tr('待刷新') : tr('未检测'),
      ];
    return ['ok', tr('可达') + (primary.last.ms ? '  ' + primary.last.ms + ' ms' : '')];
  }
  function strip(list) {
    return `<div class="strip" aria-label="${tr('最近 20 次检测')}">${Array.from(
      { length: 20 },
      (_, n) => list[19 - n],
    )
      .map(
        (x) =>
          `<i class="${!x ? '' : x.outcome === 'reachable' ? 'ok' : 'bad'}" title="${x ? stamp(x.date) + ' · ' + C.outcomes[x.outcome] : tr('无记录')}"></i>`,
      )
      .join('')}</div>`;
  }
  function device(d, mode = 'grid') {
    let [status, title] = describe(d),
      key = C.key(d, d.services[0]),
      style = 'device ' + d.hardware + (mode === 'list' ? ' wide' : '');
    return `<article class="${style}">
    <button class="device-body" ${attr('detail', d.id, tr('查看 ') + d.name)}>
      <span class="status ${status}">${tiny(title)}</span>
      ${model(d)}
      <span class="device-text">
        <b class="crop">${esc(d.name)}</b>
        <span class="source">${icon(pathIcon(d), 14)}<span class="crop">${esc(d.group)}</span><em></em>${esc(pathName(d))}</span>
      </span>
      ${mode === 'list' ? `<code class="crop">${esc(C.address(d))}</code>${strip(entries(d)[0].series)}` : ''}
    </button>
    ${button('launch', icon('arrow', 16), 'action', key, tr('打开 ') + d.name + ' · ' + C.label(d.services[0]))}
 </article>`;
  }
  function compactLabel(s) {
    return isEnglish() && !s.title ? s.kind.toUpperCase() : C.label(s);
  }
  function alternateServices(entries) {
    const names = entries.map(({ s }) => compactLabel(s));
    return isEnglish()
      ? new Intl.ListFormat('en', { style: 'short', type: 'conjunction' }).format(names)
      : names.join(tr('、'));
  }
  function issuePanel() {
    let t = C.tally(rows),
      failed = rows.filter((r) => r.status === 'bad');
    if (failed.length) {
      const { d, s, last } = failed[0];
      const alts = entries(d).filter((r) => r.status === 'ok'),
        alt = alts.find((e) => e.s.kind === 'https') || alts[0];
      return `<section class="attention pane">
     <div class="panel-head"><h2>${tr('{0}需要关注', icon('alert', 17))}</h2>${button('filter-go', tr('{0} 个异常', failed.length) + icon('right', 13), 'small-link', 'bad')}</div>
     ${button('detail', `<span class="crop">${esc(d.name)}</span> <em>·</em> <span class="issue-type">${s.kind.toUpperCase()} ${isEnglish() && last.outcome !== 'dns' ? C.outcomes[last.outcome].toLowerCase() : C.outcomes[last.outcome]}</span>`, 'problem', d.id)}
     <p class="crop">${esc(pathName(d))} · ${alt ? esc(alternateServices(alts)) + tr(' 可达') : tr('请核对服务和路径')}</p>
     <div class="fix">${alt ? button('launch', tr('打开 ') + esc(C.label(alt.s)) + icon('arrow', 15), 'btn remedy', C.key(d, alt.s)) : button('one', icon('refresh', 15) + tr('重试'), 'btn remedy', C.key(d, s))}
       ${button('detail', tr('查看详情') + icon('right', 13), 'small-link', d.id)}</div>
    </section>`;
    }
    if (t.wait + t.held)
      return `<section class="pane pending"><div class="panel-head"><h2>${tr('{0}待检查', icon('clock'))}</h2></div>
 <p>${[t.held ? t.held + tr(' 个入口缺少当前路径') : '', t.wait ? t.wait + tr(' 个入口等待检测') : ''].filter(Boolean).join(' · ')}</p>
 <div class="fix">${button(t.held ? 'path' : 'check', t.held ? tr('核对路径') : tr('开始检测'), 'btn')}${button('filter-go', tr('查看设备') + icon('right', 13), 'small-link', 'wait')}</div></section>`;
    return '';
  }
  function taskCard({ d, s }, full = true) {
    const snapshot = C.brief(data, d, s),
      key = C.key(d, s),
      now = Date.now();
    const fresh = snapshot && (data.demo || (now >= snapshot.updatedAt && now - snapshot.updatedAt < 180000));
    const label = { running: tr('进行中'), done: tr('已完成'), failed: tr('失败'), paused: tr('已暂停') }[
      snapshot?.state
    ];
    const tone = !fresh ? 'wait' : snapshot.state === 'failed' ? 'bad' : 'ok';
    return `<div class="well task-card" ${snapshot ? 'data-sampled="' + Number(snapshot.updatedAt) + '" data-fresh="' + Number(!!fresh) + '"' : ''}><div class="inline-title">${icon('layers', 18)}<b class="crop">${esc(snapshot?.title || tr('只读任务'))}</b><span class="spacer"></span>
 <small class="${tone}">${!snapshot ? tr('未读取') : fresh ? label : tr('历史快照')}</small></div>
 ${snapshot?.percent != null ? `<div class="progress-line ${tone}"><div class="track"><i style="width:${Number(snapshot.percent)}%"></i></div>${Number(snapshot.percent)}%</div>` : ''}
 ${full ? `<p>${esc(d.group + ' · ' + d.name + ' · ' + C.label(s))}</p>` : ''}
 <small>${snapshot ? (data.demo ? tr('演示采样 ') : tr('采样 ')) + stamp(snapshot.updatedAt) + (fresh ? '' : ' · ' + label) : tr('仅手动更新 · ') + pathName(d)}</small>
 <div class="bottom-actions">${data.demo ? '' : button('brief', icon('refresh', 15) + tr('读取摘要'), 'small-link', key)}
 ${button('launch', tr('打开 ') + esc(C.label(s)) + icon('arrow', 15), 'small-link', key)}</div></div>`;
  }
  function tasks() {
    sheet(
      'tasks',
      tr('任务摘要'),
      rows
        .filter((r) => r.s.taskPath)
        .map((e) => taskCard(e))
        .join('') +
        `<p class="hint">${tr('来源为配置的 HTTPS 入口。超过三分钟标记为历史快照。网屿不会修改远程任务。')}</p>`,
    );
  }
  function shortcuts() {
    const recent = data.visits
      .map((v) => rows.find((e) => e.d.id === v.device && e.s.id === v.service))
      .filter(Boolean);
    const pins = rows.filter((e) => e.s.pinned);
    const show = (swap && recent.length) || (!pins.length && recent.length);
    const shown = show ? recent : pins;
    return `<section class="pane shortcuts">
   <div class="panel-head"><h2>${show ? tr('最近打开') : tr('快捷入口')}</h2>
   <div class="task-tools">${rows.some((e) => e.s.taskPath) ? button('tasks', icon('layers', 15) + tr('任务'), 'small-link') : ''}
   ${recent.length && pins.length ? button('swap', icon(show ? 'save' : 'history', 15) + (show ? tr('已固定') : tr('最近打开')), 'small-link') : ''}</div></div>
   <div class="quick-list">${shown.length ? shown.map(({ d, s }) => button('launch', glyph(d, s) + `<span class="quick-label"><b class="crop quick-full">${esc(C.label(s))}</b><b class="crop quick-short">${esc(compactLabel(s))}</b><small class="crop">${esc(d.name)}</small></span>` + icon('arrow', 16), 'quick', C.key(d, s))).join('') : `<p class="hint">${tr('在设备详情中点击书签，把常用服务固定到这里。')}</p>${button('nav', tr('选择设备') + icon('right', 13), 'small-link', 'devices')}`}</div>
 </section>`;
  }
  function toggleView() {
    return `<div class="seg">${['grid', 'list'].map((id) => iconBtn('view', id, id === 'grid' ? tr('卡片视图') : tr('列表视图'), id, display === id ? 'on' : '')).join('')}</div>`;
  }
  function home() {
    let favorites = visible.filter((d) => d.favorite),
      list = favorites.length ? favorites : visible;
    const t = C.tally(rows);
    return (
      hero() +
      `<div class="dashboard">
  <div class="main-col">
    ${t.bad && t.wait + t.held ? button('filter-go', icon('info', 17) + [t.wait ? t.wait + tr(' 个入口待检测') : '', t.held ? t.held + tr(' 个入口缺少路径') : ''].filter(Boolean).join(' · ') + icon('right', 14), 'reminder', 'wait') : ''}
    <div class="section-head"><h2>${favorites.length ? tr('常用设备') : tr('我的设备')}</h2>${toggleView()}<span class="spacer"></span>${button('nav', tr('全部 ') + visible.length + icon('right', 14), 'small-link', 'devices')}</div>
    <div class="cards ${display} ${list.length === 1 ? 'single' : list.length === 2 ? 'pair' : ''}">${list.map((d) => device(d, display)).join('')}</div>
    ${list.length === 1 ? singleDevice(list[0]) : ''}
  </div>
  <div class="side-col">${issuePanel()}${shortcuts()}</div>
 </div>${comparison()}`
    );
  }
  function singleDevice(d) {
    return `<div class="well focus-services">${entries(d)
      .map(({ s, status, tag, last }) =>
        button(
          'launch',
          glyph(d, s) +
            `<span class="crop">${esc(C.label(s))}</span><span class="spacer"></span><span class="status ${status}">${tiny(status === 'ok' ? last.ms + ' ms' : tag)}</span>${icon('arrow', 15)}`,
          'map-row',
          C.key(d, s),
        ),
      )
      .join('')}</div>`;
  }
  function comparison() {
    return `<section class="comparison"><div class="section-head"><h2>${tr('地点对比')}</h2><span class="spacer"></span>${button('nav', tr('查看地图') + icon('right', 13), 'small-link', 'atlas')}</div>
 <div class="sites">${groups
   .map((g) => {
     const list = data.devices.filter((d) => d.group === g),
       r = all.filter((e) => e.d.group === g),
       t = C.tally(r);
     return button(
       'scope',
       `<div class="loc-row">${icon(siteIcon(g), 20)}<b class="crop">${esc(g)}</b><span class="spacer"></span>${tr('{0}/{1} 可达', t.ok, t.total)}</div>
  <div class="site-summary">${r.map((e) => `<i class="${e.status}" title="${esc(e.d.name + ' · ' + C.label(e.s) + ' · ' + e.tag)}"></i>`).join('')}</div>
  <p>${tr('{0} 台设备 · {1} 台选用 Tailscale', list.length, list.filter((d) => C.inTail(d)).length)}</p>`,
       'pane site-stat',
       g,
     );
   })
   .join('')}</div></section>`;
  }

  function filtered() {
    const term = query.trim().toLowerCase();
    return visible.filter((d) => {
      let t = tally(d);
      const ok =
        filter === 'all' ||
        (filter === 'ok' && t.ok) ||
        (filter === 'bad' && t.bad) ||
        (filter === 'wait' && t.wait + t.held) ||
        (filter === 'pins' && d.favorite);
      let fields = [
        d.name,
        d.group,
        d.host,
        d.vpn,
        C.hardware[d.hardware],
        pathName(d),
        C.hasTail(d) ? 'tailscale' : '',
        ...d.services.flatMap((s) => [C.label(s), s.kind, s.port, s.path, s.tailPort]),
      ];
      return ok && (!kind || d.hardware === kind) && (!term || fields.join(' ').toLowerCase().includes(term));
    });
  }
  function options(dict, current) {
    return Object.entries(dict)
      .map(([k, l]) => `<option value="${esc(k)}" ${current === k ? 'selected' : ''}>${esc(l)}</option>`)
      .join('');
  }
  function libraryBody() {
    const shown = filtered();
    return shown.length
      ? groups
          .map((g) => {
            const members = shown.filter((d) => d.group === g);
            return members.length
              ? `<div class="section-head"><h2>${esc(g)}</h2>${badge(members.length)}</div><div class="cards ${display}">${members.map((d) => device(d, display)).join('')}</div>`
              : '';
          })
          .join('')
      : empty(
          'search',
          tr('没有符合条件的设备'),
          tr('尝试其他名称、地址或服务。'),
          button('reset-filter', tr('清除筛选'), 'btn'),
        );
  }
  function library() {
    return `<div class="filter-bar">
    <label class="find">${icon('search', 18)}<input id="device-find" type="search" aria-label="${tr('搜索设备')}" value="${esc(query)}" placeholder="${tr('名称、IP 或服务')}"></label>
    <select id="device-kind" aria-label="${tr('设备类型')}">${options({ '': tr('所有类型'), ...C.hardware }, kind)}</select>
    <span class="spacer"></span>${toggleView()}
 </div><div class="filters">${Object.entries({
   all: tr('全部'),
   pins: tr('常用'),
   ok: tr('可达'),
   bad: tr('异常'),
   wait: tr('待检测'),
 })
   .map(([id, t]) => button('filter', t, 'chip ' + (filter === id ? 'on' : ''), id))
   .join('')}</div>
 <div id="library-content">${libraryBody()}</div>`;
  }
  function empty(g, title, desc, extra = '') {
    return `<div class="empty">${icon(g, 35)}<h2>${esc(title)}</h2><p>${esc(desc)}</p>${extra}</div>`;
  }
  function mapPages(list) {
    const hub = list.find((d) => d.hardware === 'router') || list[0],
      others = list.filter((d) => d !== hub);
    return Array.from({ length: Math.max(1, Math.ceil(others.length / 4)) }, (_, i) => [
      hub,
      ...others.slice(i * 4, (i + 1) * 4),
    ]);
  }
  function mapDiagram(list) {
    const points = [
      [],
      [[50, 47]],
      [
        [27, 37],
        [73, 57],
      ],
      [
        [50, 24],
        [20, 65],
        [80, 65],
      ],
      [
        [50, 17],
        [19, 49],
        [81, 49],
        [50, 76],
      ],
      [
        [50, 46],
        [18, 24],
        [82, 24],
        [18, 69],
        [82, 69],
      ],
    ][list.length];
    const [x, y] = points[0];
    return `<div class="diagram">
   <svg class="edges" viewBox="0 0 100 100" preserveAspectRatio="none" aria-hidden="true">${points
     .slice(1)
     .map(
       ([u, v], i) =>
         `<path class="${describe(list[i + 1])[0]}" d="M${x} ${y}L${u} ${v}" vector-effect="non-scaling-stroke"/>`,
     )
     .join('')}</svg>
   ${list
     .map((d, i) => {
       const [a, b] = points[i],
         t = describe(d)[0];
       return `<button type="button" class="node ${t} ${i === 0 ? 'center' : ''}" style="left:${a}%;top:${b}%" ${attr('detail', d.id, tr('查看 ') + d.name)}><span class="plate"></span>${model(d)}<span class="node-label">${tiny('')}<span class="crop">${esc(d.name)}</span></span></button>`;
     })
     .join('')}
 </div>`;
  }
  function atlas() {
    const show = groups.filter((g) => !site || site === g);
    return `<div class="atlas-head">
   ${button('path', icon('mesh', 23) + '<b>' + esc(routeLabel()) + '</b> ' + icon('swap', 17), 'btn')}
   <p>${tr('按地点展示设备，连线表示分组关系。')}</p>
   <span class="spacer"></span>${site ? button('scope', tr('查看全部地点'), 'btn', '') : ''}
 </div>
 <div class="atlas">${show
   .map((g) => {
     let list = visible.filter((d) => d.group === g),
       t = C.tally(rows.filter((e) => e.d.group === g));
     return `<section class="map-card pane"><div class="panel-head"><h2>${icon(siteIcon(g))}${esc(g)}</h2><b>${tr('{0}/{1} 服务可达', t.ok, t.total)}</b></div>
   ${mapPages(list).map(mapDiagram).join('')}
   ${list.map((d) => button('detail', `<span class="status ${describe(d)[0]}">${tiny('')}</span><b class="crop">${esc(d.name)}</b><span class="spacer"></span>${esc(pathName(d))}${icon('right', 13)}`, 'map-row', d.id)).join('')}</section>`;
   })
   .join('')}</div>`;
  }
  function historyView() {
    let list =
      events === 'incidents'
        ? C.fold(rows)
        : rows
            .flatMap((e) => e.series.map((last) => ({ e, last, date: last.date })))
            .filter((a) => events === 'all' || a.last.outcome !== 'reachable')
            .sort((a, b) => b.date - a.date);
    return `<div class="event-layout">
   <section><div class="filters">${Object.entries({
     incidents: tr('事件'),
     all: tr('全部记录'),
     bad: tr('仅异常'),
   })
     .map(([k, l]) => button('events', l, 'chip ' + (events === k ? 'on' : ''), k))
     .join('')}</div>
   ${
     list.length
       ? `<div class="pane timeline">${list
           .slice(0, 200)
           .map(({ e, last, count, restored, date, start }) => {
             const ok = restored || last.outcome === 'reachable',
               fresh = e.last === last && e.status === 'bad',
               ongoing = count && !restored;
             const state = ok ? 'ok' : ongoing && !fresh ? 'wait' : 'bad';
             const tag = restored
               ? tr('已恢复')
               : ongoing && !fresh
                 ? tr('历史异常')
                 : C.outcomes[last.outcome];
             const detail = count
               ? tr('连续 ') +
                 count +
                 tr(' 次异常 · ') +
                 clock(start.date, false) +
                 (restored ? ' – ' + clock(restored.date, false) : '')
               : last.target;
             return button(
               'detail',
               `<span class="bubble ${state}">${icon(ok ? 'checkbox' : 'alert', 17)}</span><span class="timeline-label"><b class="crop">${esc(e.d.name + ' · ' + C.label(e.s))}</b><small class="crop">${esc(e.d.group + ' · ' + pathName(e.d) + ' · ' + detail)}</small></span>
       <span class="time-label"><b class="${state}">${tag} ${!count && last.ms ? '· ' + last.ms + ' ms' : ''}</b><small>${stamp(date)}</small></span>`,
               'event',
               e.d.id,
             );
           })
           .join('')}</div>`
       : empty('graph', tr('当前路径暂无记录'), tr('检测设备后，连续失败会合并成一条事件。'))
   }
   <p class="hint">${tr('只统计当前路径 · 近 3 分钟内的连续异常合并显示 · 最多展示最新 200 条')}</p></section>
   <section class="pane bars"><h2>${tr('主入口记录')}</h2><p>${tr('最近 20 次 · 最新在右')}</p>
     ${visible.map((d) => button('detail', `<span class="crop">${esc(d.name)}</span>${strip(entries(d)[0].series)}`, 'bar', d.id)).join('')}
     <div class="legend"><span class="ok">${tiny(tr('可达'))}</span><span class="bad">${tiny(tr('异常'))}</span></div>
   </section>
 </div>`;
  }
  function welcome() {
    return `<div class="welcome"><div class="panorama">
   <div class="brand-row">${logo()}${languageButton()}</div><div class="start"><h1>${tr('每个地点，都在手边。')}</h1><p>${tr('在家直连，外出用 Tailscale。')}<br>${tr('集中查看服务状态，回到上次的入口。')}</p></div>
   <div class="start-actions">${button('new', icon('plus', 18) + tr('添加设备'), 'btn primary') + button('import', icon('download', 17) + tr('导入清单'), 'btn')}
   ${button('demo', tr('体验演示网络') + icon('right', 14), 'small-link')}</div>
 </div><p class="hint">${preview ? tr('离线版 · 清单保存在此浏览器。检测服务请使用本机控制台。') : tr('本机控制台 · 清单仅保存在这台电脑。支持网屿 1.0 和 2.0 清单。')}</p></div>`;
  }
  function render() {
    index();
    const remembered = $('#device-find') === document.activeElement;
    const offset = remembered ? $('#device-find').selectionStart : 0;
    root.innerHTML = data.devices.length
      ? sidebar() +
        `<main>${toolbar()}${{ home, devices: library, atlas, events: historyView }[page]()}
   <footer>${tr('网屿 2.2.0')} <em>·</em> ${data.demo ? tr('演示网络 · 示例数据与实际清单隔离') : preview ? tr('离线版 · 只能在本机控制台检测服务') : tr('本机控制台 · 服务状态来自 TCP 检测')}
   ${button('settings', tr('设置与清单'), 'small-link')}</footer></main>`
      : welcome();
    root.setAttribute('aria-busy', 'false');
    if (remembered && $('#device-find')) {
      $('#device-find').focus({ preventScroll: true });
      $('#device-find').setSelectionRange(offset, offset);
    }
  }
  function close() {
    if (modal.contains($('#toast'))) document.body.appendChild($('#toast'));
    if (modal.open) modal.close();
    sheetName = '';
    modal.innerHTML = '';
    if (restoreFocus?.isConnected) restoreFocus.focus({ preventScroll: true });
    restoreFocus = null;
  }
  function sheet(name, title, content, style = '') {
    if (modal.contains($('#toast'))) document.body.appendChild($('#toast'));
    if (!modal.open) restoreFocus = document.activeElement;
    sheetName = name;
    modal.className = style;
    modal.innerHTML = `<div class="sheet-top"><h2 id="sheet-title" class="crop">${esc(title)}</h2>${iconBtn('close', 'close', tr('关闭窗口'))}</div><div class="sheet-body">${content}</div>`;
    if (!modal.open) modal.showModal();
    modal.scrollTop = 0;
  }
  function compareRoutes() {
    const away = { site: '', devices: data.devices.map((d) => C.select(d, '')) };
    const count = away.devices.filter((d) => !C.blocked(away, d)).length;
    const line = (
      mode,
      d,
      why,
    ) => `<div class="address-line ${why ? 'bad' : ''}"><span>${mode} · ${why ? tr('暂停连接') : pathName(d)}</span>
   ${why ? '' : `<code>${esc(C.target(d, d.services[0]))}</code>`}</div>`;
    sheet(
      'compare',
      tr('地址对照'),
      `<div class="path-summary">${icon('mesh', 32)}<div><h2>${tr('{0} / {1} 台有外出路径', count, data.devices.length)}</h2><p>${tr('主入口预览 · 不发起连接')}</p></div></div>
   ${button('path', icon('back', 14) + tr('返回连接路径'), 'small-link')}
   ${groups
     .map(
       (g) => `<h3>${icon(siteIcon(g), 16)} ${esc(g)}</h3>
    ${away.devices
      .filter((d) => d.group === g)
      .map((d) => {
        const problem = C.blocked(away, d),
          local = C.select(d, g);
        return `<div class="well dual-address"><div class="inline-title">${model(d)}<b class="crop">${esc(d.name)}</b><span class="spacer"></span>${data.demo ? '' : button('edit', tr('编辑'), 'small-link', d.id)}</div>
       ${line(tr('在场'), local, C.blocked({ ...away, site: g }, local))}${line(tr('外出'), d, problem)}
       ${problem ? `<p class="bad">${esc(problem)}</p>` : ''}</div>`;
      })
      .join('')}`,
     )
     .join('')}`,
      'drawer',
    );
  }
  function pathPicker() {
    const count = data.devices.filter(C.hasTail).length;
    let online = tailState && Date.now() - tailTime < 180000;
    sheet(
      'path',
      tr('连接路径'),
      `<div class="path-summary">${icon('mesh', 34)}<div><h2>Tailscale</h2><p>${tr('{0} / {1} 台已配置跨地点地址', count, data.devices.length)}</p></div></div>
 ${button('compare', icon('devices', 18) + `${tr('本地与外出地址对照')}<span class="spacer"></span>` + icon('right', 14), 'choice compare-link')}
 <p class="explain">${tr('选择当前所在网络。本地点使用局域网地址，其他地点使用 Tailscale。查看地点只改变筛选范围。')}</p>
 ${['', ...groups]
   .map((g, i) => {
     const scope = { devices: data.devices.map((d) => C.select(d, g)), site: g };
     const usable = scope.devices.filter((d) => !C.blocked(scope, d)),
       held = data.devices.length - usable.length;
     const local = usable.filter((d) => !C.inTail(d)).length,
       checked = data.site === g || (data.site === null && g === groups[0]);
     return (
       (i === 1 ? `<h3>${tr('我在这个地点')}</h3>` : '') +
       button(
         'site',
         icon(g ? siteIcon(g) : 'globe', 22) +
           `<span><b>${esc(g || tr('外出 · 仅用 Tailscale'))}</b><small>${local ? tr('本地 ') + local + ' · ' : ''}Tailscale ${usable.length - local}${held ? tr(' · 暂停 ') + held : ''}</small></span><span class="spacer"></span><i class="radio">${checked ? icon('checkbox', 14) : ''}</i>`,
         'choice ' + (checked ? 'active' : ''),
         g,
       )
     );
   })
   .join('')}
 ${!preview && !data.demo ? `<div class="self-state"><span>${online ? stateText()[tailState] + ' · ' + clock(tailTime) : tr('本机客户端 · 未检查')}</span>${button('client', tr('检查本机'), 'small-link')}</div>` : ''}
 <p class="hint">${tr('请先在系统中连接 Tailscale。标签指选用的地址，不能证明隧道已连通。未配置目标时暂停连接。{0}', data.demo ? tr('演示不会连接设备。') : tr('多地或 Tailscale 清单会在重新打开页面或离开前台 3 分钟后回到外出模式。'))}</p>`,
    );
  }
  function pickGroups() {
    sheet(
      'groups',
      tr('查看地点'),
      `<p class="explain">${tr('这里只筛选列表，连接路径保持不变。')}</p>${['', ...groups]
        .map((g) =>
          button(
            'scope',
            icon(g ? siteIcon(g) : 'layers') +
              esc(g || tr('全部地点')) +
              '<span class="spacer"></span>' +
              data.devices.filter((d) => !g || d.group === g).length +
              (site === g ? icon('checkbox') : ''),
            'choice ' + (site === g ? 'active' : ''),
            g,
          ),
        )
        .join('')}`,
    );
  }

  function detail(id, history = '') {
    const d = lookup(id);
    if (!d) return close();
    const t = tally(d),
      main = entries(d),
      held = C.blocked(data, d);
    detailID = id;
    historyID = history && main.some((r) => r.s.id === history) ? history : d.services[0].id;
    const viewed = main.find((r) => r.s.id === historyID);
    sheet(
      'detail',
      d.name,
      `<div class="detail-art ${describe(d)[0]}"><span class="plate"></span>${model(d)}</div>
 <div class="detail-name"><h1>${esc(d.name)}</h1>
 ${button('favorite', icon('star', 19, d.favorite), 'square ' + (d.favorite ? 'active' : ''), id, d.favorite ? tr('移出常用') : tr('加入常用'))}</div>
 <p class="detail-summary">${tr('{0} · {1}/{2} 服务可达 {3}{4}', esc(d.group), t.ok, t.total, t.bad ? `<span class="bad"> ${tr('· {0} 异常', t.bad)}</span>` : '', data.demo ? tr('　演示') : '')}</p>
 <section class="path-card well">
   ${d.vpn ? `<div class="seg">${[false, true].map((v) => button('alternate', v ? C.paths[C.alternate(d)] : C.initial(d) ? 'Tailscale' : tr('局域网'), v === d.useVPN ? 'on' : '', v ? 'yes' : 'no')).join('')}</div>` : ''}
   <div class="path-line">${button('path', icon(pathIcon(d), 18) + esc(pathName(d)) + icon('down', 13), 'small-link')}
      <code class="crop" title="${esc(C.address(d))}">${esc(C.address(d))}</code>${iconBtn('copy-host', 'copy', tr('复制地址'), id)}</div>
   ${held ? `<p class="bad">${esc(held)}</p>` : ''}
 </section>
 <div class="section-head"><h2>${tr('连接入口')}</h2><span class="spacer"></span>
 ${button('check-device', icon(refreshTask ? 'stop' : 'refresh', 16) + (refreshTask ? tr('停止') : tr('检测全部')), 'small-link', id)}</div>
 <div class="well services">${main
   .map(({ s, last, status, tag }) => {
     const k = C.key(d, s),
       addr = s.kind.toUpperCase() + ' · ' + C.portOf(d, s) + s.path;
     return `<div class="service">
       ${button(
         'launch',
         glyph(d, s) +
           `<span class="svc-text"><b class="crop">${esc(C.label(s))} ${s === d.services[0] ? `<small>${tr('主')}</small>` : ''}</b>
       <code class="crop">${esc(addr)}</code>
       <small class="status ${status}">${tiny(tag + (status === 'ok' ? ' · ' + last.ms + ' ms' : ''))} ${last ? clock(last.date) : ''}</small></span>` +
           icon('arrow', 15),
         'svc-open',
         k,
       )}
       ${button('pin', icon('save', 16, s.pinned), 'square ' + (s.pinned ? 'pinned' : ''), k, s.pinned ? tr('取消固定') : tr('固定到首页'))}
       ${iconBtn('more', 'more', tr('更多操作 ') + C.label(s), k)}
      </div>`;
   })
   .join('')}</div>
 ${main
   .filter((e) => e.s.taskPath)
   .map((e) => taskCard(e, false))
   .join('')}
 <div class="section-head"><h2>${tr('连接记录')}</h2><span class="spacer"></span><select id="history" aria-label="${tr('查看入口历史')}">${options(Object.fromEntries(d.services.map((s) => [s.id, C.label(s)])), historyID)}</select></div>
 ${detailGraph(viewed)}
 <p class="hint">${tr('端口可达表示 TCP 建连成功。登录和服务内容需打开后确认。历史按连接路径独立保存。')}</p>
 ${
   !data.demo
     ? `<div class="bottom-actions">${button('edit', icon('edit', 17) + tr('编辑设备'), 'btn', d.id)}
 ${button('remove', tr('移除设备'), 'small-link danger', id)}</div>`
     : ''
 }`,
      'drawer',
    );
  }
  function detailGraph(e) {
    const list = e.series;
    if (!list.length) return `<div class="well chart hint">${tr('此路径的服务还没有记录。')}</div>`;
    const max = Math.max(1, ...list.map((i) => i.ms || 1));
    return `<div class="well chart"><code>${esc(C.target(e.d, e.s))}</code>
 <div class="graph">${[...list]
   .reverse()
   .map(
     (r) =>
       `<i class="${r.outcome === 'reachable' ? 'ok' : 'bad'}" style="height:${Math.max(7, ((r.ms || 0) / max) * 100)}%" title="${stamp(r.date) + ' · ' + (r.ms ? r.ms + ' ms' : C.outcomes[r.outcome])}"></i>`,
   )
   .join('')}</div>
 <small>${tr('最近 {0} 次 · {1} 次可达 · TCP 建连耗时', list.length, list.filter((r) => r.outcome === 'reachable').length)}</small></div>`;
  }
  function more(key) {
    const { d, s } = find(key);
    sheet(
      'more',
      C.label(s),
      `<p class="explain">${esc(d.name)} · ${pathName(d)} · ${esc(C.target(d, s))}</p>
 ${button('one', icon('graph') + tr('检测此入口'), 'choice', key)}
 ${button('copy', icon('copy') + (s.kind === 'ssh' ? tr('复制 SSH 命令') : tr('复制连接地址')), 'choice', key)}
 ${button('service-history', icon('clock') + tr('查看历史'), 'choice', key)}
 ${s.id !== d.services[0].id ? button('make-primary', icon('star') + tr('设为主入口'), 'choice', key) : ''}
 ${button('detail', icon('back') + tr('返回设备'), 'small-link', d.id)}`,
    );
  }
  async function copy(value) {
    if (showcase) return notify(tr('演示仅显示目标，不会连接设备。'));
    try {
      await navigator.clipboard.writeText(value);
      notify(tr('已复制到剪贴板'));
    } catch {
      sheet('text', tr('选中并复制'), `<input id="select-only" readonly value="${esc(value)}">`);
      $('#select-only').select();
    }
  }
  function confirmDialog(title, text, action, label, id = '', danger = false) {
    sheet(
      'confirm',
      title,
      `<p class="explain wrap">${esc(text)}</p><div class="bottom-actions">${button('close', tr('取消'), 'btn') + button(action, esc(label), 'btn ' + (danger ? 'destructive' : 'primary'), id)}</div>`,
    );
  }
  function transfer(key, confirmed = false) {
    const { d, s, hold } = find(key),
      target = C.target(d, s),
      href = C.url(d, s);
    if (hold) return pathPicker();
    if (showcase || data.demo) {
      sheet(
        'handoff',
        tr('演示 · 打开 ') + C.label(s),
        `<div class="handoff">${model(d)}<b>${esc(d.group + ' · ' + d.name)}</b><code>${esc(pathName(d) + ' · ' + target)}</code>
     <p>${tr('演示仅显示目标，不会连接设备。')}</p>${button('close', tr('知道了'), 'btn primary')}</div>`,
      );
      return;
    }
    if (!confirmed && s.kind !== 'https') {
      const web = s.kind === 'http';
      sheet(
        'handoff',
        web ? tr('此连接未加密') : tr('交给本机客户端'),
        `<p class="explain">${esc(d.group + ' · ' + d.name + ' · ' + pathName(d))}</p>
    <code class="well target">${esc(C.copyTarget(d, s))}</code>
    <p class="hint">${web ? tr('请只在可信网络打开，避免在未加密连接中提交敏感信息。') : tr('需要兼容的客户端。如果浏览器未能交接，可以复制连接信息。')}</p><div class="bottom-actions">
    ${button('copy', icon('copy', 16) + (s.kind === 'ssh' ? tr('复制命令') : tr('复制地址')), 'btn', key)}
    ${button('confirm-open', tr('继续打开') + icon('arrow', 16), 'btn primary', key)}</div>`,
      );
      return;
    }
    if (refreshTask || pending) return notify(tr('请稍后再打开入口'));
    if (s.kind.startsWith('http')) {
      const win = window.open('about:blank', '_blank');
      if (!win) return notify(tr('弹窗被拦截，请允许打开新标签页'));
      win.opener = null;
      win.location.replace(href);
      close();
    } else {
      const link = document.createElement('a');
      link.href = href;
      link.rel = 'noopener noreferrer';
      link.click();
      notify(tr('已请求系统打开。如无反应，请复制目标'));
    }
    commit('visit', { device: d.id, service: s.id });
  }
  function languageNames() {
    return { system: tr('跟随系统'), en: 'English', 'zh-Hans': '简体中文' };
  }
  function languageButton(inSettings = false) {
    const current = languageNames()[NetIsleText.preference];
    return inSettings
      ? button(
          'language',
          icon('globe', 21) +
            tr('语言') +
            '<span class="spacer"></span><small>' +
            current +
            '</small>' +
            icon('right', 15),
          'choice',
          'settings',
        )
      : button(
          'language',
          icon('globe', 15) + (isEnglish() ? 'EN' : '中文'),
          'language-switch',
          '',
          tr('语言'),
        );
  }
  function languageSheet(from) {
    sheet(
      'language',
      tr('语言'),
      '<div class="locale-options">' +
        Object.entries(languageNames())
          .map(
            ([id, label]) =>
              `<button type="button" class="choice ${id === NetIsleText.preference ? 'active' : ''}" ${attr('language-select', id)} lang="${id === 'system' ? NetIsleText.current() : id}" aria-pressed="${id === NetIsleText.preference}">${icon(id === NetIsleText.preference ? 'checkbox' : 'globe', 20)}${label}</button>`,
          )
          .join('') +
        '</div>',
      'language-dialog',
    );
    modal.dataset.langOrigin = from;
  }
  function selectLanguage(id) {
    const from = modal.dataset.langOrigin;
    const langBefore = NetIsleText.current();
    const saved = NetIsleText.choose(id);
    if (langBefore !== NetIsleText.current() && data.demo) {
      // These are fixed sample records only. Sites can reuse the same LAN address.
      const localized = C.example(false),
        sites = new Map();
      for (const d of data.devices) {
        const sample = localized.devices.find((item) => item.vpn === d.vpn && item.host === d.host);
        if (!sample) continue;
        sites.set(d.group, sample.group);
        d.name = sample.name;
        d.group = sample.group;
        const record = data.briefs?.find((r) => r.device === d.id),
          next = localized.briefs?.find((r) => r.device === sample.id);
        if (record && next) record.brief.title = next.brief.title;
      }
      data.site = sites.get(data.site) ?? data.site;
      site = sites.get(site) ?? site;
    }
    $('#toast').classList.remove('active');
    close();
    render();
    if (from === 'settings') settings();
    else $('.brand-row .language-switch')?.focus({ preventScroll: true });
    if (!saved) notify(tr('未能在浏览器中保存语言选择。'));
  }
  function settings() {
    sheet(
      'settings',
      tr('设置与清单'),
      `<div class="about">${logo()}<span class="tag">2.2.0</span></div>
 <p class="explain">${data.demo ? tr('使用独立示例，不读取真实设备。') : preview ? tr('离线浏览器 · 仅在本浏览器存储') : tr('本机控制台 · 仅在这台电脑存储')}</p>
 ${languageButton(true)}
 <button type="button" class="choice sound-option" ${attr('sounds')} role="switch" aria-checked="${NetIsleSounds.enabled()}" title="${tr('切换连接路径、保存设备和固定入口时播放轻声提示。')}">
   ${icon('speaker', 22)}${tr('操作音效')}<span class="spacer"></span><span aria-hidden="true" class="sound-slider"></span>
 </button>
 ${button('path', icon('mesh', 22) + `${tr('连接路径')}<span class="spacer"></span><small>` + esc(routeLabel()) + '</small>' + icon('right', 15), 'choice')}
 ${!preview && !data.demo ? `<label class="choice">${tr('{0}前台检测主入口', icon('clock'))}<span class="spacer"></span><select id="auto">${options({ 0: tr('关闭'), 30: tr('每 30 秒'), 60: tr('每分钟'), 120: tr('每 2 分钟') }, String(auto))}</select></label><p class="hint">${tr('限本窗口前台、当前筛选地点。关闭页面即停。请只在可信网络中启用。')}</p>` : ''}
 <h3>${tr('海岛背景')}</h3>
 <div class="seg theme">${Object.entries(themes())
   .map(([id, label]) => button('theme', label, theme === id ? 'on' : '', id))
   .join('')}</div>
 <div class="preview-scene"></div>
 <h3>${tr('设备清单')}</h3>
 ${!data.demo ? button('import', icon('download') + tr('导入清单'), 'choice') + button('export', icon('upload') + tr('导出给 iPhone'), 'choice') + button('clear', icon('trash') + tr('清除检测、任务快照与打开记录'), 'choice danger') : ''}
 ${button('demo', icon('layers') + (data.demo ? demoAction() : tr('体验演示网络')), 'choice')}
 <p class="hint">${showcase ? tr('此演示仅使用虚构设备，不读取或导出个人清单。') : tr('网页与 iPhone 可互相导入清单。设备地址、端口、固定入口随文件转移，当前地点、历史和最近打开记录各自保留。请妥善保存导出文件。')}</p>
 <p class="hint">${tr('单次 TCP 检测不登录设备。最近打开只记录交接请求，第三方应用中的实际连接需要单独确认。')}</p>`,
    );
  }
  function search() {
    sheet(
      'search',
      tr('快速查找'),
      `<label class="find">${icon('search')}<input id="palette" type="search" placeholder="${tr('全部地点 · 输入设备、主机名或服务')}" aria-label="${tr('搜索全部地点')}" autocomplete="off"></label><div id="search-list"></div>`,
      'palette',
    );
    suggestions('');
    $('#palette').focus();
  }
  function suggestions(term) {
    paletteIndex = 0;
    const q = term.toLowerCase().trim();
    const matches = (...fields) => fields.join(' ').toLowerCase().includes(q);
    let devices = data.devices.filter((d) =>
      matches(d.group, d.name, d.host, d.vpn, pathName(d), C.hardware[d.hardware]),
    );
    let services = all.filter(
      ({ d, s }) => matches(C.label(s), s.kind, s.port, s.tailPort, s.path, d.name, d.group) && (q || s.pinned),
    );
    const drows = devices.map((d) =>
      button(
        'detail',
        model(d) +
          `<span><b class="crop">${esc(d.name)}</b><small class="crop">${esc(d.group + ' · ' + C.address(d))}</small></span><span class="spacer"></span>${icon('right', 14)}`,
        'quick',
        d.id,
      ),
    );
    const srows = services.map(({ d, s }) =>
      button(
        'launch',
        glyph(d, s) +
          `<span><b class="crop">${esc(C.label(s))}</b><small class="crop">${esc(d.name + ' · ' + d.group + ' · ' + pathName(d))}</small></span><span class="spacer"></span>${icon('arrow', 14)}`,
        'quick',
        C.key(d, s),
      ),
    );
    $('#search-list').innerHTML =
      [...srows.slice(0, 4), ...drows, ...srows.slice(4)].join('') ||
      `<p class="hint">${tr('没有匹配的结果。')}</p>`;
    $('#search-list button')?.classList.add('highlight');
  }

  function edit(device) {
    if (showcase) return notify(tr('此演示仅使用虚构设备，不读取或导出个人清单。'));
    if (data.demo)
      return confirmDialog(
        tr('添加自己的设备'),
        tr('退出演示后，会恢复原有设备清单。'),
        'exit-new',
        tr('退出演示并添加'),
      );
    editID = device?.id || '';
    draft = device
      ? structuredClone(device)
      : {
          id: C.uuid(),
          name: '',
          hardware: 'nas',
          group: site || groups[0] || tr('家中'),
          host: '',
          vpn: '',
          useVPN: false,
          favorite: true,
          services: [C.service('https', 5001, 'DSM')],
        };
    function input(field, label, hint, max = 253) {
      return `<label>${label}<input name="${field}" value="${esc(draft[field])}" placeholder="${esc(hint)}" maxlength="${max}" ${field === 'vpn' ? '' : 'required'} ${field === 'group' ? 'list="places"' : ''}></label>`;
    }
    sheet(
      'editor',
      device ? tr('编辑设备') : tr('添加设备'),
      `<form id="editor" autocomplete="off">
 <div class="fields"><label>${tr('设备类型')}<select name="hardware">${options(C.hardware, draft.hardware)}</select></label>
 ${input('group', tr('地点'), tr('家中、办公室、工作室'), 16)}
 </div>
 <datalist id="places">${[...new Set(groups.concat([tr('家中'), tr('办公室'), tr('工作室')]))].map((g) => `<option value="${esc(g)}"></option>`).join('')}</datalist>
 ${input('name', tr('设备名称'), tr('例如 港湾 NAS'), 32)}
 <label class="check-field"><input name="favorite" type="checkbox" ${draft.favorite ? 'checked' : ''}>${tr('加入常用设备')}</label>
 <h3>${tr('连接路径')}</h3>
 ${input('host', tr('主地址'), tr('局域网 IP、主机名或独立 Tailscale 地址'))}
 <label class="check-field"><input name="hostRole" type="checkbox" ${draft.hostRole ? 'checked' : ''}>${tr('主地址用的是 MagicDNS 短名称')}</label>
 ${input('vpn', tr('第二个地址（可选）'), tr('Tailscale IP 或完整 MagicDNS 名称'))}
 <div class="fields"><label>${tr('路径类型')}<select name="vpnRole">${options({ '': tr('根据地址识别'), tailscale: 'Tailscale', subnet: tr('子网路由'), backup: tr('其他备用地址') }, draft.vpnRole || '')}</select></label>
 <label class="check-field"><input type="checkbox" name="useVPN" ${draft.useVPN ? 'checked' : ''}>${tr('优先用第二地址')}</label></div>
 <p class="hint">${tr('完整 .ts.net 和 Tailscale IP 会自动识别。第二地址用短名称时请选择 Tailscale。重叠子网请设置独立地址。')}</p>
 <h3>${tr('服务入口')}</h3><div id="services"></div>
 <div class="actions">${button('add-service', icon('plus', 16) + tr('添加入口'), 'small-link')}</div>
 <p class="hint">${tr('仅填写你管理的设备。请勿在名称和路径中输入密码或令牌。')}</p>
 <div class="form-end"><span id="invalid" role="alert"></span>${button('close', tr('取消'), 'btn')}<button class="btn primary" type="submit">${tr('保存')}</button></div>
 </form>`,
      'drawer editor',
    );
    serviceFields();
  }
  function serviceFields() {
    $('#services').innerHTML = draft.services
      .map(
        (
          s,
          i,
        ) => `<fieldset data-service="${s.id}"><div class="inline-title">${i === 0 ? tr('主入口') : tr('其他入口 ') + i}<span class="spacer"></span>
 ${i ? iconBtn('delete-svc', 'trash', tr('移除该入口'), s.id) : ''}</div>
 <div class="fields"><label>${tr('协议')}<select name="kind">${options(C.protocols, s.kind)}</select></label>
 <label>${tr('入口名称')}<input name="title" value="${esc(s.title)}" maxlength="24" placeholder="${esc(C.protocols[s.kind])}"></label></div>
 <div class="fields"><label>${tr('端口')}<input required name="port" type="number" min="1" max="65535" value="${s.port || ''}"></label>
 <label>${tr('Tailscale 端口')}<input type="number" name="tailPort" min="1" max="65535" value="${s.tailPort ?? ''}" placeholder="${tr('同左边')}"></label></div>
 ${['https', 'http', 'smb'].includes(s.kind) ? `<label>${tr('路径')}<input name="path" value="${esc(s.path)}" maxlength="256" placeholder="${tr('可选，如 /admin')}"></label>` : ''}
 ${s.kind === 'https' ? `<label>${tr('只读任务 JSON 路径')}<input name="taskPath" value="${esc(s.taskPath)}" maxlength="256" placeholder="${tr('可选，如 /isle/task.json')}"></label>` : ''}
 <label class="check-field"><input name="pinned" type="checkbox" ${s.pinned ? 'checked' : ''}>${tr('固定到首页')}</label>
 </fieldset>`,
      )
      .join('');
    $('[data-do="add-service"]').disabled = draft.services.length >= 8;
  }
  function collect() {
    const form = $('#editor'),
      f = form.elements;
    for (let k of ['name', 'hardware', 'group', 'host', 'vpn']) draft[k] = f[k].value.trim();
    draft.favorite = f.favorite.checked;
    draft.useVPN = f.useVPN.checked;
    draft.hostRole = f.hostRole.checked ? 'tailscale' : undefined;
    draft.vpnRole = f.vpnRole.value || undefined;
    for (const field of $$('fieldset', form)) {
      let s = draft.services.find((s) => s.id === field.dataset.service),
        fields = field.elements;
      s.kind = fields.kind.value;
      s.port = Number(fields.port.value);
      s.tailPort = fields.tailPort.value ? Number(fields.tailPort.value) : undefined;
      s.title = fields.title.value.trim();
      s.path = fields.path?.value.trim() || '';
      s.pinned = fields.pinned.checked;
      s.taskPath = fields.taskPath?.value.trim() || undefined;
    }
  }
  async function saveForm(e) {
    e.preventDefault();
    if (reloadRequired) return notify(tr('路径或清单已更新，请刷新后再编辑'));
    try {
      collect();
      const d = C.validateDevice(draft);
      const next = editID ? data.devices.map((z) => (z.id === editID ? d : z)) : data.devices.concat([d]);
      C.clean({ devices: next, site: data.site });
      const savedCue = NetIsleSounds.prepare('confirm');
      if (await save({ devices: next, site: data.site })) {
        savedCue();
        if (site && site !== d.group) site = d.group;
        close();
        query = '';
        filter = 'all';
        kind = '';
        render();
        if (editID) detail(d.id);
        notify(editID ? tr('设备已更新') : tr('已添加 ') + d.name);
      }
    } catch (e) {
      $('#invalid').textContent = e.message;
    }
  }
  async function review(file) {
    try {
      if (!file) return;
      if (file.size > 1048576) throw Error(tr('请选择不超过 1 MB 的 JSON 文件'));
      loaded = C.review(JSON.parse((await file.text()).replace(/^\ufeff/, '')), data.devices);
      if (!loaded.length) throw Error(tr('清单与本机一致，没有要更新的条目'));
      choices = new Set(loaded.filter((d) => !lookup(d.id)).map((d) => d.id));
      sheet(
        'import',
        tr('确认导入'),
        `<p class="explain">${tr('已跳过相同记录。只默认选中新增设备，更新项需逐台勾选。更新会替换原入口，已改动的入口历史会清除。')}</p>
   <div class="section-head"><h2 id="howmany">${tr('已选 {0} 台', choices.size)}</h2><span class="spacer"></span>${button('toggle', tr('全选或取消新增'), 'small-link')}</div>
   ${loaded
     .map(
       (
         d,
       ) => `<label class="import-item"><input type="checkbox" class="pick" value="${d.id}" ${choices.has(d.id) ? 'checked' : ''}>
     <span>${
       lookup(d.id)
         ? `<small class="bad">${tr('更新 · 原有 {0}', esc(lookup(d.id).name))}</small><code>${tr('原路径 {0}', esc([d.host, lookup(d.id).vpn].filter(Boolean).join(' · ')))}</code><small>${esc(
             lookup(d.id)
               .services.map((s) => C.label(s) + ' ' + s.port)
               .join(' · '),
           )}</small>`
         : ''
     }<b>${esc(d.group + ' · ' + d.name)}</b><code>${esc(d.host)}</code>
     ${d.vpn ? `<code>${C.paths[C.alternate(d)]} · ${esc(d.vpn)}</code>` : ''}
     <small>${esc(d.services.map((s) => (s.pinned ? '★ ' : '') + C.label(s) + ' ' + s.kind.toUpperCase() + ' ' + s.port + (s.tailPort ? ' / ' + s.tailPort : '') + s.path + (s.taskPath ? tr(' · 任务 ') + s.taskPath : '')).join(' · '))}</small></span></label>`,
     )
     .join('')}
    <div class="form-end">${button('close', tr('取消'), 'btn') + button('import-now', tr('导入所选'), 'btn primary')}</div>`,
        'drawer',
      );
      syncChoices();
    } catch (e) {
      notify(e instanceof SyntaxError ? tr('文件不是有效的 JSON') : e.message);
    }
  }
  function syncChoices() {
    choices = new Set($$('.pick:checked').map((x) => x.value));
    $('#howmany').textContent = tr('已选 {0} 台', choices.size);
    $('[data-do=import-now]').disabled = choices.size === 0;
  }
  function download() {
    const json = JSON.stringify({ version: 2, devices: data.devices }, null, 2),
      blob = new Blob([json], { type: 'application/json' });
    if (blob.size > 1048576) return notify(tr('清单超过 1 MB，请缩短部分路径。'));
    let a = document.createElement('a');
    a.href = URL.createObjectURL(blob);
    a.download = tr('网屿设备清单.json');
    document.body.appendChild(a);
    a.click();
    a.remove();
    setTimeout(() => URL.revokeObjectURL(a.href), 9000);
    close();
  }
  async function check(requested, quiet = false) {
    if (refreshTask) {
      if (!quiet) refreshTask.abort();
      return;
    }
    if (pending) return;
    if (data.demo) return notify(tr('演示网络使用示例数据，不连接设备'));
    if (preview) return notify(tr('离线版不能检测端口，请从「打开网屿.command」运行本机控制台'));
    const eligible = requested.filter((r) => r && !r.hold);
    if (!eligible.length) {
      lastCheck = Date.now();
      return quiet ? undefined : notify(tr('当前路径没有可检测的入口'));
    }
    refreshTask = new AbortController();
    render();
    if (sheetName === 'detail') detail(detailID, historyID);
    try {
      const result = await api(
        'check',
        { revision: data.revision, entries: eligible.map((r) => C.key(r.d, r.s)) },
        refreshTask.signal,
      );
      data = actual = result;
      announce();
      if (!quiet)
        notify(
          tr('已检测 {0} 个入口', eligible.length) +
            (requested.length > eligible.length
              ? tr(' · 跳过 {0} 个', requested.length - eligible.length)
              : ''),
        );
    } catch (e) {
      if (e.name === 'AbortError') {
        notify(tr('已停止本次检测'));
        try {
          data = actual = await api('state');
        } catch {}
      } else {
        auto = 0;
        notify(e.message);
      }
    } finally {
      refreshTask = null;
      lastCheck = Date.now();
      render();
      if (sheetName === 'detail') detail(detailID, historyID);
    }
  }
  async function act(el) {
    const { do: action, id } = el.dataset;
    if (!data || el.disabled) return;
    if (showcase && ['new','edit','exit-new','import','import-now','export','download','copy','copy-host'].includes(action))
      return notify(tr('此演示仅使用虚构设备，不读取或导出个人清单。'));
    if (reloadRequired && !data.demo && action !== 'close')
      return notify(tr('路径已过期，请刷新以核对最新清单'));
    if (!data.demo && remoteRevision > actual.revision && action !== 'close') {
      receiveChanges();
      return notify(tr('正在同步本机清单，请稍后再操作'));
    }
    if (
      !data.demo &&
      mustResume &&
      ['launch', 'check', 'check-device', 'one', 'get-brief', 'confirm-open', 'copy', 'copy-host'].includes(
        action,
      )
    ) {
      tick();
      return notify(tr('请核对当前连接路径后再继续'));
    }
    try {
      switch (action) {
        case 'nav':
          nav(id);
          break;
        case 'scope':
          nav(page, id);
          break;
        case 'groups':
          pickGroups();
          break;
        case 'language':
          languageSheet(id);
          break;
        case 'language-select':
          selectLanguage(id);
          break;
        case 'settings':
          settings();
          break;
        case 'demo':
          toggleDemo();
          break;
        case 'close':
          close();
          break;
        case 'path':
          pathPicker();
          break;
        case 'compare':
          compareRoutes();
          break;
        case 'client':
          el.disabled = true;
          el.textContent = tr('读取中…');
          try {
            const reply = await api('client');
            tailState = reply.client;
            tailTime = Date.now();
            render();
            if (sheetName === 'path') pathPicker();
          } finally {
            el.disabled = false;
          }
          break;
        case 'sounds':
          NetIsleSounds.setEnabled(!NetIsleSounds.enabled());
          el.setAttribute('aria-checked', String(NetIsleSounds.enabled()));
          break;
        case 'site': {
          const changed = data.site !== id;
          const cue = changed ? NetIsleSounds.prepare('switch') : null;
          const next = C.place({ devices: data.devices }, id);
          if (await save(next)) {
            cue?.();
            close();
            notify(id ? tr('当前地点 · ') + id : tr('外出 · 仅用 Tailscale'));
          }
          break;
        }
        case 'theme':
          theme = id;
          try {
            localStorage.setItem(showcase ? 'isle.demo.theme' : 'isle.theme', theme);
          } catch {}
          mood();
          $$('.theme button').forEach((item) => item.classList.toggle('on', item.dataset.id === id));
          break;
        case 'swap':
          swap = !swap;
          render();
          break;
        case 'view':
          display = id;
          render();
          break;
        case 'filter-go':
          nav('devices');
          filter = id;
          render();
          break;
        case 'filter':
          filter = id;
          render();
          break;
        case 'events':
          events = id;
          render();
          break;
        case 'reset-filter':
          query = '';
          kind = '';
          filter = 'all';
          render();
          break;
        case 'detail':
          detail(id);
          break;
        case 'search':
          search();
          break;
        case 'tasks':
          tasks();
          break;
        case 'brief': {
          if (preview || data.demo) return notify(tr('请在完整控制台中使用真实清单'));
          const { d, s, hold } = find(id);
          if (hold) return pathPicker();
          confirmDialog(
            tr('读取任务摘要？'),
            d.group +
              ' · ' +
              d.name +
              ' · ' +
              pathName(d) +
              '\n' +
              C.taskURL(d, s) +
              tr('\n仅读取此 HTTPS 地址的一份 JSON，不提交登录信息。'),
            'get-brief',
            tr('仅本次读取'),
            id,
          );
          break;
        }
        case 'get-brief': {
          if (data.demo || preview || pending || refreshTask) break;
          const { d, s } = find(id);
          el.disabled = true;
          el.textContent = tr('读取中…');
          if (await commit('brief', { device: d.id, service: s.id })) {
            if (sheetName === 'confirm') detail(d.id, s.id);
            notify(tr('已读取任务摘要'));
          } else {
            el.disabled = false;
            el.textContent = tr('重试');
          }
          break;
        }
        case 'check':
          await check(rows);
          break;
        case 'check-device':
          await check(entries(lookup(id)));
          break;
        case 'one': {
          let e = find(id);
          detail(e.d.id, e.s.id);
          await check([e]);
          break;
        }
        case 'more':
          more(id);
          break;
        case 'service-history': {
          const { d, s } = find(id);
          detail(d.id, s.id);
          $('.chart').scrollIntoView({ block: 'center' });
          break;
        }
        case 'favorite':
          if (await mutate(id, (d) => (d.favorite = !d.favorite))) detail(id, historyID);
          break;
        case 'alternate': {
          let d = lookup(detailID),
            proposed = { ...d, useVPN: id === 'yes' },
            why = C.blocked(data, proposed);
          if (why) {
            pathPicker();
            notify(why);
            break;
          }
          if (d.useVPN === proposed.useVPN) break;
          const cue = NetIsleSounds.prepare('switch');
          if (await mutate(detailID, (d) => (d.useVPN = proposed.useVPN))) {
            cue();
            detail(detailID, historyID);
          }
          break;
        }
        case 'pin': {
          const { d, s } = find(id);
          const cue = NetIsleSounds.prepare('confirm');
          if (await mutate(d.id, (item) => (item.services.find((q) => q.id === s.id).pinned = !s.pinned))) {
            cue();
            const offset = modal.scrollTop;
            detail(d.id, historyID);
            modal.scrollTop = offset;
            notify(s.pinned ? tr('已取消固定') : tr('已固定到首页'));
          }
          break;
        }
        case 'make-primary': {
          const { d, s } = find(id);
          const cue = NetIsleSounds.prepare('confirm');
          if (
            await mutate(d.id, (item) => {
              item.services = [s, ...item.services.filter((p) => p.id !== s.id)];
            })
          ) {
            cue();
            detail(d.id);
          }
          break;
        }
        case 'copy-host':
          await copy(C.address(lookup(id)));
          break;
        case 'copy': {
          const { d, s } = find(id);
          await copy(C.copyTarget(d, s));
          break;
        }
        case 'launch':
          transfer(id);
          break;
        case 'confirm-open':
          transfer(id, true);
          break;
        case 'new':
          edit();
          break;
        case 'exit-new':
          if (!pending && !refreshTask) {
            toggleDemo();
            edit();
          }
          break;
        case 'edit':
          edit(lookup(id));
          break;
        case 'add-service':
          collect();
          if (draft.services.length < 8) {
            draft.services.push(C.service('ssh'));
            serviceFields();
            $$('fieldset').at(-1).scrollIntoView({ block: 'center' });
          }
          break;
        case 'delete-svc':
          collect();
          draft.services = draft.services.filter((s) => s.id !== id);
          serviceFields();
          break;
        case 'remove':
          confirmDialog(
            tr('移除 ') + lookup(id).name + tr('？'),
            tr('只从本机清单移除设备及其历史，设备本身不受影响。'),
            'remove-now',
            tr('移除'),
            id,
            true,
          );
          break;
        case 'remove-now':
          if (await save({ devices: data.devices.filter((d) => d.id !== id), site: data.site })) {
            close();
            notify(tr('已移除设备'));
          }
          break;
        case 'clear':
          confirmDialog(
            tr('清空本机记录？'),
            tr('会清除全部检测、任务快照与最近打开记录，设备清单和固定入口保留。'),
            'clear-now',
            tr('清空'),
            '',
            true,
          );
          break;
        case 'clear-now':
          if (await commit('clear', {})) {
            close();
            notify(tr('记录已清空'));
          }
          break;
        case 'import':
          $('#importer').value = '';
          $('#importer').click();
          break;
        case 'toggle': {
          const boxes = $$('.pick').filter((item) => !lookup(item.value));
          const check = !boxes.every((item) => item.checked);
          boxes.forEach((item) => (item.checked = check));
          syncChoices();
          break;
        }
        case 'import-now': {
          const additions = loaded.filter((d) => choices.has(d.id)),
            updates = additions.filter((d) => lookup(d.id));
          const added = additions
            .filter((d) => !lookup(d.id))
            .map((d) => (data.site === null ? d : C.select(d, data.site)));
          const next = data.devices.map((d) => updates.find((q) => q.id === d.id) || d).concat(added);
          if (additions.length && (await save({ devices: next, site: data.site }))) {
            reset();
            notify(tr('已导入 {0} 台设备', additions.length));
          }
          break;
        }
        case 'export':
          confirmDialog(
            tr('导出设备清单？'),
            tr('明文文件包含主机地址和服务端口，请只保存到可信位置。'),
            'download',
            tr('导出'),
          );
          break;
        case 'download':
          download();
          break;
      }
    } catch (e) {
      notify(e.message);
    }
  }
  document.addEventListener('click', (ev) => {
    const el = ev.target.closest('button[data-do]');
    if (el) {
      act(el);
      return;
    }
    if (ev.target === modal) {
      const r = modal.getBoundingClientRect();
      if (ev.clientX < r.left || ev.clientX > r.right || ev.clientY < r.top || ev.clientY > r.bottom) close();
    }
  });
  modal.addEventListener('cancel', (ev) => {
    ev.preventDefault();
    close();
  });
  document.addEventListener('submit', (ev) => {
    if (ev.target.id === 'editor') saveForm(ev);
  });
  document.addEventListener('input', (ev) => {
    const el = ev.target;
    if (el.id === 'device-find') {
      query = el.value;
      $('#library-content').innerHTML = libraryBody();
    }
    if (el.id === 'palette') suggestions(el.value);
  });
  document.addEventListener('change', (ev) => {
    const el = ev.target;
    if (el.id === 'importer' && !showcase) review(el.files[0]);
    if (el.classList.contains('pick')) syncChoices();
    if (el.id === 'device-kind') {
      kind = el.value;
      render();
    }
    if (el.id === 'history') {
      const offset = modal.scrollTop;
      detail(detailID, el.value);
      modal.scrollTop = offset;
    }
    if (el.id === 'auto') {
      auto = Number(el.value);
      lastCheck = Date.now();
      notify(auto ? tr('仅在本窗口前台检测主入口') : tr('已关闭前台检测'));
    }
    if (el.name === 'kind') {
      collect();
      let s = draft.services.find((s) => s.id === el.closest('fieldset').dataset.service);
      s.port = C.ports[s.kind];
      s.path = '';
      s.title = '';
      s.tailPort = undefined;
      s.taskPath = undefined;
      serviceFields();
    }
    if (el.name === 'hardware' && !editID && draft.services.length === 1) {
      collect();
      let spec = {
        nas: ['https', 5001, 'DSM'],
        server: ['ssh'],
        tower: ['rdp'],
        monitor: ['rdp'],
        mac: ['vnc'],
        laptop: ['vnc'],
      }[el.value] || ['https'];
      draft.services = [C.service(...spec)];
      serviceFields();
    }
  });
  document.addEventListener('keydown', (ev) => {
    if (!data) return;
    if ((ev.ctrlKey || ev.metaKey) && ev.key.toLowerCase() === 'k' && data.devices.length) {
      ev.preventDefault();
      if (!modal.open) search();
    }
    if (
      sheetName === 'search' &&
      ['ArrowUp', 'ArrowDown', 'Enter'].includes(ev.key) &&
      ev.target.id === 'palette'
    ) {
      const list = $$('#search-list button');
      if (!list.length) return;
      ev.preventDefault();
      if (ev.key === 'Enter') return list[paletteIndex].click();
      list[paletteIndex].classList.remove('highlight');
      paletteIndex = (paletteIndex + (ev.key === 'ArrowDown' ? 1 : -1) + list.length) % list.length;
      list[paletteIndex].classList.add('highlight');
      list[paletteIndex].scrollIntoView({ block: 'nearest' });
    }
  });
  function tick() {
    mood();
    if (!data || data.demo || document.hidden || pending || refreshTask || reloadRequired) return;
    if (remoteRevision > actual.revision) {
      receiveChanges();
      return;
    }
    if (mustResume) {
      resume();
      return;
    }
    if (['detail', 'tasks'].includes(sheetName) && !data.demo) {
      const staleTasks = $$('[data-sampled]', modal).some((card) => {
        const age = Date.now() - Number(card.dataset.sampled);
        return Number(card.dataset.fresh) !== Number(age >= 0 && age < 180000);
      });
      if (staleTasks && sheetName === 'tasks') tasks();
      if (staleTasks && sheetName === 'detail') {
        let offset = modal.scrollTop;
        detail(detailID, historyID);
        modal.scrollTop = offset;
      }
    }
    const stale = all.some(
      (e) =>
        e.last &&
        ['ok', 'bad'].includes(e.status) &&
        (Date.now() - e.last.date >= 180000 || Date.now() < e.last.date),
    );
    if (stale || (tailState && Date.now() - tailTime >= 180000)) {
      if (tailState && Date.now() - tailTime >= 180000) tailState = null;
      render();
      if (sheetName === 'detail') {
        let offset = modal.scrollTop;
        detail(detailID, historyID);
        modal.scrollTop = offset;
      }
      if (sheetName === 'path') pathPicker();
    }
    if (!modal.open && auto && Date.now() - lastCheck >= auto * 1000)
      check(
        rows.filter((e) => e.d.services[0] === e.s),
        true,
      );
  }
  async function resume() {
    if (pending || refreshTask || !data || data.demo) return;
    mustResume = false;
    if (!C.needsAway(data)) return;
    auto = 0;
    if (sheetName && !['editor', 'import'].includes(sheetName)) close();
    const next = C.place({ devices: data.devices }, '');
    if (await save(next)) notify(tr('已回到外出模式 · 仅用 Tailscale'));
    else {
      reloadRequired = true;
      notify(tr('路径已过期，请刷新以核对最新清单'));
    }
  }
  setInterval(tick, 3000);
  document.addEventListener('visibilitychange', () => {
    if (document.hidden) {
      hiddenAt = Date.now();
      refreshTask?.abort();
    } else {
      if (hiddenAt && (Date.now() - hiddenAt >= 180000 || Date.now() < hiddenAt)) mustResume = true;
      hiddenAt = 0;
      tick();
    }
  });
  async function start() {
    try {
      if (showcase) data = C.example();
      else if (preview) {
        try {
          const local = JSON.parse(localStorage.getItem(storageKey));
          if (local) actual = { ...local, ...C.clean(local) };
        } catch {}
        data = actual.devices.length ? actual : C.example();
      } else data = actual = await api('state');
      if (C.needsAway(data)) await resume();
      render();
    } catch (err) {
      root.innerHTML = empty(
        'alert',
        tr('未能打开本机控制台'),
        err.message + tr('。请重新启动「打开网屿」后刷新。'),
      );
    }
  }
  start();
})();
