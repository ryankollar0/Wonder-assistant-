// Native-bridge checks against the bundled WebApp (Playwright WebKit).
// Without a mock handler the page behaves like the Safari PWA (existing ios*.spec.js).
// With a mock webkit.messageHandlers.wonder it hides the PWA install UI and talks to "native".
const { test, expect } = require('@playwright/test');

async function ready(page) {
  await page.goto('/');
  await page.waitForFunction(() => window.__WA && window.__WA.handle && window.__WA.brain && window.__WA.brain(), { timeout: 20000 });
}

test.describe('bundled web layer without a native shell', () => {
  test('native-bridge is present but stays a no-op', async ({ page }) => {
    await ready(page);
    const info = await page.evaluate(() => ({
      hasScript: !!(window.WonderNative),
      available: !!(window.WonderNative && window.WonderNative.available),
      voice: !!(window.WonderVoice),
      talk: !!(window.WonderTalk && window.WonderTalk.available()),
    }));
    expect(info.hasScript).toBeTruthy();
    expect(info.available).toBeFalsy();
    expect(info.voice).toBeTruthy();
    expect(info.talk).toBeTruthy();
    await expect(page.locator('#installCard')).toContainText(/Add to Home Screen/i);
    await expect(page.locator('#installBanner')).toBeVisible();
  });
});

test.describe('bundled web layer with a mocked native shell', () => {
  test.beforeEach(async ({ page }) => {
    await page.addInitScript(() => {
      window.__posted = [];
      window.webkit = {
        messageHandlers: {
          wonder: {
            postMessage: (m) => { window.__posted.push(JSON.parse(JSON.stringify(m))); }
          }
        }
      };
    });
  });

  test('detects the shell, hides the Safari install banner, and rewrites install copy', async ({ page }) => {
    await ready(page);
    const available = await page.evaluate(() => window.WonderNative && window.WonderNative.available);
    expect(available).toBeTruthy();
    await expect(page.locator('#installBanner')).toBeHidden();
    await page.locator('nav.tabs button[data-tab=settings]').click();
    await expect(page.locator('#installCard')).toContainText(/AltStore|Sideloadly/i);
    await expect(page.locator('#installCard')).toContainText(/7-day/i);
    await expect(page.locator('#aboutTxt')).toContainText(/1\.0/);
    await expect(page.locator('#limitsCard')).toContainText(/always-on wake word/i);
    await expect(page.locator('#limitsCard')).toContainText(/local notifications/i);
    await expect(page.locator('#limitsCard')).toContainText(/system settings/i);
  });

  test('speech and talk-back polyfills post to the native handler', async ({ page }) => {
    await ready(page);
    const kinds = await page.evaluate(() => {
      const posted = () => (window.__posted || []).map((m) => m.type);
      const SR = window.SpeechRecognition || window.webkitSpeechRecognition;
      const rec = new SR();
      rec.lang = 'en-US';
      rec.continuous = false;
      rec.start();
      rec.stop();
      window.WonderTalk.speak('Hello from the test.', { force: true });
      window.WonderNative.haptic('success');
      window.WonderSkills.openUrl('tel:5551234567');
      return posted();
    });
    expect(kinds).toContain('speech.start');
    expect(kinds).toContain('speech.stop');
    expect(kinds).toContain('tts.speak');
    expect(kinds).toContain('haptic');
    expect(kinds).toContain('open');
  });

  test('scheduling a reminder also asks native to schedule a local notification', async ({ page }) => {
    await ready(page);
    const ev = await page.evaluate(() => {
      window.__posted = [];
      const t = window.WonderSkills.schedule('reminder', 'stretch', 60 * 1000);
      const msg = (window.__posted || []).find((m) => m.type === 'notify.schedule');
      window.WonderSkills.cancel(t.id);
      const cancel = (window.__posted || []).find((m) => m.type === 'notify.cancel');
      return { id: t.id, msg: msg, cancel: cancel };
    });
    expect(ev.msg).toBeTruthy();
    expect(ev.msg.id).toBe(ev.id);
    expect(ev.msg.body).toMatch(/stretch/i);
    expect(ev.cancel && ev.cancel.id).toBe(ev.id);
  });

  test('native speech result events reach WonderVoice', async ({ page }) => {
    await ready(page);
    const heard = await page.evaluate(() => new Promise((resolve) => {
      let got = '';
      window.WonderVoice.bind({
        onResult: (t) => { got = t; resolve(t); },
        onError: (e) => resolve('error:' + e)
      });
      window.WonderVoice.start(false);
      window.__wonderNativeEvent({ type: 'speech.start' });
      window.__wonderNativeEvent({ type: 'speech.result', text: 'set a timer for two minutes' });
      setTimeout(() => resolve(got || 'timeout'), 1000);
    }));
    expect(heard).toBe('set a timer for two minutes');
  });
});
