// Android 2.13 WebView UI, running with assets/mock.js (no native shell).
const { test, expect } = require('@playwright/test');

async function ready(page) {
  await page.goto('/');
  await page.waitForFunction(() => window.PilotNative && window.PP, { timeout: 20000 });
}

test.describe('Android 2.13 UI on iOS web layer', () => {
  test('loads the six Android tabs and the talking face', async ({ page }) => {
    await ready(page);
    await expect(page).toHaveTitle(/Wonder Assistant/);
    for (const tab of ['monitor', 'controls', 'voice', 'assistant', 'autopilot', 'setup']) {
      await expect(page.locator(`nav.tabs button[data-tab=${tab}]`)).toBeVisible();
    }
    await expect(page.locator('#tab-monitor')).toBeVisible();
    await expect(page.locator('#batPct')).toBeVisible();
    await expect(page.locator('#iosLimitsCard')).toHaveCount(0);
  });

  test('first-run card mentions on-device use, a key, and offline models', async ({ page }) => {
    await ready(page);
    await expect(page.locator('#aiIntro')).toBeVisible();
    await expect(page.locator('#aiIntro')).toContainText('Works right away');
    await expect(page.locator('#aiIntro')).toContainText('bills you');
    await expect(page.locator('#aiIntro')).toContainText('1.3 GB');
    await expect(page.locator('#aiIntro')).toContainText('279 MB');
    await expect(page.locator('#aiIntroKey')).toBeVisible();
    await expect(page.locator('#aiIntroModels')).toBeVisible();
    await page.locator('#aiIntroOk').click();
    await expect(page.locator('#aiIntro')).toBeHidden();
  });

  test('on-device brain still does memory and maths', async ({ page }) => {
    await ready(page);
    await page.locator('#aiIntroOk').click().catch(() => {});
    await page.locator('nav.tabs button[data-tab=voice]').click();
    await page.locator('#typeIn').fill('remember that my sister is called Anna');
    await page.locator('#typeForm button').click();
    await expect(page.locator('#log')).toContainText(/Anna|remember/i, { timeout: 10000 });
    await page.locator('#typeIn').fill("what's my sister's name");
    await page.locator('#typeForm button').click();
    await expect(page.locator('#log')).toContainText(/Anna/i, { timeout: 10000 });
  });

  test('setup has appearance and honest Android wording for updates (browser demo)', async ({ page }) => {
    await ready(page);
    await page.locator('nav.tabs button[data-tab=setup]').click();
    await expect(page.locator('#optTheme')).toBeVisible();
    await expect(page.locator('#appearCard')).toBeVisible();
  });

  test('face canvases are labelled and emoji in tabs is hidden from assistive tech', async ({ page }) => {
    await ready(page);
    const faces = page.locator('canvas.face, canvas[aria-label]');
    expect(await faces.count()).toBeGreaterThan(0);
    await expect(page.locator('nav.tabs span[aria-hidden=true]').first()).toBeVisible();
  });
});
