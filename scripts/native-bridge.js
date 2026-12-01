/* Native iOS shell bridge. No-op in Safari / Playwright unless window.webkit.messageHandlers.wonder exists
   (or the native app injects window.__WONDER_NATIVE__). Polyfills speech, talk-back, notifications,
   and URL opening so the existing web app can use the more reliable native APIs. */
(function (root) {
  'use strict';

  function hasHandler() {
    try {
      return !!(root.webkit && root.webkit.messageHandlers && root.webkit.messageHandlers.wonder);
    } catch (e) { return false; }
  }

  var native = hasHandler() || !!root.__WONDER_NATIVE__;
  var pendingPerm = [];
  var notifPerm = 'default';
  var listening = false;
  var ttsUtterance = null;

  function send(msg) {
    if (!hasHandler()) return false;
    try { root.webkit.messageHandlers.wonder.postMessage(msg); return true; }
    catch (e) { return false; }
  }

  root.WonderNative = {
    available: native,
    version: (root.__WONDER_NATIVE_VERSION__ || '1.0'),
    send: send,
    haptic: function (style) { if (native) send({ type: 'haptic', style: style || 'light' }); },
    permission: function () { return notifPerm; }
  };

  var eventQueue = [];
  var speechRec = { onstart: null, onresult: null, onerror: null, onend: null, continuous: false, lang: 'en-US' };

  function fireSpeech(type, ev) {
    if (type === 'start' && speechRec.onstart) speechRec.onstart(ev);
    if (type === 'result' && speechRec.onresult) speechRec.onresult(ev);
    if (type === 'error' && speechRec.onerror) speechRec.onerror(ev);
    if (type === 'end' && speechRec.onend) speechRec.onend(ev);
  }

  function makeResultEvent(text, isFinal) {
    var alt = [{ transcript: text, confidence: 0.9 }];
    var res = { 0: alt[0], length: 1, isFinal: isFinal, item: function () { return alt[0]; } };
    var results = { 0: res, length: 1, resultIndex: 0 };
    results.item = function (i) { return results[i]; };
    return { resultIndex: 0, results: results };
  }

  function NativeSpeechRecognition() {
    this.lang = 'en-US';
    this.interimResults = true;
    this.continuous = false;
    this.maxAlternatives = 1;
    this.onstart = null;
    this.onresult = null;
    this.onerror = null;
    this.onend = null;
    this.onaudiostart = null;
    this.onaudioend = null;
    this.onsoundstart = null;
    this.onsoundend = null;
    this.onspeechstart = null;
    this.onspeechend = null;
    this.onnomatch = null;
  }
  NativeSpeechRecognition.prototype.start = function () {
    speechRec = this;
    listening = true;
    send({ type: 'speech.start', continuous: !!this.continuous, lang: this.lang || 'en-US' });
  };
  NativeSpeechRecognition.prototype.stop = function () {
    listening = false;
    send({ type: 'speech.stop' });
  };
  NativeSpeechRecognition.prototype.abort = function () {
    listening = false;
    send({ type: 'speech.stop' });
  };

  function NativeUtterance(text) {
    this.text = text;
    this.voice = null;
    this.rate = 1;
    this.pitch = 1;
    this.lang = 'en-US';
    this.onstart = null;
    this.onend = null;
    this.onerror = null;
    this.onboundary = null;
    this.volume = 1;
  }

  var synthSpeaking = false;
  var nativeSynth = {
    get speaking() { return synthSpeaking; },
    get pending() { return false; },
    get paused() { return false; },
    speak: function (u) {
      ttsUtterance = u;
      synthSpeaking = true;
      send({ type: 'tts.speak', text: u && u.text || '', rate: (u && u.rate) || 1, pitch: (u && u.pitch) || 1, lang: (u && u.lang) || 'en-US' });
    },
    cancel: function () {
      synthSpeaking = false;
      send({ type: 'tts.stop' });
    },
    pause: function () {},
    resume: function () {},
    getVoices: function () {
      return [{ name: 'Samantha', lang: 'en-US', localService: true, default: true, voiceURI: 'Samantha' }];
    },
    addEventListener: function (type, fn) {
      if (type === 'voiceschanged' && typeof fn === 'function') setTimeout(fn, 0);
    },
    removeEventListener: function () {},
    onvoiceschanged: null
  };

  function trySet(obj, key, value) {
    try { obj[key] = value; if (obj[key] === value) return true; } catch (e) {}
    try {
      Object.defineProperty(obj, key, { configurable: true, enumerable: true, writable: true, value: value });
      return obj[key] === value;
    } catch (e2) { return false; }
  }

  function installPolyfills() {
    if (!native) return;
    trySet(root, 'SpeechRecognition', NativeSpeechRecognition);
    trySet(root, 'webkitSpeechRecognition', NativeSpeechRecognition);
    trySet(root, 'SpeechSynthesisUtterance', NativeUtterance);
    trySet(root, 'speechSynthesis', nativeSynth);

    // Service workers don't run for file:// inside WKWebView. Stub so app.js boot doesn't toast an error.
    try {
      if (root.navigator && root.navigator.serviceWorker && typeof root.navigator.serviceWorker.register === 'function') {
        root.navigator.serviceWorker.register = function () { return Promise.resolve(null); };
        root.navigator.serviceWorker.ready = Promise.resolve(null);
      }
    } catch (e) {}

    var Notif = function (title, opts) {
      opts = opts || {};
      send({ type: 'notify.now', title: title, body: opts.body || '', tag: opts.tag || 'wonder' });
    };
    Notif.requestPermission = function () {
      return new Promise(function (resolve) {
        pendingPerm.push(resolve);
        send({ type: 'notify.request' });
        // Don't hang forever if the native side never answers.
        setTimeout(function () {
          if (pendingPerm.indexOf(resolve) >= 0) {
            pendingPerm = pendingPerm.filter(function (r) { return r !== resolve; });
            resolve(notifPerm);
          }
        }, 15000);
      });
    };
    Object.defineProperty(Notif, 'permission', { get: function () { return notifPerm; } });
    root.Notification = Notif;
  }

  root.__wonderNativeEvent = function (ev) {
    ev = ev || {};
    var type = ev.type || '';
    if (type === 'speech.start') {
      listening = true;
      fireSpeech('start', ev);
    } else if (type === 'speech.interim') {
      fireSpeech('result', makeResultEvent(ev.text || '', false));
    } else if (type === 'speech.result') {
      fireSpeech('result', makeResultEvent(ev.text || '', true));
    } else if (type === 'speech.error') {
      fireSpeech('error', { error: ev.error || 'error' });
    } else if (type === 'speech.end') {
      listening = false;
      fireSpeech('end', ev);
    } else if (type === 'tts.start') {
      synthSpeaking = true;
      if (ttsUtterance && ttsUtterance.onstart) ttsUtterance.onstart(ev);
      else if (talkFinish) mouthStart(ev.text || '');
    } else if (type === 'tts.word') {
      if (ttsUtterance && ttsUtterance.onboundary) {
        ttsUtterance.onboundary({ name: 'word', charIndex: ev.start || 0, charLength: Math.max(0, (ev.end || 0) - (ev.start || 0)) });
      }
    } else if (type === 'tts.end') {
      synthSpeaking = false;
      var u = ttsUtterance;
      ttsUtterance = null;
      if (u && ev.cancelled && u.onerror) { try { u.onerror({ error: 'canceled' }); } catch (e) {} }
      else if (u && u.onend) { try { u.onend(ev); } catch (e2) {} }
      if (talkFinish) talkFinish({ spoke: !ev.cancelled, cancelled: !!ev.cancelled });
    } else if (type === 'notify.permission') {
      notifPerm = ev.status || (ev.granted ? 'granted' : 'denied');
      var resolvers = pendingPerm; pendingPerm = [];
      resolvers.forEach(function (r) { try { r(notifPerm); } catch (e) {} });
      var label = root.document && root.document.getElementById('notifState');
      if (label) {
        label.textContent = notifPerm === 'granted' ? 'Allowed' : notifPerm === 'denied' ? 'Blocked in Settings' : 'Not decided yet';
      }
    } else if (type === 'notify.fired' || type === 'notify.tapped') {
      // If JS already fired the same reminder, WonderApp.onAlarm is idempotent enough (timer already removed).
      if (root.WonderNative && ev.foreground && type === 'notify.fired') {
        // Already in the app; JS setTimeout may also fire. Skip extra say() here.
      }
    } else if (type === 'ready') {
      /* ack */
    }
    eventQueue.push(ev);
    if (eventQueue.length > 50) eventQueue.shift();
  };

  var talkFinish = null;
  function mouthStart(text) {
    if (!root.PPFace) return;
    PPFace.onVoice('speak_start', { text: text });
    var ms = Math.max(600, Math.min(20000, String(text).length * 70));
    var n = Math.max(8, Math.round(ms / 20)), env = [];
    for (var i = 0; i < n; i++) env.push(Math.round((0.25 + 0.7 * Math.abs(Math.sin(i / 3.2))) * 100) / 100);
    PPFace.onVoice('mouth', { env: env, frameMs: 20, ms: ms, text: text });
  }
  function mouthDone() { if (root.PPFace) PPFace.onVoice('speak_done', {}); }

  function hookTalk() {
    if (!native || !root.WonderTalk || root.WonderTalk.__nativeHooked) return;
    root.WonderTalk.__nativeHooked = true;
    if (root.speechSynthesis === nativeSynth) return;
    var origStop = root.WonderTalk.stop.bind(root.WonderTalk);
    root.WonderTalk.stop = function () {
      send({ type: 'tts.stop' });
      if (talkFinish) { var f = talkFinish; talkFinish = null; f({ spoke: false, cancelled: true }); }
      mouthDone();
      return origStop();
    };
    root.WonderTalk.speak = function (text, opts) {
      opts = opts || {};
      text = String(text || '').replace(/\s+/g, ' ').trim();
      if (!text) return Promise.resolve({ spoke: false });
      if (!root.WonderTalk.enabled && !opts.force) return Promise.resolve({ spoke: false, muted: true });
      origStop();
      send({ type: 'tts.speak', text: text, rate: 1.02, pitch: 1, lang: (opts.lang || 'en-US') });
      mouthStart(text);
      return new Promise(function (resolve) {
        var done = false;
        talkFinish = function (info) {
          if (done) return; done = true; talkFinish = null; mouthDone(); resolve(info || { spoke: true });
        };
        setTimeout(function () {
          if (!done) talkFinish({ spoke: false, error: 'timeout' });
        }, Math.max(8000, text.length * 120 + 2000));
      });
    };
    root.WonderTalk.available = function () { return true; };
  }

  function hookSkills() {
    hookTalk();
    if (!native || !root.WonderSkills) return;
    if (root.WonderSkills.__nativeHooked) return;
    root.WonderSkills.__nativeHooked = true;
    var origOpen = root.WonderSkills.openUrl;
    root.WonderSkills.openUrl = function (url) {
      if (send({ type: 'open', url: String(url || '') })) return true;
      return origOpen ? origOpen(url) : false;
    };
    var origSchedule = root.WonderSkills.schedule;
    root.WonderSkills.schedule = function (kind, label, ms, id) {
      var t = origSchedule(kind, label, ms, id);
      var body = (kind === 'timer')
        ? ('Your ' + (t.label || 'timer') + ' is up.')
        : ('Reminder: ' + (t.label || 'it’s time.'));
      send({ type: 'notify.schedule', id: t.id, title: 'Wonder Assistant', body: body, at: t.at, interval: Math.max(1, (ms || 0) / 1000) });
      if (notifPerm !== 'granted') send({ type: 'notify.request' });
      return t;
    };
    var origCancel = root.WonderSkills.cancel;
    root.WonderSkills.cancel = function (id) {
      send({ type: 'notify.cancel', id: id });
      return origCancel(id);
    };
  }

  function tweakUI() {
    if (!native || !root.document) return;
    try { root.document.documentElement.classList.add('standalone', 'wonder-native'); } catch (e) {}
    var banner = root.document.getElementById('installBanner');
    if (banner) banner.classList.add('hidden');

    var sub = root.document.getElementById('hdrSub');
    if (sub) sub.textContent = 'iPhone app · Chat · Voice';

    var install = root.document.getElementById('installCard');
    if (install) {
      install.querySelector('.ctitle').textContent = 'This is the iPhone app';
      var p = install.querySelector('p.muted');
      if (p) p.textContent = 'You’re running the native Wonder Assistant app, sideloaded with a free Apple ID. Refresh the signing in AltStore or Sideloadly at least every 7 days so it stays trusted.';
      var ol = install.querySelector('ol');
      if (ol) {
        ol.innerHTML = '<li>Keep <b>AltStore</b> or <b>Sideloadly</b> on a computer you can reach, and refresh this app before the 7-day signing expires.</li>' +
          '<li>On iOS 16 or later, turn on <b>Developer Mode</b> (Settings → Privacy &amp; Security) if iPhone asks for it.</li>' +
          '<li>If iPhone says the developer is untrusted, open <b>Settings → General → VPN &amp; Device Management</b> and trust your Apple ID.</li>' +
          '<li>The Safari Home Screen web app still works if you ever want a copy that doesn’t need refreshing.</li>';
      }
    }

    var limits = root.document.getElementById('limitsCard');
    if (limits) {
      var intro = limits.querySelector('p.muted');
      if (intro) intro.textContent = 'This is a native iPhone app, but Apple still blocks some of the things the Android app can do. I’m honest about that.';
      var lis = limits.querySelectorAll('ul li');
      // Keep the same structure so tests that run *without* the native flag still see the PWA wording.
      // With the native flag, update reminder wording and keep wake-word / system-settings limits.
      if (lis && lis.length >= 4) {
        lis[1].innerHTML = '<b>No always-on wake word.</b> iOS doesn’t let a sideloaded app listen for “Hey Wonder” in the background. Tap the mic, or keep a conversation going while this app is open.';
        lis[2].innerHTML = '<b>I can’t read your notifications</b> or what’s on another app’s screen. Apple doesn’t give this app that access.';
        lis[3].innerHTML = 'Reminders and timers use <b>local notifications</b>, so they can still fire after you leave the app (allow notifications when asked). I still can’t change system settings or control other apps.';
      }
    }

    var about = root.document.getElementById('aboutTxt');
    if (about) about.textContent = 'Wonder Assistant for iPhone 1.0 — the native app (web layer 1.1) you sideload with a free Apple ID. Your chats, memory and API keys stay on this device, encrypted.';

    var reminderHint = root.document.querySelector('#tab-assistant p.muted.small');
    // There may be several; update the timers blurb if present.
    var paras = root.document.querySelectorAll('#tab-assistant p.muted');
    paras.forEach(function (el) {
      if (/Timers and reminders/.test(el.textContent)) {
        el.textContent = 'Timers and reminders fire while Wonder Assistant is open, and also as a notification after you leave, if you allow notifications.';
      }
    });
  }

  function hookHaptics() {
    if (!native) return;
    function bump(style) { send({ type: 'haptic', style: style || 'light' }); }
    function on(id, ev, style) {
      var el = root.document.getElementById(id);
      if (el) el.addEventListener(ev || 'click', function () { bump(style); });
    }
    on('mic', 'click', 'medium');
    on('aiMic', 'click', 'medium');
    on('notifAsk', 'click', 'selection');
    if (root.WonderVoice && !root.WonderVoice.__nativeHaptic) {
      var bind = root.WonderVoice.bind;
      // WonderVoice.bind already called by app.js; wrap onStart via event instead.
      root.WonderVoice.__nativeHaptic = true;
    }
    var origAlarm = root.WonderApp && root.WonderApp.onAlarm;
    if (origAlarm && !root.WonderApp.__nativeHooked) {
      root.WonderApp.__nativeHooked = true;
      root.WonderApp.onAlarm = function (t) {
        bump('success');
        return origAlarm(t);
      };
    }
  }

  function onReady() {
    hookSkills();
    tweakUI();
    hookHaptics();
    if (native) {
      send({ type: 'ready' });
      send({ type: 'notify.status' });
    }
  }

  installPolyfills();

  if (root.document && root.document.readyState === 'loading') {
    root.document.addEventListener('DOMContentLoaded', onReady);
  } else if (root.document) {
    onReady();
  } else {
    root.addEventListener && root.addEventListener('load', onReady);
  }

  // app.js defines WonderApp during boot, a tick later than DOMContentLoaded.
  var tries = 0;
  var iv = setInterval(function () {
    tries++;
    hookSkills();
    hookHaptics();
    if ((root.WonderApp && root.WonderSkills) || tries > 40) clearInterval(iv);
  }, 200);
})(typeof window !== 'undefined' ? window : this);
