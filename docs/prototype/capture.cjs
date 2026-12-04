// NODE_PATH must point to an installed Playwright package when it is not local.
// PLAYWRIGHT_CHROMIUM_EXECUTABLE can select an already installed Chromium.
const { chromium } = require('playwright');
const path = require('node:path');
const fs = require('node:fs');
const { pathToFileURL } = require('node:url');
const assert = require('node:assert/strict');
(async () => {
  const browser = await chromium.launch({
    headless: true,
    ...(process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE ? { executablePath: process.env.PLAYWRIGHT_CHROMIUM_EXECUTABLE } : {}),
    args: ['--no-sandbox'],
  });
  try {
    const page = await browser.newPage({ viewport: { width: 1120, height: 1000 } });
    const errors = [];
    page.on('pageerror', error => errors.push(error.message));
    await page.goto(pathToFileURL(path.join(__dirname, 'index.html')).href);
    await page.evaluate(() => document.fonts.ready);
    assert.equal(await page.evaluate(() => document.fonts.check('900 38px Archivo')), true);
    const screens = await page.locator('#jump option').evaluateAll(options => options.map(o => o.value));
    assert.equal(screens.length, 51);
    fs.mkdirSync(path.join(__dirname, 'screens'), { recursive: true });
    for (const theme of ['light', 'dark']) {
      if (theme === 'dark') await page.locator('#theme').click();
      for (const screen of screens) {
        await page.selectOption('#jump', screen);
        assert.equal(await page.locator('#main').innerText().then(t => t.length > 0), true);
        assert.equal(await page.locator('.eyebrow,.hand').count(), 0);
        assert.ok(await page.locator('#desktop .primary').count() <= 1, `${screen}: one primary`);
        assert.equal(await page.locator('.footer .back-nav,.about-footer .back-nav').count(), 0);
        assert.equal(await page.locator('#desktop button').evaluateAll(buttons => buttons.every(b => getComputedStyle(b).whiteSpace === 'nowrap')), true);
        assert.equal(await page.locator('body').evaluate(body => [...body.querySelectorAll('*')].filter(el => el.closest('svg') === null).every(el => !getComputedStyle(el).fontFamily.includes('Gochi'))), true);
        if (screen !== 'cards') {
          const unboxed = await page.locator('.card').evaluateAll(tiles => tiles.every(tile => {
            const style = getComputedStyle(tile);
            return style.backgroundColor === 'rgba(0, 0, 0, 0)' && style.padding === '0px' && style.borderWidth === '0px';
          }));
          assert.equal(unboxed, true, `${screen}: image tiles have no container`);
        } else {
          assert.equal(await page.locator('.comparison > .card').count(), 3);
        }
        await page.locator('#desktop').screenshot({ path: path.join(__dirname, 'screens', `${screen}-${theme}.png`) });
      }
    }
    await page.locator('#theme').click();
    await page.selectOption('#jump', 'app-menu');
    await page.locator('.app-menu [data-go="about"]').click();
    assert.equal(await page.locator('.about-window').count(), 1);
    assert.deepEqual(await page.locator('.about-links').locator('a,button').allTextContents().then(labels => labels.map(x => x.trim())), ['Made by Sahil Saleem', 'Privacy policy', 'Send feedback', 'Open-source licences', 'GitHub ↗']);
    await page.selectOption('#jump', 'settings');
    await page.locator('.sheet [data-go="about"]').click();
    assert.match(await page.locator('.about-window').innerText(), /Version 1.1 · Build 2/);
    await page.selectOption('#jump', 'artists');
    await page.locator('.main .card').first().click();
    assert.equal(await page.locator('.sheet').count(), 1);
    assert.match(await page.locator('.main h2').innerText(), /Artists/);
    await page.locator('.sheet .footer button').click();
    assert.match(await page.locator('.main h2').innerText(), /Artists/);
    await page.selectOption('#jump', 'albums');
    await page.locator('#filter').fill('Moon');
    assert.equal(await page.locator('.main .card:visible').count(), 1);
    await page.selectOption('#jump', 'expanded');
    const before = await page.locator('.player .controls').innerHTML();
    await page.locator('.player button[data-act="play:toggle"]').click();
    assert.notEqual(await page.locator('.player .controls').innerHTML(), before);
    await page.selectOption('#jump', 'queue');
    const first = await page.locator('.sheet [data-row]').first().innerText();
    await page.locator('[data-drag="0"]').focus();
    await page.keyboard.press('Space');
    await page.locator('[data-drag="2"]').focus();
    await page.keyboard.press('Enter');
    assert.notEqual(await page.locator('.sheet [data-row]').first().innerText(), first);
    await page.selectOption('#jump', 'connect');
    await page.locator('[data-act="connect:submit"]').click();
    assert.equal(await page.locator('#jump').inputValue(), 'connecting');
    await page.waitForFunction(() => document.querySelector('#jump').value === 'albums');
    await page.setViewportSize({ width: 390, height: 844 });
    for (const screen of screens) {
      await page.selectOption('#jump', screen);
      assert.equal(await page.evaluate(() => document.documentElement.scrollWidth <= 390), true, screen);
      const r = await page.locator('#desktop').boundingBox();
      assert.ok(r.width <= 358.1, screen);
    }
    await page.selectOption('#jump', 'cards');
    await page.screenshot({ path: path.join(__dirname, 'screens', 'phone-index-light.png'), fullPage: true });
    assert.deepEqual(errors, []);
    console.log(`Passed: ${screens.length} states in two themes, 390px fit, drawer return, search, playback, queue reorder, connection flow. 103 PNGs.`);
  } finally {
    await browser.close();
  }
})().catch(error => { console.error(error); process.exitCode = 1; });
