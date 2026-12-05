/* iOS PilotNative + PPVault. Installed only inside the native shell (or a test prompt mock).
   In a plain browser / Playwright without a mock, this file is a no-op so assets/mock.js can drive the UI. */
(function (root) {
  'use strict';
  function hasWonder() {
    try {
      return !!(root.__WONDER_NATIVE__ || root.__WONDER_PROMPT_BRIDGE__ ||
        (root.webkit && root.webkit.messageHandlers && root.webkit.messageHandlers.wonder));
    } catch (e) { return false; }
  }
  if (!hasWonder()) {
    root.WonderNative = { available: false, version: '1.2' };
    return;
  }

  function call(name, args) {
    var payload = JSON.stringify({ name: String(name || ''), args: args || [] });
    var raw;
    try { raw = root.prompt(payload, 'wonder-native'); } catch (e) { return undefined; }
    if (raw == null || raw === '') return undefined;
    try {
      var o = JSON.parse(raw);
      if (o && Object.prototype.hasOwnProperty.call(o, 'v')) return o.v;
      return o;
    } catch (e2) { return raw; }
  }

  root.PilotNative = new Proxy({}, {
    get: function (_, name) {
      if (name === 'then' || name === 'toJSON' || name === '$$typeof' || name === 'prototype') return undefined;
      if (typeof name !== 'string') return undefined;
      return function () { return call(name, Array.prototype.slice.call(arguments)); };
    }
  });

  root.PPVault = {
    seal: function (k, v) { return call('_vaultSeal', [String(k), String(v)]); },
    open: function (k, v) { return call('_vaultOpen', [String(k), String(v)]); }
  };

  root.WonderNative = { available: true, version: '1.2', parity: '2.13' };

  function tweak() {
    try { root.document.documentElement.classList.add('standalone', 'wonder-native', 'wonder-ios'); } catch (e) {}
    var setup = root.document.getElementById('tab-setup');
    if (setup && !root.document.getElementById('iosLimitsCard')) {
      var card = root.document.createElement('div');
      card.className = 'card limits';
      card.id = 'iosLimitsCard';
      card.innerHTML = '<div class="ctitle">On this iPhone</div>' +
        '<p class="muted small">This is the same Wonder Assistant you know from Android, running as a real iPhone app. A few things Apple does not allow — I will never pretend a broken button works.</p>' +
        '<ul>' +
        '<li><b>No control of other apps or system settings.</b> I cannot flip Wi-Fi, Focus, brightness of the whole phone, or tap inside another app. I can hand off a Siri Shortcut you already made, or walk you through it.</li>' +
        '<li><b>No always-on wake word.</b> On iOS 16 or later, say <b>“Hey Siri, ask Wonder Assistant”</b>. On every iPhone, tap the mic or keep talking while this app is open.</li>' +
        '<li><b>I cannot read your notifications</b> or another app’s screen.</li>' +
        '<li>Timers and reminders use <b>local notifications</b> and the Reminders app, so they can still fire after you leave (allow notifications when asked).</li>' +
        '<li>Refresh this app in <b>AltStore or Sideloadly</b> at least every 7 days so the free Apple ID signature stays valid.</li>' +
        '</ul>';
      var first = setup.querySelector('.card');
      if (first && first.parentNode) first.parentNode.insertBefore(card, first);
      else setup.insertBefore(card, setup.firstChild);
    }
    var upd = root.document.querySelector('#tab-setup .card p.muted.small');
    var notes = root.document.querySelectorAll('#tab-setup p.muted.small');
    notes.forEach(function (el) {
      if (/Updates come from Wonder Assistant/.test(el.textContent)) {
        el.textContent = 'This iPhone app is sideloaded. When a new IPA is published, download it and refresh the install in AltStore or Sideloadly. I will not silently replace myself the way the Android app can.';
      }
    });
    var sub = root.document.getElementById('hdrSub');
    if (sub && /Monitor/.test(sub.textContent)) sub.textContent = 'iPhone · Monitor · Voice';
  }

  if (root.document && root.document.readyState === 'loading') {
    root.document.addEventListener('DOMContentLoaded', tweak);
  } else if (root.document) {
    tweak();
  }
})(typeof window !== 'undefined' ? window : this);
