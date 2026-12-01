// 1.1 polish + parity checks (Playwright WebKit, iPhone viewports). Cloud = in-page mock fetch (never a real key or service).
const { test, expect, devices } = require('@playwright/test');
const path = require('path'), fs = require('fs');
const SHOTS = path.join(__dirname, '..', 'shots'); fs.mkdirSync(SHOTS, { recursive: true });
const shot = (page, name) => page.screenshot({ path: path.join(SHOTS, name), animations: 'disabled' });

// mock cloud: OpenAI-style and Anthropic-style SSE, decided by the request; every request is logged in window.__mlog
const MOCK = () => {
  window.__mlog = [];
  const sse = (lines) => new Response(new Blob([lines.join('\n') + '\n']).stream(), { status: 200, headers: { 'Content-Type': 'text/event-stream' } });
  window.__installMock = () => {
    window.WonderCloud._fetch = async (url, init) => {
      const body = JSON.parse(init.body || '{}'); const anth = /\/v1\/messages$/.test(url);
      const sys = anth ? (body.system || '') : ((body.messages || [])[0] || {}).content || '';
      const user = String(((body.messages || []).slice(-1)[0] || {}).content || '');
      window.__mlog.push({ url, anth, key: anth ? init.headers['x-api-key'] : init.headers.Authorization, version: init.headers['anthropic-version'], sys: String(sys).slice(0, 4000), user, model: body.model, stream: body.stream });
      const key = anth ? init.headers['x-api-key'] : String(init.headers.Authorization || '').replace('Bearer ', '');
      if (key !== 'test-key-not-real-0000') return new Response('{"error":{"message":"invalid x-api-key"}}', { status: 401 });
      let text = 'Mock cloud says hello. I am streaming this answer in pieces.';
      if (/<think>/.test(sys)) text = '<think>secret reasoning: buying costs less per mile over time.</think>If you drive a lot, buying usually works out cheaper. Leases charge for extra miles.';
      else if (/Web results/.test(sys)) text = 'Alexander Graham Bell is credited with inventing the telephone [1].';
      else if (/Summarize this conversation/.test(sys)) text = 'We talked about your sister Anna and buying a car.';
      const parts = text.match(/.{1,18}/g);
      if (anth) return sse(['event: message_start', 'data: {"type":"message_start"}'].concat(parts.map(p => 'data: ' + JSON.stringify({ type: 'content_block_delta', delta: { type: 'text_delta', text: p } }))).concat(['data: {"type":"message_stop"}']));
      return sse(parts.map(p => 'data: ' + JSON.stringify({ choices: [{ delta: { content: p } }] })).concat(['data: [DONE]']));
    };
  };
};
async function ready(page) {
  await page.addInitScript(MOCK);
  await page.goto('/');
  await page.waitForFunction(() => window.__WA && window.__WA.brain && window.__WA.brain() && window.__WA.mind && window.__WA.mind(), { timeout: 20000 });
  await page.evaluate(() => { window.__installMock(); window.__WA.talkBack(false); });
}
async function cloudOn(page, provider = 'openai') {
  await page.evaluate(async (p) => { const C = window.WonderCloud; C.applyPreset(p); await C.save({ on: true, provider: p, key: 'test-key-not-real-0000' }); }, provider);
}
const CONTRAST = () => {
  const parse = (c) => { const m = c.match(/rgba?\(([^)]+)\)/); if (!m) return null; const p = m[1].split(',').map(Number); return { r: p[0], g: p[1], b: p[2], a: p.length > 3 ? p[3] : 1 }; };
  const lum = (c) => { const f = (v) => { v /= 255; return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4); }; return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b); };
  const bgOf = (el) => { for (let e = el; e; e = e.parentElement) { const s = getComputedStyle(e); const c = parse(s.backgroundColor); if (c && c.a > 0.5) return c; if (s.backgroundImage && s.backgroundImage.includes('gradient') && e !== document.body) { const m = s.backgroundImage.match(/rgba?\([^)]+\)|#[0-9a-f]{3,8}/i); if (m && m[0][0] === 'r') return parse(m[0]); if (m) { const h = m[0].slice(1); const x = h.length === 3 ? h.split('').map(c => c + c).join('') : h.slice(0, 6); return { r: parseInt(x.slice(0, 2), 16), g: parseInt(x.slice(2, 4), 16), b: parseInt(x.slice(4, 6), 16), a: 1 }; } } } const r = getComputedStyle(document.documentElement).backgroundColor; return parse(r) || { r: 11, g: 15, b: 23, a: 1 }; };
  const bad = [];
  document.querySelectorAll('.tab.active *, header *, nav *').forEach((el) => {
    const own = [...el.childNodes].some((n) => n.nodeType === 3 && n.textContent.trim().length > 1); if (!own) return;
    const r = el.getBoundingClientRect(); if (!r.width || !r.height || getComputedStyle(el).visibility === 'hidden' || el.closest('.hidden')) return;
    const fg = parse(getComputedStyle(el).color), bg = bgOf(el); if (!fg || !bg) return;
    const L1 = lum(fg), L2 = lum(bg), cr = (Math.max(L1, L2) + 0.05) / (Math.min(L1, L2) + 0.05);
    if (cr < 3) bad.push((el.id || el.className || el.tagName) + ' "' + el.textContent.trim().slice(0, 30) + '" ' + cr.toFixed(2));
  });
  return bad;
};
const ask = (page, t) => page.evaluate((x) => window.__WA.handle(x), t);
const lastChat = (page) => page.locator('#chat .bub.ai').last();

test.describe('Wonder Assistant iPhone 1.1', () => {
  test('first-run card explains on-device use and the optional key; dismiss persists', async ({ page }) => {
    await ready(page);
    await expect(page.locator('#aiIntro')).toBeVisible();
    await expect(page.locator('#aiIntro')).toContainText('Works right away');
    await expect(page.locator('#aiIntro')).toContainText('bills you');
    await shot(page, 'ios-t1-welcome.png');
    await page.locator('#aiIntroOk').click();
    await expect(page.locator('#aiIntro')).toBeHidden();
    await page.reload(); await page.waitForFunction(() => window.__WA && window.__WA.brain && window.__WA.brain());
    await expect(page.locator('#aiIntro')).toBeHidden();
  });

  test('presets match Android; Claude uses its own protocol; each service keeps its own key', async ({ page }) => {
    await ready(page);
    const opts = await page.$$eval('#cloudProvider option', (o) => o.map((x) => x.value + ':' + x.textContent));
    expect(opts.join('|')).toContain('anthropic:Anthropic Claude');
    expect(opts.length).toBe(6);
    await cloudOn(page, 'anthropic');
    await ask(page, 'tell me something nice');
    await expect(lastChat(page)).toContainText('Mock cloud says hello', { timeout: 10000 });
    const r = await page.evaluate(() => window.__mlog.slice(-1)[0]);
    expect(r.url).toBe('https://api.anthropic.com/v1/messages'); expect(r.anth).toBe(true); expect(r.key).toBe('test-key-not-real-0000'); expect(r.version).toBe('2023-06-01'); expect(r.stream).toBe(true);
    // switch to xAI (no key there yet), then back: the Claude key is restored
    const st = await page.evaluate(() => { const C = window.WonderCloud; C.applyPreset('xai'); const a = C.state(); C.applyPreset('anthropic'); const b = C.state(); return { a, b }; });
    expect(st.a.hasKey).toBe(false); expect(st.a.base).toBe('https://api.x.ai/v1'); expect(st.b.hasKey).toBe(true);
    await page.locator('nav.tabs button[data-tab=assistant]').click();
    await page.evaluate(() => { window.__WA.tab('assistant'); document.getElementById('cloudCard').scrollIntoView(); });
    await shot(page, 'ios-t2-cloud-presets.png');
  });

  test('hard question → reasoning hidden, fold-out shows it, "how did you work that out" explains', async ({ page }) => {
    await ready(page); await cloudOn(page);
    await ask(page, 'should I lease or buy a car if I drive a lot?');
    await expect(lastChat(page)).toContainText('buying usually works out cheaper', { timeout: 10000 });
    const txt = await lastChat(page).evaluate((e) => e.firstChild.textContent);
    expect(txt).not.toContain('secret reasoning'); expect(txt).not.toContain('think>');
    const r = await page.evaluate(() => window.__mlog.slice(-1)[0]); expect(r.sys).toContain('<think>');
    await expect(lastChat(page).locator('details.why summary')).toHaveText('How I worked it out');
    await page.evaluate(() => window.__WA.tab('assistant'));
    await lastChat(page).locator('details.why summary').click();
    await expect(lastChat(page).locator('details.why p')).toContainText('costs less per mile');
    await lastChat(page).scrollIntoViewIfNeeded(); await shot(page, 'ios-t3-reasoning.png');
    await ask(page, 'how did you work that out');
    await expect(lastChat(page)).toContainText("Here’s how I worked it out. secret reasoning");
  });

  test('memory: offers to remember, recall by topic, used by the cloud', async ({ page }) => {
    await ready(page);
    await ask(page, 'my sister is called Anna');
    await expect(page.locator('#confirmQ')).toHaveText(/Want me to remember that your sister is called Anna\?/);
    await page.locator('#cYes').click();
    await expect(page.locator('#log .msg.bot').last()).toContainText('I’ll remember that your sister is called Anna');
    await ask(page, 'what do you know about my sister');
    await expect(page.locator('#log .msg.bot').last()).toContainText('your sister is called Anna');
    await ask(page, 'my sister is called Anna');
    await expect(page.locator('#log .msg.bot').last()).toContainText('I know, you told me');
    await cloudOn(page);
    await ask(page, 'tell me something nice');
    await expect(lastChat(page)).toContainText('Mock cloud says', { timeout: 10000 });
    const r = await page.evaluate(() => window.__mlog.slice(-1)[0]); expect(r.sys).toContain('your sister is called Anna'.replace('your', 'my'));
    await page.evaluate(() => { window.__WA.tab('assistant'); document.getElementById('talkCard').scrollIntoView(); });
    await expect(page.locator('#memList')).toContainText('Anna');
    await shot(page, 'ios-t4-memory.png');
  });

  test('summary: on-device recap, cloud summary', async ({ page }) => {
    await ready(page);
    await ask(page, 'summarize our conversation');
    await expect(page.locator('#log .msg.bot').last()).toContainText('haven’t really talked yet');
    await ask(page, 'what is 15% of 80'); await ask(page, 'add milk to my shopping list');
    await ask(page, 'summarize our conversation');
    await expect(page.locator('#log .msg.bot').last()).toContainText('We talked about: what is 15% of 80; add milk to my shopping list');
    await cloudOn(page);
    await ask(page, 'what have we talked about');
    await expect(lastChat(page)).toContainText('We talked about your sister Anna', { timeout: 10000 });
    const r = await page.evaluate(() => window.__mlog.slice(-1)[0]); expect(r.user).toContain('User: what is 15% of 80');
  });

  test('bad key and no network give clear messages', async ({ page, context }) => {
    await ready(page);
    await page.evaluate(async () => { const C = window.WonderCloud; C.applyPreset('openai'); await C.save({ on: true, provider: 'openai', key: 'sk-wrong-key' }); });
    await page.evaluate(() => window.__WA.tab('assistant'));
    await page.locator('#cloudTest').click();
    await expect(page.locator('#cloudMsg')).toContainText('OpenAI refused this key', { timeout: 10000 });
    await page.evaluate(() => { delete window.WonderCloud._fetch; });
    await context.setOffline(true);
    await page.evaluate(async () => { await window.WonderCloud.save({ key: 'test-key-not-real-0000' }); });
    await ask(page, 'should I lease or buy a car if I drive a lot?');
    await expect(page.locator('#log .msg.bot').last()).toContainText(/offline|couldn’t reach/, { timeout: 10000 });
    await context.setOffline(false);
  });

  test('accessibility: every control has a name; zoom allowed; light theme readable', async ({ page }) => {
    await ready(page);
    const unnamed = await page.evaluate(() => [...document.querySelectorAll('button, input:not([type=checkbox]):not([type=hidden]), select, textarea')].filter((e) => {
      const lab = e.getAttribute('aria-label') || (e.id && document.querySelector('label[for="' + e.id + '"]')) || e.closest('label') || (e.textContent || '').replace(/[^A-Za-z]/g, '').length > 1;
      return !lab;
    }).map((e) => e.id || e.outerHTML.slice(0, 60)));
    expect(unnamed).toEqual([]);
    const vp = await page.getAttribute('meta[name=viewport]', 'content'); expect(vp).not.toContain('maximum-scale');
    await page.evaluate(() => { document.getElementById('themeSel').value = 'light'; document.getElementById('themeSel').dispatchEvent(new Event('change')); window.__WA.tab('assistant'); document.getElementById('cloudCard').scrollIntoView(); });
    await expect(page.locator('html')).toHaveAttribute('data-theme', 'light');
    const issues = [];
    for (const theme of ['dark', 'light']) for (const t of ['voice', 'assistant', 'settings']) {
      await page.evaluate(([th, tb]) => { document.getElementById('themeSel').value = th; document.getElementById('themeSel').dispatchEvent(new Event('change')); window.__WA.tab(tb); }, [theme, t]);
      (await page.evaluate(CONTRAST)).forEach((x) => issues.push(theme + '/' + t + ': ' + x));
    }
    expect(issues, issues.join('\n')).toEqual([]);
    await page.evaluate(() => { document.getElementById('themeSel').value = 'light'; document.getElementById('themeSel').dispatchEvent(new Event('change')); window.__WA.tab('assistant'); document.getElementById('cloudCard').scrollIntoView(); });
    await shot(page, 'ios-t7-light.png');
  });
});

test.describe('sources (service worker blocked so the web mocks apply)', () => {
  test.use({ serviceWorkers: 'block' });
  test('answers with sources: browser search → cloud answer with numbered links; on-device quote when the cloud is off', async ({ page }) => {
    await page.route(/wikipedia\.org\/w\/api\.php/, (r) => r.fulfill({ status: 200, contentType: 'application/json', headers: { 'Access-Control-Allow-Origin': '*' }, body: JSON.stringify({ query: { search: [{ title: 'Telephone' }, { title: 'Alexander Graham Bell' }] } }) }));
    await page.route(/wikipedia\.org\/api\/rest_v1\/page\/summary/, (r) => { const t = decodeURIComponent(r.request().url().split('/').pop()); return r.fulfill({ status: 200, contentType: 'application/json', headers: { 'Access-Control-Allow-Origin': '*' }, body: JSON.stringify({ title: t, extract: t === 'Telephone' ? 'A telephone is a device that lets two or more users talk at a distance. Alexander Graham Bell was granted the first US patent in 1876.' : 'Alexander Graham Bell was a Scottish-born inventor credited with patenting the first practical telephone.', content_urls: { desktop: { page: 'https://en.wikipedia.org/wiki/' + encodeURIComponent(t) } } }) }); });
    await page.route(/api\.duckduckgo\.com/, (r) => r.fulfill({ status: 200, contentType: 'application/json', headers: { 'Access-Control-Allow-Origin': '*' }, body: '{}' }));
    await ready(page);
    await ask(page, 'who invented the telephone, with sources');
    await expect(page.locator('#log .msg.bot').last()).toContainText('According to Wikipedia', { timeout: 10000 });
    await cloudOn(page);
    await ask(page, 'who invented the telephone, with sources');
    await expect(lastChat(page)).toContainText('Alexander Graham Bell is credited', { timeout: 10000 });
    const links = await lastChat(page).locator('.srcs a').allTextContents();
    expect(links.length).toBe(2); expect(links[0]).toContain('[1] Telephone');
    const r = await page.evaluate(() => window.__mlog.slice(-1)[0]); expect(r.sys).toContain('Web results'); expect(r.sys).toContain('[2] Alexander Graham Bell');
    await page.evaluate(() => window.__WA.tab('assistant')); await lastChat(page).scrollIntoViewIfNeeded(); await shot(page, 'ios-t5-sources.png');
  });

});

test.describe('small screen', () => {
  test.use({ viewport: { width: 320, height: 568 }, deviceScaleFactor: 2, isMobile: true, hasTouch: true });
  test('iPhone SE (320 px): no sideways scrolling on any tab', async ({ page }) => {
    await ready(page);
    for (const t of ['voice', 'assistant', 'settings']) {
      await page.evaluate((x) => window.__WA.tab(x), t);
      const w = await page.evaluate(() => [document.documentElement.scrollWidth, window.innerWidth]);
      expect(w[0], t).toBeLessThanOrEqual(w[1] + 1);
    }
    await page.evaluate(() => window.__WA.tab('voice')); await shot(page, 'ios-t6-small-screen.png');
  });
});
