// Shared by cards.html and overlay.html: reads z4_stream.js (written by lua/z4dd.lua) every
// 200 ms and keeps the last good state if a read fails. Names come from weapons.js (z4Data).
//   window.rmState = {"active":true,"weapons":[{"id":"0301","type":3,"item":1,"name":..,
//     "power":..,"trait":"heavy"},{..}],"slot":1,"interval":30000,"remaining":12345,"running":true,
//     "scene":"play","rolls":3,"shuffles":0}   (shuffles: weapons changed by the Card Key)
(function () {
  var params = new URLSearchParams(location.search);
  var lang = (params.get('lang') || 'zh').toLowerCase().split('-')[0];
  if (['zh', 'ja', 'en'].indexOf(lang) < 0) lang = 'en';
  document.documentElement.lang = lang === 'zh' ? 'zh-Hant' : lang;

  var data = window.z4Data || { types: {}, ui: {}, weapons: {} };
  var ui = data.ui[lang] || data.ui.en || {};

  // Weapon traits (TRAITS in z4dd.lua): the badge has the weapon's color in the game; an element
  // trait also replaces the element icon
  var TRAITS = {
    heavy:    { color: '#c48bff', en: 'Heavy',    ja: 'ヘビー',     zh: '重型' },
    swift:    { color: '#5cf07f', en: 'Swift',    ja: '高速',       zh: '高速' },
    rapid:    { color: '#ffffff', en: 'Rapid',    ja: '連射',       zh: '連射' },
    wild:     { color: '#ff86cf', en: 'Wild',     ja: '乱射',       zh: '亂射' },
    fire:     { color: '#ff7a4d', en: 'Fire',     ja: '炎属性',     zh: '火屬性', element: 'Fire' },
    ice:      { color: '#7fd4ff', en: 'Ice',      ja: '氷属性',     zh: '冰屬性', element: 'Ice' },
    thunder:  { color: '#ffe23d', en: 'Thunder',  ja: '雷属性',     zh: '雷屬性', element: 'Thunder' },
    // from 2.0
    rgb:      { color: '#ff5fa2', en: 'RGB',      ja: 'RGB',        zh: 'RGB' },
    homing:   { color: '#5cf07f', en: 'Homing',   ja: 'ホーミング', zh: '追蹤' },
    triple:   { color: '#ffa04a', en: 'Triple',   ja: 'トリプル',   zh: '三重' },
    wave:     { color: '#45efd8', en: 'Wave',     ja: 'ウェーブ',   zh: '劍氣' },
    gemini:   { color: '#ff6b78', en: 'Gemini',   ja: 'ジェミニ',   zh: '雙子' },
    spin:     { color: '#c6f54a', en: 'Spin',     ja: 'スピン',     zh: '迴旋' },
    giant:    { color: '#ffce45', en: 'Giant',    ja: 'ジャイアント', zh: '巨大' },
    orbit:    { color: '#8f9cff', en: 'Orbit',    ja: 'オービット', zh: '環繞' },
    barrier:  { color: '#74c2ff', en: 'Barrier',  ja: 'バリア',     zh: '護盾' },
    reflect:  { color: '#dcecff', en: 'Reflect',  ja: 'リフレクト', zh: '反射' },
    recoil:   { color: '#ff8248', en: 'Recoil',   ja: 'リコイル',   zh: '擊退' },
    carpet:   { color: '#e67cff', en: 'Carpet',   ja: 'カーペット', zh: '魔毯' },
  };
  function elementOf(w) {
    var d = data.weapons[w.id], t = TRAITS[w.trait];
    var name = (t && t.element) || (d && d.element);
    return name && data.elements ? data.elements[name] : null;
  }

  var Z4 = {
    params: params,
    lang: lang,
    ui: function (key) { return ui[key] || (data.ui.en || {})[key] || key; },
    flag: function (name, dflt) {              // ?name=0/false/no -> false
      var v = params.get(name);
      if (v === null) return dflt;
      return !/^(0|false|no|off)$/i.test(v);
    },
    weaponName: function (w) {
      var d = data.weapons[w.id];
      return (d && (d[lang] || d.en)) || w.name || w.id;
    },
    weaponPower: function (w) {
      var d = data.weapons[w.id];
      return w.power || (d && d.power) || '';     // w.power includes the trait
    },
    element: function (w) {                    // '' when none
      var e = elementOf(w);
      return e ? (e[lang] || e.en) : '';
    },
    elementIcon: function (w) {                // 'img/elements/fire.png' or ''
      var e = elementOf(w);
      return e && e.icon ? 'img/elements/' + e.icon + '.png' : '';
    },
    trait: function (w) {                      // '' when none
      var t = TRAITS[w.trait];
      if (w.trait === 'rapid' && w.type === 7) return { en: 'Rapid', ja: '連撃', zh: '連擊' }[lang];  // blades
      return t ? t[lang] : '';
    },
    traitColor: function (w) { var t = TRAITS[w.trait]; return t ? t.color : ''; },
    source: function (w) {                     // the enemy/object the weapon comes from
      var d = data.weapons[w.id];
      if (!d) return '';
      return d['source_' + lang] || d.source_en || '';   // ja/zh, else English
    },
    typeName: function (t) {
      var d = data.types[String(t)];
      return (d && (d[lang] || d.en)) || '';
    },
    picture: function (w, animated) {
      return 'img/weapons/' + w.id + (animated ? '.webp' : '.png');
    },
    state: { active: false },
    loadedAt: 0,
    onState: null,                             // called after every successful read
  };

  // Countdown between reads: count on with the wall clock, but never count up again unless
  // a new roll restarted it (each read can be a little "younger" than the wall clock).
  var shownLeft = null, shownRolls = null;
  Z4.remaining = function () {
    var s = Z4.state;
    if (!s.active) { shownLeft = null; return 0; }
    var max = s.interval || 30000;
    var left = s.remaining - (s.running ? performance.now() - Z4.loadedAt : 0);
    left = Math.max(0, Math.min(max, left));
    if (shownLeft !== null && s.rolls === shownRolls && s.running) left = Math.min(left, shownLeft);
    shownLeft = left;
    shownRolls = s.rolls;
    return left;
  };

  var ver = 0;
  function reload() {
    window.rmState = undefined;
    var el = document.createElement('script');
    el.src = 'z4_stream.js?v=' + (++ver);
    el.onload = function () {
      if (window.rmState !== undefined) {
        Z4.state = window.rmState;
        Z4.loadedAt = performance.now();
        if (Z4.onState) Z4.onState(Z4.state);
      }
      el.remove();
    };
    el.onerror = function () { el.remove(); };
    document.head.appendChild(el);
  }
  Z4.start = function () { reload(); setInterval(reload, 200); };

  window.Z4 = Z4;
})();
