'use strict';
// Decode our two short mono samples on demand. No autoplay or third-party requests.
const NetIsleSounds = (() => {
  const preference = document.documentElement.dataset.showcase === 'true'
    ? 'isle.demo.interfaceSounds' : 'isle.interfaceSounds';
  const buffers = new Map();
  let enabled = true, context, active, last = -Infinity, generation = 0;
  try { enabled = localStorage.getItem(preference) !== 'off'; } catch {}

  function stop() {
    generation++;
    if (active) {
      try { active.stop(); } catch {}
      active = null;
    }
  }

  // Call inside a user gesture. Muting, hiding the tab, or a failed save cancels feedback.
  function prepare(name) {
    const noop = () => {};
    if (!enabled || document.hidden || !['switch', 'confirm'].includes(name)) return noop;
    try {
      const Context = window.AudioContext || window.webkitAudioContext;
      if (!Context) return noop;
      context ??= new Context();
      if (context.state !== 'running') context.resume().catch(noop);
      const ticket = ++generation;
      const start = performance.now();
      if (!buffers.has(name)) {
        const load = async () => {
          let bytes;
          const data = window.ISLE_ASSETS?.[name];
          if (data) {
            bytes = Uint8Array.from(atob(data.split(',')[1]), (c) => c.charCodeAt(0)).buffer;
          } else {
            if (location.protocol === 'file:') return null;
            const response = await fetch('assets/' + name + '.wav', { mode: 'same-origin', redirect: 'error' });
            if (!response.ok) return null;
            bytes = await response.arrayBuffer();
          }
          return context.decodeAudioData(bytes);
        };
        buffers.set(name, load().catch(() => { buffers.delete(name); return null; }));
      }
      const ready = buffers.get(name);
      return () => {
        ready.then((buffer) => {
          const now = performance.now();
          if (!buffer || !enabled || document.hidden || ticket !== generation || context.state !== 'running' ||
              now - last < 350 || now - start > 1200) return;
          last = now;
          const source = context.createBufferSource();
          active = source;
          source.buffer = buffer;
          source.connect(context.destination);
          source.onended = () => { source.disconnect(); if (active === source) active = null; };
          source.start();
        }).catch(noop);
      };
    } catch { return noop; }
  }

  function setEnabled(value) {
    enabled = !!value;
    stop();
    try { localStorage.setItem(preference, enabled ? 'on' : 'off'); } catch {}
    if (enabled) prepare('switch')();
  }
  document.addEventListener('visibilitychange', () => { if (document.hidden) stop(); });
  window.addEventListener('pagehide', stop);
  return { enabled: () => enabled, setEnabled, prepare };
})();
