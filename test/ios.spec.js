const { test, expect } = require('@playwright/test');
const path = require('path');
const fs = require('fs');

const SHOTS = path.join(__dirname, '..', 'shots');
fs.mkdirSync(SHOTS, { recursive: true });

async function shot(page, name, selector) {
  if (selector) {
    await page.locator(selector).scrollIntoViewIfNeeded();
    await page.waitForTimeout(200);
  }
  // Viewport shots: Playwright WebKit fullPage on iPhone often misses the scrolling layer.
  await page.screenshot({ path: path.join(SHOTS, name), fullPage: false, animations: 'disabled' });
}


async function ready(page) {
  await page.goto('/');
  await page.waitForFunction(() => window.__WA && window.__WA.handle && window.__WA.brain && window.__WA.brain(), { timeout: 20000 });
}

async function typeCommand(page, text) {
  const input = page.locator('#typeIn');
  await input.fill(text);
  await page.locator('#typeForm button[type=submit]').click();
}

async function lastBot(page, host = '#log') {
  return page.locator(`${host} .msg.bot, ${host} .bub.ai`).last();
}

test.describe('Wonder Assistant iOS PWA', () => {
  test('loads on an iPhone viewport', async ({ page }) => {
    await ready(page);
    await expect(page).toHaveTitle(/Wonder Assistant/);
    await expect(page.locator('#faceMain')).toBeVisible();
    await expect(page.locator('#mic')).toBeVisible();
    await expect(page.locator('header .title')).toHaveText('Wonder Assistant');
    await shot(page, 'ios-voice.png');
  });

  test('registers a service worker', async ({ page }) => {
    await ready(page);
    const sw = await page.evaluate(async () => {
      if (!('serviceWorker' in navigator)) return { ok: false, reason: 'no sw api' };
      const reg = await navigator.serviceWorker.ready;
      return { ok: !!(reg && (reg.active || reg.installing || reg.waiting)), scope: reg && reg.scope };
    });
    expect(sw.ok, JSON.stringify(sw)).toBeTruthy();
  });

  test('chat, multi-turn context, and encrypted memory work', async ({ page }) => {
    await ready(page);
    await typeCommand(page, 'hello');
    await expect(page.locator('#log .msg.bot').last()).toContainText(/morning|afternoon|evening|Hi|help|mind/i, { timeout: 10000 });

    await typeCommand(page, 'remember that my sister is called Anna');
    await expect(page.locator('#log .msg.bot').last()).toContainText(/remember/i);

    await page.locator('nav.tabs button[data-tab=assistant]').click();
    await expect(page.locator('#memList')).toContainText(/sister/i);
    await expect(page.locator('#memList')).toContainText(/Anna/);
    await shot(page, 'ios-memory.png', '#talkCard');

    await page.locator('nav.tabs button[data-tab=voice]').click();
    await typeCommand(page, "what's my sister's name");
    await expect(page.locator('#log .msg.bot').last()).toContainText(/Anna/);

    await typeCommand(page, 'convert 5 miles to km');
    await expect(page.locator('#log .msg.bot').last()).toContainText(/8/);
    await typeCommand(page, 'what about 10');
    await expect(page.locator('#log .msg.bot').last()).toContainText(/16/);

    await typeCommand(page, 'what is 12 times 8');
    await expect(page.locator('#log .msg.bot').last()).toContainText(/96/);

    // Memory is stored encrypted in IndexedDB (ciphertext, not plaintext)
    const vault = await page.evaluate(async () => {
      const db = await new Promise((resolve, reject) => {
        const r = indexedDB.open('wonder-ios', 1);
        r.onsuccess = () => resolve(r.result);
        r.onerror = () => reject(r.error);
      });
      const rec = await new Promise((resolve, reject) => {
        const q = db.transaction('vault', 'readonly').objectStore('vault').get('pp_talk_mem');
        q.onsuccess = () => resolve(q.result);
        q.onerror = () => reject(q.error);
      });
      db.close();
      return rec;
    });
    expect(vault && vault.ct && vault.iv).toBeTruthy();
    expect(JSON.stringify(vault)).not.toMatch(/Anna/);
  });

  test('notes, timers and lists work', async ({ page }) => {
    await ready(page);
    await typeCommand(page, 'note pack the charger');
    await expect(page.locator('#log .msg.bot').last()).toContainText(/Noted|charger/i);
    await typeCommand(page, 'add milk and bread to my shopping list');
    await expect(page.locator('#log .msg.bot').last()).toContainText(/milk/i);
    await typeCommand(page, 'set a timer for 5 minutes');
    await expect(page.locator('#log .msg.bot').last()).toContainText(/timer/i);
    await page.locator('nav.tabs button[data-tab=assistant]').click();
    await expect(page.locator('#notesList')).toContainText(/charger/i);
    await expect(page.locator('#listsView')).toContainText(/milk/i);
    await expect(page.locator('#timerList')).toContainText(/Timer/i);
    await shot(page, 'ios-assistant.png', '#notesCard');
  });

  test('mocked cloud stream works', async ({ page }) => {
    const cors = {
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Headers': '*',
      'Access-Control-Allow-Methods': 'POST, OPTIONS, GET',
      'Access-Control-Expose-Headers': '*'
    };
        const seen = [];
    page.on('request', (req) => { if (/mock-openai|completions/.test(req.url())) seen.push(req.method() + ' ' + req.url()); });
    await page.route(/mock-openai|chat\/completions/, async (route) => {
      if (route.request().method() === 'OPTIONS') {
        await route.fulfill({ status: 204, headers: cors });
        return;
      }
      const body = [
        'data: {"id":"c1","object":"chat.completion.chunk","choices":[{"index":0,"delta":{"role":"assistant","content":"Hello from "}}]}',
        'data: {"id":"c1","object":"chat.completion.chunk","choices":[{"index":0,"delta":{"content":"your cloud AI, streaming live."}}]}',
        'data: [DONE]',
        ''
      ].join('\n');
      await route.fulfill({
        status: 200,
        contentType: 'text/event-stream',
        headers: { ...cors, 'Cache-Control': 'no-cache', 'Content-Type': 'text/event-stream' },
        body
      });
    });
    await ready(page);
    const saved = await page.evaluate(async () => {
      const sse = [
        'data: {"id":"c1","object":"chat.completion.chunk","choices":[{"index":0,"delta":{"role":"assistant","content":"Hello from "}}]}',
        'data: {"id":"c1","object":"chat.completion.chunk","choices":[{"index":0,"delta":{"content":"your cloud AI, streaming live."}}]}',
        'data: [DONE]',
        ''
      ].join('\n');
      window.WonderCloud._fetch = function (url, init) {
        return Promise.resolve(new Response(sse, { status: 200, headers: { 'Content-Type': 'text/event-stream' } }));
      };
      await window.__WA.cloud.save({
        on: true,
        provider: 'compatible',
        key: 'sk-test-not-real',
        base: location.origin + '/mock-openai/v1',
        model: 'gpt-4o-mini'
      });
      return window.__WA.cloud.state();
    });
    expect(saved.usable).toBeTruthy();
    await page.locator('nav.tabs button[data-tab=assistant]').click();
    await expect(page.locator('#cloudStateTx')).toContainText(/on/i);
    await page.locator('#aiIn').fill('Tell me a one-sentence joke about iPhones');
    await page.locator('#aiSend').click();
    await expect(page.locator('#chat .bub.ai').last()).toContainText(/cloud AI, streaming live/i, { timeout: 15000 });
    await shot(page, 'ios-cloud.png', '#chat');
  });

  test('settings show honest iOS limits and light theme', async ({ page }) => {
    await ready(page);
    await page.locator('nav.tabs button[data-tab=settings]').click();
    await expect(page.locator('#limitsCard')).toContainText(/always-on wake word/i);
    await expect(page.locator('#limitsCard')).toContainText(/notifications/i);
    await expect(page.locator('#limitsCard')).toContainText(/other apps or system settings/i);
    await expect(page.locator('#installCard')).toContainText(/Add to Home Screen/i);
    await shot(page, 'ios-settings.png', '#installCard');
    await shot(page, 'ios-limits.png', '#limitsCard');
    await page.locator('#themeSel').selectOption('light');
    await expect(page.locator('html')).toHaveAttribute('data-theme', 'light');
    await shot(page, 'ios-settings-light.png', '#installCard');
  });

  test('talk back toggle is one setting everywhere', async ({ page }) => {
    await ready(page);
    await expect(page.locator('#optSpeak')).toBeChecked();
    await page.locator('label:has(#optSpeak)').click();
    await expect(page.locator('#optSpeak')).not.toBeChecked({ timeout: 5000 });
    await page.locator('nav.tabs button[data-tab=settings]').click();
    await expect(page.locator('#optSpeak2')).not.toBeChecked();
    const enabled = await page.evaluate(() => window.__WA.talk.enabled);
    expect(enabled).toBeFalsy();
  });
});
