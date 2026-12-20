const assert = require('node:assert/strict');
const { readFile } = require('node:fs/promises');
const { performance } = require('node:perf_hooks');

function contrast(foreground, background) {
  const luminance = hex => {
    const channels = hex.match(/../g).map(channel => parseInt(channel, 16) / 255)
      .map(channel => channel <= 0.04045 ? channel / 12.92 : ((channel + 0.055) / 1.055) ** 2.4);
    return channels[0] * 0.2126 + channels[1] * 0.7152 + channels[2] * 0.0722;
  };
  const colors = [luminance(foreground), luminance(background)].sort((a, b) => b - a);
  return (colors[0] + 0.05) / (colors[1] + 0.05);
}

async function pixelAt(page, x, y) {
  const screenshot = await page.screenshot();
  return page.evaluate(async ({ png, x, y }) => {
    const image = new Image();
    image.src = 'data:image/png;base64,' + png;
    await image.decode();
    const canvas = document.createElement('canvas');
    canvas.width = canvas.height = 1;
    const ctx = canvas.getContext('2d');
    const pixelX = Math.floor(x * image.naturalWidth / innerWidth);
    const pixelY = Math.floor(y * image.naturalHeight / innerHeight);
    ctx.drawImage(image, pixelX, pixelY, 1, 1, 0, 0, 1, 1);
    return Array.from(ctx.getImageData(0, 0, 1, 1).data.slice(0, 3))
      .map(value => value.toString(16).padStart(2, '0')).join('');
  }, { png: screenshot.toString('base64'), x, y });
}

