(function () {
  'use strict';
  try {
    var h = location.hostname;
    if (location.protocol === 'file:' || h === 'localhost' || h === '127.0.0.1' || h === '[::1]') return;
    var ENDPOINT = 'https://ymy-ai-guide.pages.dev/api/hit';
    var send = function (payload) {
      try {
        fetch(ENDPOINT, {
          method: 'POST', mode: 'cors', credentials: 'omit', keepalive: true,
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify(payload)
        }).catch(function () {});
      } catch (e) {}
    };
    var pv = function () { send({ s: 'happy', p: location.pathname + location.search }); };
    if ('requestIdleCallback' in window) requestIdleCallback(pv, { timeout: 3000 });
    else addEventListener('load', pv, { once: true });
    document.addEventListener('click', function (e) {
      var a = e.target && e.target.closest && e.target.closest('a[href]');
      if (!a) return;
      var href = (a.getAttribute('href') || '').toLowerCase();
      if (href.indexOf('.dmg') === -1 && href.indexOf('.exe') === -1) return;
      send({ s: 'happy', t: 'download', k: href.indexOf('.dmg') !== -1 ? 'mac' : 'win' });
    }, true);
  } catch (e) {}
})();
