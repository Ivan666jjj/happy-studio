(function () {
  'use strict';

  var input = document.getElementById('ideaInput');
  var send = document.getElementById('ideaSend');
  var hint = document.getElementById('promptHint');
  var promo = document.getElementById('promo');
  var video = document.getElementById('promoVideo');
  var chips = Array.prototype.slice.call(document.querySelectorAll('#ideaChips .chip'));

  function setPicked(node) {
    chips.forEach(function (c) { c.classList.toggle('is-picked', c === node); });
  }

  function goToPromo() {
    if (input && !input.value.trim()) {
      input.value = '夏天，海边，一场告别演出';
    }
    if (hint) {
      hint.textContent = '演示页面：在真实 App 里，点下生成后会依次跑完剧本、主题曲、美术与镜头 ↓';
    }
    if (video) {
      try { video.muted = false; } catch (e) {}
      var p = video.play && video.play();
      if (p && typeof p.catch === 'function') p.catch(function () {});
    }
    if (promo && promo.scrollIntoView) {
      promo.scrollIntoView({ behavior: 'smooth', block: 'start' });
    }
  }

  chips.forEach(function (chip) {
    chip.addEventListener('click', function () {
      if (input) {
        input.value = chip.textContent.trim();
        input.focus();
      }
      setPicked(chip);
      if (hint) hint.textContent = '点右侧箭头 ↓ 看看这句话在宣传片里变成了什么';
    });
  });

  if (send) send.addEventListener('click', function (e) { e.preventDefault(); goToPromo(); });

  if (input) {
    input.addEventListener('input', function () { setPicked(null); });
    input.addEventListener('keydown', function (e) {
      if (e.key === 'Enter' && (e.metaKey || e.ctrlKey)) {
        e.preventDefault();
        goToPromo();
      }
    });
  }
})();
