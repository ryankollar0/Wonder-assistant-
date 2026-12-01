// Native prompt-bridge: ios-bridge.js takes over PilotNative, mock.js stays out.
const { test, expect } = require('@playwright/test');

async function installBridge(page) {
  await page.addInitScript(() => {
    window.__WONDER_PROMPT_BRIDGE__ = true;
    window.__pilotCalls = [];
    window.prompt = function (msg, def) {
      if (def !== 'wonder-native') return null;
      const req = JSON.parse(msg);
      window.__pilotCalls.push({ name: req.name, args: req.args });
      let v = null;
      const name = req.name;
      if (name === 'version') v = '1.1';
      else if (name === 'status') {
        v = JSON.stringify({
          battery: { pct: 80, charging: false, status: 3, plugged: 0, health: 2 },
          storage: { total: 64e9, free: 20e9 },
          memory: { total: 6e9, avail: 2e9, low: false },
          cpu: { cores: 6, abi: 'arm64', freqMhz: [] },
          network: { type: 'wifi', validated: true, wifiOn: true },
          device: { maker: 'Apple', model: 'iPhone', android: 'iOS 17', ios: '17', locale: 'en-US', screen: '1170x2532', dpi: 460 },
          controls: { volume: { media: { cur: 7, max: 15 }, ring: { cur: 5, max: 7 }, alarm: { cur: 6, max: 7 }, notification: { cur: 4, max: 7 }, call: { cur: 4, max: 5 } }, torch: false, hasTorch: true, brightness: 180, autoBrightness: false, rotationLocked: false, ringer: 'normal', dnd: false },
          grants: { mic: true, contacts: true, call: true, sms: false, usage: false, writeSettings: false, dnd: false, a11y: false, a11yRunning: false, notifListener: false, speechAvailable: true, tts: true }
        });
      } else if (name === 'uiPrefs') v = JSON.stringify({ systemDark: true, fontScale: 1, textZoom: 100 });
      else if (name === 'settingsAll' || name === 'settingsPatch') v = '{}';
      else if (name === 'cloudState' || name === 'cloudConfig') {
        v = JSON.stringify({
          on: false, hasKey: false, keyHint: '', base: 'https://api.openai.com/v1', model: 'gpt-4o-mini',
          provider: 'openai', protocol: 'openai', stream: true, tools: true, ground: false, usable: false,
          presets: [
            { id: 'xai', label: 'xAI Grok', base: 'https://api.x.ai/v1', model: 'grok-4.7', keyAt: 'console.x.ai' },
            { id: 'openai', label: 'OpenAI', base: 'https://api.openai.com/v1', model: 'gpt-4o-mini', keyAt: 'platform.openai.com' },
            { id: 'anthropic', label: 'Anthropic Claude', base: 'https://api.anthropic.com/v1', model: 'claude-sonnet-5-5', keyAt: 'console.anthropic.com' },
            { id: 'gemini', label: 'Google Gemini', base: '', model: '', keyAt: '' },
            { id: 'openrouter', label: 'OpenRouter', base: '', model: '', keyAt: '' },
            { id: 'custom', label: 'Other (OpenAI-compatible)', base: '', model: '', keyAt: '' }
          ]
        });
      } else if (name === 'llmState' || name === 'llmInfo') {
        v = JSON.stringify({
          models: [
            { id: 'qwen3-4b', name: 'Qwen3 4B (Q4_K_M)', bytes: 2497280256, sha256: '7485fe6f11af29433bc51cab58009521f205840f5b4ae3a32fa7f92e8534fdf5', ready: false, kind: 'chat' },
            { id: 'qwen3-1.7b', name: 'Qwen3 1.7B (Q4_K_M)', bytes: 1282439264, sha256: 'd2387ca2dbfee2ffabce7120d3770dadca0b293052bc2f0e138fdc940d9bc7b5', ready: false, kind: 'chat' },
            { id: 'smolvlm2-256m', name: 'SmolVLM2 256M vision (Q8_0)', bytes: 175056384, sha256: 'ab12ad7a42e2ed0e72e7f8136d0f71b190797f0c9834f0036c714ffb7b6617ed', ready: false, kind: 'vision' }
          ],
          inferReady: false, recommended: 'qwen3-1.7b', engine: 'pending-llamacpp'
        });
      } else if (name === 'updateState') v = JSON.stringify({ current: '1.1', currentCode: 2, auto: false, state: 'sideload', detail: 'sideload' });
      else if (name === 'torch' || name === 'copyText' || name === 'timer' || name === 'alarm') v = true;
      else if (name === 'contacts') v = JSON.stringify([{ name: 'Mom', number: '555-0100', type: 'Mobile', primary: true }]);
      else if (name === 'talkBack' || name === 'talkBackSet') v = true;
      else if (name === 'setTalkBack') v = 'ok';
      else if (name === 'bgState') v = JSON.stringify({ bg: false, mode: 'off', wake: false });
      else if (name === 'wakeInfo') v = JSON.stringify({ phrase: 'hey wonder', btForced: false, window: 0, siri: 'Hey Siri, ask Wonder …' });
      else if (name === 'voicePolicy' || name === 'voiceGet' || name === 'voiceDiag' || name === 'talkFaceState' || name === 'healthCheck' || name === 'diagSummary' || name === 'navState' || name === 'bubbleState' || name === 'autoState' || name === 'headlessState' || name === 'noiseState' || name === 'selfModel' || name === 'mailConfig') v = '{}';
      else if (name === 'voiceList' || name === 'apps' || name === 'crList' || name === 'routines' || name === 'autoLog' || name === 'cvList') v = '[]';
      else if (name === 'usage') v = 'null';
      else if (name === '_vaultSeal') v = 'tk1:test';
      else if (name === '_vaultOpen') v = 'plain';
      else if (name === 'onWifi' || name === 'overlayOk' || name === 'isLocked') v = false;
      else if (name === 'powerSave' || name === 'screenReaderOn') v = false;
      else v = null;
      return JSON.stringify({ v: v });
    };
  });
}