async function checkRelease({ page, tab, button, label, reader, snapshot, details }) {
  const result = {};
  const count = 24000;
  const marker = 'release-audit-unique-tail';
  const transcript = Array.from({ length: count }, (_, index) => {
    const day = String(1 + Math.floor(index / 1000)).padStart(2, '0');
    const minute = String(Math.floor(index / 60) % 60).padStart(2, '0');
    const second = String(index % 60).padStart(2, '0');
    const name = index % 2 ? 'You' : 'Synthetic Contact';
    const message = index === count - 1 ? marker : `Synthetic archive message ${index} with extra text`;
    return `2026-06-${day}, 10:${minute}:${second} - ${name}: ${message}`;
  }).join('\n');
  result.fixture = { messages: count, bytes: Buffer.byteLength(transcript, 'utf8') };
  assert.ok(result.fixture.bytes < 2 * 1024 * 1024);
  await page.emulateMedia({ reducedMotion: 'reduce' });
  assert.equal(await page.evaluate(() => matchMedia('(prefers-reduced-motion: reduce)').matches), true);

  const keyboard = async (control, key = 'Enter') => {
    await control.focus();
    await control.press(key);
  };
  await keyboard(button('Import a WhatsApp export'));
  await button('Choose file').waitFor();
  const choose = page.waitForEvent('filechooser');
  await keyboard(button('Choose file'));
  const chooser = await choose;
  let start = performance.now();
  await chooser.setFiles({ name: 'Large audit.txt', mimeType: 'text/plain', buffer: Buffer.from(transcript) });
  await button('Save and open chat').waitFor({ timeout: 45000 });
  result.reviewMs = Math.round(performance.now() - start);
  assert.match(await snapshot(), /24000 Entries/);
  const save = button('Save and open chat');
  await page.getByRole('textbox', { name: 'Chat name' }).click();
  await page.keyboard.press('Tab');
  await save.and(page.locator(':focus')).waitFor();
  start = performance.now();
  await page.keyboard.press('Enter');
  await button('Search messages').waitFor({ timeout: 45000 });
  result.saveAndOpenMs = Math.round(performance.now() - start);
  console.log('Large archive import:', JSON.stringify(result));
  assert.match(await reader(), /Synthetic archive message 0\b/);

  const cdp = await page.context().newCDPSession(page);
  const ax = await cdp.send('Accessibility.getFullAXTree');
  const names = ax.nodes.filter(node => !node.ignored && node.role?.value === 'button')
    .map(node => node.name?.value);
  for (const name of ['Search messages', 'Jump to date', 'Add import', 'Chat details for Large audit']) {
    assert.ok(names.includes(name), `Missing Edge accessibility name: ${name}`);
  }
  result.edgeReaderNames = names.filter(name => /Search messages|Jump to date|Add import|Chat details for/.test(name));

  const firstView = await snapshot();
  await page.mouse.move(250, 350);
  start = performance.now();
  await page.mouse.wheel(0, 1800);
  let scrolled = await snapshot();
  for (let attempt = 0; attempt < 25 && scrolled === firstView; attempt++) {
    await new Promise(resolve => setTimeout(resolve, 80));
    scrolled = await snapshot();
  }
  assert.notEqual(scrolled, firstView);
  assert.match(scrolled, /Synthetic archive message [0-9]+/);
  result.scrollSampleMs = Math.round(performance.now() - start);

  await keyboard(button('Search messages'));
  const query = page.locator('input:focus');
  await query.fill(marker);
  start = performance.now();
  await query.press('Enter');
  await label('1 match').waitFor();
  result.searchMs = Math.round(performance.now() - start);
  console.log('Large archive read:', JSON.stringify({ scrollSampleMs: result.scrollSampleMs, searchMs: result.searchMs }));
  await keyboard(page.getByRole('button', { name: new RegExp(marker) }).first());
  assert.match(await reader(), /release-audit-unique-tail/);
  await button('Back').click();
  await button('Close chat search').click();
  await button('Close chat search').waitFor({ state: 'hidden' });

  await page.setViewportSize({ width: 320, height: 800 });
  await cdp.send('Emulation.setDeviceMetricsOverride', {
    width: 320, height: 800, deviceScaleFactor: 2, mobile: false,
  });
  assert.deepEqual(await page.evaluate(() => ({
    width: innerWidth, density: devicePixelRatio, fits: document.documentElement.scrollWidth <= innerWidth,
  })), { width: 320, density: 2, fits: true });
  await keyboard(details);
  await button('Export chat').waitFor();
  await keyboard(button('Export chat'));
  const main = page.getByRole('main');
  await main.getByRole('heading', { name: 'Export backup' }).waitFor();
  assert.equal(await main.count(), 1);
  assert.equal(await main.getByRole('button', { name: 'Back', exact: true }).count(), 1);
  assert.equal(await main.getByRole('button', { name: 'Back Back' }).count(), 0);
  assert.equal(await page.getByRole('textbox', { name: 'Find in chat' }).count(), 0);
  const exportButtons = ['Back', 'Text only', 'Include media in ZIP'];
  assert.equal(await main.getByRole('button').count(), exportButtons.length);
  const active = () => page.evaluate(() => {
    let node = document.activeElement;
    while (node?.shadowRoot?.activeElement) node = node.shadowRoot.activeElement;
    return node?.getAttribute('aria-label') || node?.textContent?.trim() || node?.localName;
  });
  const traverse = async (key, names) => {
    const stops = [];
    for (const name of names) {
      await page.keyboard.press(key);
      const focused = button(name).and(page.locator(':focus'));
      await focused.waitFor({ timeout: 2000 }).catch(async () => {
        assert.fail(`${key} should focus ${name}, found ${await active()}`);
      });
      stops.push(await focused.evaluate(node => node.getAttribute('aria-label') || node.textContent.trim()));
    }
    return stops;
  };
  result.exportFocusForward = await traverse('Tab', exportButtons);
  result.exportFocusReverse = await traverse('Shift+Tab', exportButtons.slice(0, -1).reverse());
  await traverse('Tab', ['Text only']);

  for (const name of ['Text only', 'Include media in ZIP']) {
    const bounds = await button(name).boundingBox();
    assert.ok(bounds && bounds.x >= 0 && bounds.x + bounds.width <= 320.5);
  }
  result.reflow = { cssWidth: 320, deviceScaleFactor: 2 };
  const darkCanvas = await pixelAt(page, 4, 4);
  result.darkRenderedHeaderContrast = Number(contrast('eee8df', darkCanvas).toFixed(2));
  assert.ok(result.darkRenderedHeaderContrast >= 4.5);

  const pairs = {
    darkBody: ['eee8df', '17191b'], darkSecondary: ['bbb5ac', '17191b'],
    darkAction: ['0d0f10', 'b8ff3b'],
    lightBody: ['242723', 'fffcf7'], lightSecondary: ['505449', 'fffcf7'],
    lightAction: ['ffffff', '325c19'],
  };
  result.contrast = Object.fromEntries(Object.entries(pairs).map(([name, colors]) => {
    const ratio = contrast(...colors);
    assert.ok(ratio >= 4.5);
    return [name, Number(ratio.toFixed(2))];
  }));

  const pending = page.waitForEvent('download', { timeout: 45000 });
  start = performance.now();
  await page.keyboard.press('Enter');
  const backup = await readFile(await (await pending).path());
  result.backupMs = Math.round(performance.now() - start);
  result.backupBytes = backup.length;
  const chat = JSON.parse(backup.toString().split('\n')[1]).data;
  assert.equal(chat.messages.length, count);
  assert.equal(chat.messages.at(-1).text, marker);
  assert.equal(new Set(chat.messages.map(message => message.id)).size, count);

  await main.getByText(/^Download started for /).waitFor();
  assert.match(await main.ariaSnapshot(), /Download started for /);
  await button('Text only').and(page.locator(':focus')).waitFor();
  result.focusAfterDownload = await active();
  const axe = require('axe-core');
  await page.evaluate(axe.source);
  const findings = await page.evaluate(() => window.axe.run());
  result.axeExport = findings.violations.map(({ id, impact, nodes }) => ({
    id, impact, nodes: nodes.map(node => node.html),
  }));
  assert.deepEqual(result.axeExport, []);
  console.log('Large archive backup:', JSON.stringify({ backupMs: result.backupMs, backupBytes: result.backupBytes }));
  await traverse('Shift+Tab', ['Back']);
  await page.keyboard.press('Enter');
  await button('Export chat').waitFor();
  await button('Export chat').and(page.locator(':focus')).waitFor();
  await page.reload();
  await page.locator('flt-semantics-placeholder').evaluate(node => node.click());
  await keyboard(tab('Settings'));
  await keyboard(page.getByRole('switch', { name: 'Light theme' }), 'Space');
  await page.getByRole('switch', { name: 'Light theme', checked: true }).waitFor();
  const lightCanvas = await pixelAt(page, 4, 4);
  result.lightRenderedHeaderContrast = Number(contrast('242723', lightCanvas).toFixed(2));
  assert.ok(result.lightRenderedHeaderContrast >= 4.5);
  const lightTabPixel = async name => {
    const bounds = await tab(name).boundingBox();
    return pixelAt(page, bounds.x + bounds.width / 2 - 32, bounds.y + bounds.height / 2);
  };
  const selectedTab = await lightTabPixel('Settings');
  const unselectedTab = await lightTabPixel('Calls');
  const selectedBounds = await tab('Settings').boundingBox();
  const indicatorOutline = await pixelAt(page, selectedBounds.x + selectedBounds.width / 2, selectedBounds.y + 5);
  const selectionContrast = Math.min(contrast(indicatorOutline, selectedTab), contrast(indicatorOutline, unselectedTab));
  const selectionTextContrast = contrast('234218', selectedTab);
  assert.ok(selectionContrast >= 3 && selectionTextContrast >= 4.5,
    `Light tab contrast was ${selectionContrast.toFixed(2)}:1 for the outline and ${selectionTextContrast.toFixed(2)}:1 for the selected label`);
  result.lightSelectedTab = {
    indicatorContrast: Number(selectionContrast.toFixed(2)),
    labelContrast: Number(selectionTextContrast.toFixed(2)),
  };
  const outlineContrast = contrast('74776b', 'f4f0e7');
  assert.ok(outlineContrast >= 3);
  result.lightFieldOutlineContrast = Number(outlineContrast.toFixed(2));

  result.settingsFocusForward = await traverse('Tab', [
    /^Import date order/, /^Export all chats/, 'Restore backup', 'Help and privacy',
    /^Calls( Tab \d of \d)?$/, /^Chats( Tab \d of \d)?$/, /^Settings( Tab \d of \d)?$/,
  ]);
  console.log(JSON.stringify(result, null, 2));
}
module.exports = { checkRelease };
