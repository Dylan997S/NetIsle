'use strict';
const icon = (() => {
  const shapes = {
    speaker: 'M3 9h4l5-4v14l-5-4H3z M16 8.5c2.2 2.1 2.2 4.9 0 7 M19 5.5c4 3.8 4 9.2 0 13',
    home: 'M3 10 12 3l9 7v10a1 1 0 0 1-1 1h-5v-7H9v7H4a1 1 0 0 1-1-1Z',
    grid: 'M4 3h5a1 1 0 0 1 1 1v5a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1m11 0h5a1 1 0 0 1 1 1v5a1 1 0 0 1-1 1h-5a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1M4 14h5a1 1 0 0 1 1 1v5a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1v-5a1 1 0 0 1 1-1m11 0h5a1 1 0 0 1 1 1v5a1 1 0 0 1-1 1h-5a1 1 0 0 1-1-1v-5a1 1 0 0 1 1-1',
    devices:
      'M12.5 16H4a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h14a2 2 0 0 1 2 2v2M7 20h5m-2-4v4m6-10h5a1 1 0 0 1 1 1v9a1 1 0 0 1-1 1h-5a1 1 0 0 1-1-1v-9a1 1 0 0 1 1-1m2.5 8h.01',
    globe: 'M2 12a10 10 0 1 0 20 0 10 10 0 1 0-20 0M2 12h20M12 2c-6 6-6 14 0 20M12 2c6 6 6 14 0 20',
    map: 'M3 5.5 9 3l6 2.5L21 3v15l-6 2.5L9 18l-6 2.5z M9 3v15m6-12.5v15',
    graph: 'M2 13h4L10 3l4 18 3-8h5',
    box: 'm12 2 9 5v10l-9 5-9-5V7zM3 7l9 5 9-5m-9 5v10M7.5 4.5l9 5',
    work: 'M4 21V4a1 1 0 0 1 1-1h10a1 1 0 0 1 1 1v17m-14 0h20m-6-11h4v11M8 7h.5m3 0h.5M8 11h.5m3 0h.5M8 15h.5m3 0h.5',
    pin: 'M12 22S4 14.5 4 10a8 8 0 1 1 16 0c0 4.5-8 12-8 12M9 10a3 3 0 1 0 6 0 3 3 0 0 0-6 0',
    gear: 'M9 3 10 1.9h4L15 4l2 .9 2.2-.5 2.2 3.5-1.2 2 .3 2.1 1.6 1.8-1.4 4-2.4.1-1.5 1.3-.4 2.2-4 .9-1.6-1.8-2-.6-2 .8-3.1-3 .9-2.2L3 13.6 1.9 12l.9-4 2.3-.6 1.4-1.5L6.4 4 9 3M8.3 12a3.7 3.7 0 1 0 7.4 0 3.7 3.7 0 1 0-7.4 0',
    settings:
      'M3 6h9m5 0h4M3 12h3m5 0h10M3 18h11m5 0h2M12 6a2.5 2.5 0 1 0 5 0 2.5 2.5 0 1 0-5 0M6 12a2.5 2.5 0 1 0 5 0 2.5 2.5 0 1 0-5 0M14 18a2.5 2.5 0 1 0 5 0 2.5 2.5 0 1 0-5 0',
    search: 'M3 10.4a7.4 7.4 0 1 0 14.8 0 7.4 7.4 0 1 0-14.8 0M16 16l5 5',
    more: 'M5 12h.1M12 12h.1M19 12h.1',
    refresh: 'M20 9a8.5 8.5 0 1 0 .2 5.4M20 3v6h-6',
    stop: 'M5 5h14v14H5z',
    arrow: 'M5 19 19 5M7 5h12v12',
    right: 'm9 5 7 7-7 7',
    down: 'm5 9 7 7 7-7',
    plus: 'M4 12h16M12 4v16',
    close: 'M5 5l14 14M5 19 19 5',
    list: 'M3 5h1m4 0h13M3 12h1m4 0h13M3 19h1m4 0h13',
    alert: 'M12 9v4.5m0 3.1v.1m-1.8-13a2.1 2.1 0 0 1 3.6 0l8.1 14a2 2 0 0 1-1.8 3H3.9a2 2 0 0 1-1.8-3Z',
    clock: 'M12 6v6l4 2M2.5 12a9.5 9.5 0 1 0 19 0 9.5 9.5 0 0 0-19 0',
    history: 'M3 10a9 9 0 1 1 1.4 7M3 4v6h6m3-4v6l3.5 2.5',
    checkbox: 'M4 12l5 5L20 6',
    star: 'm12 2.7 3 5.9 6.7 1-4.9 4.6 1.2 6.6-6-3.1-6 3.1 1.2-6.6-4.9-4.6 6.7-1Z',
    save: 'M5 3h14v18l-7-5-7 5Z',
    link: 'M10 14a5 5 0 0 0 7 0l3-3a5 5 0 1 0-7-7l-1 1m2 5a5 5 0 0 0-7 0l-3 3a5 5 0 1 0 7 7l1-1',
    smb: 'M2 7a2 2 0 0 1 2-2h5l2 2h9a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2zM2 10h20',
    rdp: 'M4 4h16a2 2 0 0 1 2 2v9a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2M12 17v4m-4 0h8',
    vnc: 'M9 15H4a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2h12a2 2 0 0 1 2 2v4M9 9h13v12H9Z',
    ssh: 'M3 5l7 7-7 7m10-1h8',
    wifi: 'M2 8a16 16 0 0 1 20 0M5 12a11 11 0 0 1 14 0m-11 4a6 6 0 0 1 8 0m-4 3h.1',
    upload: 'M3 15v5h18v-5M12 3v13M7 8l5-5 5 5',
    download: 'M3 15v5h18v-5M12 3v13m-5-5 5 5 5-5',
    copy: 'M9 8h10a2 2 0 0 1 2 2v10a1 1 0 0 1-1 1H10a2 2 0 0 1-2-2V9a1 1 0 0 1 1-1M4 16H3V4a1 1 0 0 1 1-1h11v1',
    swap: 'M3 7h17l-4-4m5 14H4l4 4',
    edit: 'M3 21l1-5L17 3l4 4-13 13zm11-15 4 4',
    trash: 'M3 6h18m-12 0V3h6v3M5 6l1 15h12l1-15m-9 4v7m4-7v7',
    exit: 'M10 4H3v16h7m-1-8h12m-5-5 5 5-5 5',
    back: 'M20 12H4m7-7-7 7 7 7',
    layers: 'M12 3 2 8l10 5 10-5zM2 12l10 5 10-5M2 16l10 5 10-5',
    info: 'M12 11v6m0-10v.2M2 12a10 10 0 1 0 20 0 10 10 0 1 0-20 0',
  };
  return function icon(name = 'grid', size = 19, filled = false) {
    const mesh = Array.from(
      { length: 9 },
      (_, i) =>
        `<circle cx="${3.8 + 8.2 * (i % 3)}" cy="${3.8 + 8.2 * Math.floor(i / 3)}" r="3.13" fill="currentColor" stroke="none" opacity="${[3, 4, 5, 7].includes(i) ? 1 : 0.3}"/>`,
    ).join('');
    return `<svg class="ico i-${name}" width="${size}" height="${size}" viewBox="0 0 24 24" fill="${filled ? 'currentColor' : 'none'}" stroke="currentColor" stroke-width="${name === 'more' ? 3 : 1.75}" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${name === 'mesh' ? mesh : `<path d="${shapes[name] || shapes.grid}"/>`}</svg>`;
  };
})();