async function ready(page) {
  await installBridge(page);
  await page.goto('/');
  await page.waitForFunction(() => window.WonderNative && window.WonderNative.available && window.PilotNative, { timeout: 20000 });
}

test.describe('iOS PilotNative prompt bridge', () => {
  test('detects the shell, hides the demo mock, and shows iPhone limits', async ({ page }) => {
    await ready(page);
    const info = await page.evaluate(() => ({
      avail: window.WonderNative.available,
      ver: window.PilotNative.version(),
      demo: !!window.PP_DEMO,
      calls: (window.__pilotCalls || []).map((c) => c.name)
    }));
    expect(info.avail).toBeTruthy();
    expect(info.ver).toBe('1.1');
    expect(info.demo).toBeFalsy();
    expect(info.calls).toContain('status');
    await page.locator('nav.tabs button[data-tab=setup]').click();
    await expect(page.locator('#iosLimitsCard')).toBeVisible();
    await expect(page.locator('#iosLimitsCard')).toContainText(/Hey Siri, ask Wonder/i);
    await expect(page.locator('#iosLimitsCard')).toContainText(/AltStore or Sideloadly/i);
    await expect(page.locator('#iosLimitsCard')).toContainText(/system settings/i);
  });

  test('torch, clipboard, contacts and timers go to native', async ({ page }) => {
    await ready(page);
    const ev = await page.evaluate(() => {
      window.__pilotCalls = [];
      const torch = window.PilotNative.torch(true);
      const clip = window.PilotNative.copyText('hello from test');
      const contacts = JSON.parse(window.PilotNative.contacts() || '[]');
      const timer = window.PilotNative.timer(30, 'stretch');
      return { torch, clip, contacts, timer, names: window.__pilotCalls.map((c) => c.name) };
    });
    expect(ev.torch).toBeTruthy();
    expect(ev.clip).toBeTruthy();
    expect(ev.contacts[0].name).toBe('Mom');
    expect(ev.timer).toBeTruthy();
    expect(ev.names).toEqual(expect.arrayContaining(['torch', 'copyText', 'contacts', 'timer']));
  });

  test('cloud presets include Claude and the offline catalog includes Qwen3 and SmolVLM2', async ({ page }) => {
    await ready(page);
    const cloud = await page.evaluate(() => JSON.parse(window.PilotNative.cloudState()));
    const llm = await page.evaluate(() => JSON.parse(window.PilotNative.llmState()));
    expect(cloud.presets.map((p) => p.id)).toEqual(expect.arrayContaining(['anthropic', 'openai', 'xai', 'gemini', 'openrouter']));
    expect(llm.models.map((m) => m.id)).toEqual(expect.arrayContaining(['qwen3-1.7b', 'qwen3-4b', 'smolvlm2-256m']));
    expect(llm.inferReady).toBeFalsy();
  });

  test('PPVault seal/open is hooked for Keychain-backed storage', async ({ page }) => {
    await ready(page);
    const r = await page.evaluate(() => ({
      sealed: window.PPVault.seal('k', 'secret-value'),
      opened: window.PPVault.open('k', 'tk1:test')
    }));
    expect(r.sealed).toBe('tk1:test');
    expect(r.opened).toBe('plain');
  });
});
