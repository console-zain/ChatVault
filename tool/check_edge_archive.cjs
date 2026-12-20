const assert = require('node:assert/strict');
const { createServer } = require('node:http');
const { readFile } = require('node:fs/promises');
const path = require('node:path');
const { crc32, deflateRawSync } = require('node:zlib');
const { chromium } = require('playwright');

const root = path.resolve(process.env.CHATVAULT_WEB_BUILD ?? path.join(__dirname, '../build/web'));
const types = {
  '.html': 'text/html', '.js': 'application/javascript', '.json': 'application/json',
  '.wasm': 'application/wasm', '.png': 'image/png',
};

const original = [
  '02/06/26, 4:25 PM - You: Only in the first export',
  '02/06/26, 4:26 PM - You: Shared message one',
  '02/06/26, 4:27 PM - Friend: Shared message two',
].join('\n');
const appended = [
  '02/06/26, 4:26 PM - you: Shared message one',
  '02/06/26, 4:27 PM - Friend: Shared message two',
  '02/06/26, 4:28 PM - Friend: Only in the second export',
  '03/06/26, 4:29 PM - you: Date-order check',
].join('\n');

function makeZip(files) {
  const local = [];
  const central = [];
  let offset = 0;
  for (const [name, contents] of Object.entries(files)) {
    const filename = Buffer.from(name);
    const plain = Buffer.from(contents);
    const compressed = deflateRawSync(plain);
    const header = Buffer.alloc(30);
    header.writeUInt32LE(0x04034b50);
    header.writeUInt16LE(20, 4);
    header.writeUInt16LE(8, 8);
    header.writeUInt32LE(crc32(plain), 14);
    header.writeUInt32LE(compressed.length, 18);
    header.writeUInt32LE(plain.length, 22);
    header.writeUInt16LE(filename.length, 26);
    const entry = Buffer.alloc(46);
    entry.writeUInt32LE(0x02014b50);
    entry.writeUInt16LE(20, 4);
    header.copy(entry, 6, 4, 28);
    entry.writeUInt32LE(offset, 42);
    local.push(header, filename, compressed);
    central.push(entry, filename);
    offset += header.length + filename.length + compressed.length;
  }
  const directory = Buffer.concat(central);
  const end = Buffer.alloc(22);
  end.writeUInt32LE(0x06054b50);
  end.writeUInt16LE(central.length / 2, 8);
  end.writeUInt16LE(central.length / 2, 10);
  end.writeUInt32LE(directory.length, 12);
  end.writeUInt32LE(offset, 16);
  return Buffer.concat([...local, directory, end]);
}

async function check() {
  const server = createServer(async (request, response) => {
    const url = new URL(request.url, 'http://localhost');
    const file = path.resolve(root, '.' + (url.pathname === '/' ? '/index.html' : url.pathname));
    try {
      assert(file.startsWith(root + path.sep));
      const data = await readFile(file);
      response.writeHead(200, { 'content-type': types[path.extname(file)] ?? 'application/octet-stream' });
      response.end(data);
    } catch {
      response.writeHead(404).end();
    }
  });
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  let browser;
  let page;
  try {
    browser = await chromium.launch({ channel: 'msedge' });
    const width = Number(process.env.CHATVAULT_EDGE_WIDTH ?? 425);
    page = await browser.newPage({ viewport: { width, height: 1050 } });
    page.setDefaultTimeout(8000);
    const errors = [];
    const external = [];
    page.on('pageerror', error => errors.push(error.stack ?? error.message));
    const url = 'http://127.0.0.1:' + server.address().port;
    page.on('request', request => {
      if (!request.url().startsWith(url + '/') && /^https?:/.test(request.url())) {
        external.push(request.url());
      }
    });
    const button = name => page.getByRole('button', { name, exact: true });
    const label = name => page.getByText(name, { exact: true }).or(page.getByLabel(name, { exact: true }));
    const details = page.getByRole('button', { name: /^Chat details for / });
    const snapshot = () => page.locator('body').ariaSnapshot();
    const reader = async () => {
      await button('Search messages').waitFor();
      return snapshot();
    };
    const importFile = async (name, data) => {
      const pending = page.waitForEvent('filechooser');
      await button('Choose file').click();
      await (await pending).setFiles({ name, mimeType: 'text/plain', buffer: Buffer.from(data) });
    };
    const enableSemantics = async () => {
      await page.locator('flt-semantics-placeholder').evaluate(node => node.click());
    };

    await page.goto(url);
    await enableSemantics();

    const tab = name => page.getByRole('button', { name: new RegExp(`^${name}( Tab \\d of \\d)?$`) });
    if (process.env.CHATVAULT_EDGE_FOLDER_IMPORT === '1') {
      const { checkFolderImport } = require('./check_edge_folder_import.cjs');
      await checkFolderImport({ page, button, details, makeZip, label });
      assert.deepEqual(errors, []);
      assert.deepEqual(external, []);
      return;
    }
    if (process.env.CHATVAULT_EDGE_RELEASE_AUDIT === '1') {
      const { checkRelease } = require('./check_edge_release.cjs');
      await checkRelease({ page, tab, button, label, reader, snapshot, details });
      assert.deepEqual(errors, []);
      assert.deepEqual(external, []);
      return;
    }
    await tab('Calls').click();
    await label('Import a WhatsApp chat to see its call records.').waitFor();
    await tab('Settings').click();
    await label('Light theme').waitFor();
    await tab('Chats').click();

    await button('Import a WhatsApp export').click();
    if (process.env.CHATVAULT_UI_CAPTURES) {
      await button('Choose file').waitFor();
      assert.match(await snapshot(), /Choose a WhatsApp export/);
      await page.screenshot({ path: path.join(process.env.CHATVAULT_UI_CAPTURES, `import-select-${width}.png`) });
    }
    await importFile('First.txt', [
      'Synthetic export preamble',
      original,
      '[02/06/26, 4:30:01 PM] You: [Forwarded] <document omitted> Fees example.pdf',
      '[02/06/26, 4:31:01 PM] Friend: <image omitted> An indoor court\n\nAre you in?',
      '[02/06/26, 4:32:01 PM] Friend: [Forwarded] Shared text from another chat',
    ].join('\n'));
    await button('Save and open chat').waitFor();
    const review = await snapshot();
    assert.match(review, /First\.txt/);
    assert.match(review, /Personal chat/);
    assert.match(review, /Import notes/);
    if (process.env.CHATVAULT_UI_CAPTURES) {
      await page.screenshot({ path: path.join(process.env.CHATVAULT_UI_CAPTURES, `import-review-${width}.png`) });
    }
    assert.equal(await page.getByRole('heading', { name: 'Which sender are you?' }).count(), 0);
    assert.equal(await page.getByRole('button', { name: /Ambiguous date order/ }).count(), 0);
    await page.getByRole('textbox', { name: 'Chat name' }).click();
    await page.locator('input:focus').fill('Local contact');
    await button('Save and open chat').click();
    assert.match(await reader(), /Only in the first export/);
    assert.match(await reader(), /Local contact Shared message two/);
    assert.match(await reader(), /02\/June\/2026/);
    const forwardedMessages = await reader();
    assert.match(forwardedMessages, /Forwarded Fees example\.pdf Not included in export/);
    assert.match(forwardedMessages, /Forwarded/);
    assert.match(forwardedMessages, /Image Not included in export\s+An indoor court\s+Are you in\?/);
    assert.match(forwardedMessages, /Shared text from another chat/);
    assert.doesNotMatch(forwardedMessages, /\[Forwarded\]|<document omitted>|<image omitted>/);
    if (process.env.CHATVAULT_UI_CAPTURES) {
      await page.screenshot({ path: path.join(process.env.CHATVAULT_UI_CAPTURES, `forwarded-media-${width}.png`) });
    }
    await button('Add import').click();
    await importFile('Second.txt', appended);
    await label('I verified this export belongs to the same WhatsApp chat').click();
    await page.getByRole('group', { name: /2 matches · 0 possible duplicates kept/ }).waitFor();
    if (process.env.CHATVAULT_UI_CAPTURES) {
      await page.screenshot({ path: path.join(process.env.CHATVAULT_UI_CAPTURES, `import-append-${width}.png`) });
    }
    await button('Save and open chat').click();
    assert.match(await reader(), /Only in the second export/);
    assert.equal((await reader()).match(/Shared message one/g)?.length, 1);

    await button('Jump to date').click();
    await page.getByRole('button', { name: /June 3, 2026/ }).click();
    await button('Jump').click();
    await label('Visible date: 03/June/2026').waitFor();
    assert.match(await reader(), /Date-order check/);
    if (process.env.CHATVAULT_UI_CAPTURES) {
      await page.screenshot({ path: path.join(process.env.CHATVAULT_UI_CAPTURES, `reader-jump-date-${width}.png`) });
    }
    await page.mouse.move(width - 60, 240);
    await page.mouse.wheel(0, -320);
    await label('Visible date: 02/June/2026').waitFor();

    assert.equal(await button('Chat details').count(), 0);
    if (process.env.CHATVAULT_UI_CAPTURES) {
      await details.hover();
      await page.screenshot({ path: path.join(process.env.CHATVAULT_UI_CAPTURES, `reader-hover-${width}.png`) });
    }
    await details.focus();
    await page.keyboard.press('Enter');
    await button('Edit chat').click();
    await page.getByRole('textbox', { name: 'Local name' }).fill('Renamed archive');
    await button('Save').click();
    await page.getByRole('group', { name: /^Renamed archive/ }).waitFor();

    const selectPicture = async buffer => {
      const picker = page.waitForEvent('filechooser');
      await button('Add picture').click();
      await (await picker).setFiles({ name: 'Avatar.jpg', mimeType: 'image/jpeg', buffer });
    };
    await selectPicture(Buffer.from('This is not a JPEG.'));
    await label('The file is not a PNG, JPEG, or WebP image.').first().waitFor();

    const picture = await page.evaluate(() => {
      const canvas = document.createElement('canvas');
      canvas.width = 640;
      canvas.height = 480;
      const context = canvas.getContext('2d');
      context.fillStyle = '#186331';
      context.fillRect(0, 0, canvas.width, canvas.height);
      return canvas.toDataURL('image/jpeg').split(',')[1];
    });
    await selectPicture(Buffer.from(picture, 'base64'));
    await button('Change picture').waitFor();
    await button('Remove picture').click();
    await button('Undo').click();
    await button('Undo').waitFor({ state: 'hidden' });
    await button('Change picture').waitFor();

    await page.reload();
    await enableSemantics();
    await button('WhatsApp export Renamed archive').click();
    assert.match(await reader(), /Only in the second export/);
    assert.match(await reader(), /Renamed archive Shared message two/);
    await details.click();
    await button('Change picture').waitFor();
    const omittedMedia = page.getByRole('button', { name: /Fees example\.pdf.*Not included in export/s });
    assert.equal(await omittedMedia.count(), 0);
    await button('Media').click();
    await page.getByRole('heading', { name: 'All media' }).waitFor();
    await omittedMedia.click();
    await reader();
    await details.click();
    const firstImport = page.getByRole('group', { name: 'First.txt', exact: true });
    const deleteFirst = async () => {
      await firstImport.getByRole('button', { name: 'Delete import' }).click();
      await page.getByText(/4 unique entries will be removed.*2 entries backed by other imports will stay/).waitFor();
      await page.getByRole('alertdialog').getByRole('button', { name: 'Delete import', exact: true }).click();
      await firstImport.waitFor({ state: 'hidden' });
      await button('Undo').waitFor();
    };
    await deleteFirst();
    await button('Undo').click();
    await firstImport.waitFor();
    await deleteFirst();
    await button('Undo').waitFor({ state: 'hidden', timeout: 12000 });
    await page.getByRole('group', { name: 'Second.txt', exact: true }).waitFor();
    await button('Back').click();
    const afterDelete = await reader();
    assert.match(afterDelete, /Shared message one/);
    assert.doesNotMatch(afterDelete, /Only in the first export/);
    await details.click();
    await button('Delete import').click();
    await page.getByRole('alertdialog').getByRole('button', { name: 'Delete import', exact: true }).click();
    await button('Import a WhatsApp export').waitFor({ timeout: 12000 });

    await tab('Settings').click();
    const dateOrderSetting = page.getByRole('button', { name: /^Import date order/ });
    await dateOrderSetting.click();
    await label('Month / day / year').click();
    await page.getByRole('button', { name: /^Import date order.*Month \/ day \/ year/ }).waitFor();
    await page.reload();
    await enableSemantics();

    const chatRow = name => page.getByRole('button', { name: new RegExp(`WhatsApp export.*${name}`) });
    const passwordDialog = () => page.getByRole('alertdialog');
    const typePassword = async (name, value) => {
      const field = passwordDialog().getByRole('textbox', { name });
      const editor = page.locator('input[type="password"]:focus');
      for (let retry = 0; retry < 3; retry++) {
        await field.click();
        await editor.press('End');
        await editor.fill(value);
        if (await editor.inputValue() === value) return;
      }
      throw new Error('The password field did not receive input.');
    };
    const enterPassword = async value => {
      await typePassword(/^Password/, value);
      await button('Open chat').click();
    };
    async function importLockedFixture(name, password, group = false) {
      await button('Import a WhatsApp export').or(button('Import exported chat')).click();
      const fixture = group
        ? original.replaceAll(' - You:', ' - Alex:') + '\n02/06/26, 4:28 PM - Taylor: Third sender' +
          '\n[02/06/26, 4:28:30 PM] - You added Taylor. Send message history'
        : original;
      await importFile(name + '.txt', fixture + '\n02/06/26, 4:29 PM - [Call]');
      await button('Save and open chat').waitFor();
      assert.match(await snapshot(), group ? /Group chat/ : /Personal chat/);
      await button('Save and open chat').click();
      const imported = await reader();
      assert.match(imported, /06\/February\/2026/);
      if (group) {
        assert.match(imported, /You added Taylor/);
        assert.doesNotMatch(imported, /- You added Taylor|Send message history/);
      }
      const back = button('Back');
      if (await back.isVisible()) await back.click();
      if (name === 'Lock one') {
        await tab('Calls').click();
        const callRow = page.getByRole('button', { name: /Lock one.*Call was made/s });
        await callRow.waitFor();
        const nameFilter = page.getByRole('textbox', { name: /Filter by chat name/ });
        await nameFilter.click();
        await nameFilter.fill('different name');
        await label('No calls match your filters.').waitFor();
        await button('Sort by date').click();
        await page.getByRole('menuitem', { name: 'Sort by name', exact: true }).click();
        await label('No calls match your filters.').waitFor();
        await button('Filter').click();
        await page.getByRole('button', { name: /^Start date.*06\/February\/2026/s }).click();
        await button('Select year February 2026').click();
        await page.getByRole('button', { name: '2024', exact: true }).click();
        await page.getByRole('button', { name: /February 5, 2024/ }).click();
        await button('OK').click();
        await page.getByRole('button', { name: /^Start date.*05\/February\/2024/s }).waitFor();
        await page.getByRole('button', { name: /^End date.*06\/February\/2026/s }).click();
        await page.getByRole('button', { name: /February 6, 2026/ }).click();
        await button('OK').click();
        await button('Apply').click();
        await label('05/February/2024 – 06/February/2026').waitFor();
        await label('No calls match your filters.').waitFor();
        await button('Clear name filter').click();
        await callRow.waitFor();
        await button('Clear date range').click();
        await callRow.waitFor();
        await tab('Chats').click();
      }
      await chatRow(name).click({ button: 'right' });
      await label('Pin').click();
      await chatRow(name).click({ button: 'right' });
      await label('Lock chat').click();
      await typePassword(/^Password/, password);
      await typePassword(/^Confirm password/, password);
      if (process.env.CHATVAULT_UI_CAPTURES && name === 'Lock one') {
        await page.screenshot({ path: path.join(process.env.CHATVAULT_UI_CAPTURES, `lock-${width}.png`) });
      }
      await button('Lock chat').click();
      await passwordDialog().waitFor({ state: 'hidden' });
      await page.getByRole('button', {
        name: new RegExp(`(?=.*WhatsApp export)(?=.*${name})(?=.*Locked)(?=.*Pinned)`),
      }).waitFor();
    }

    await importLockedFixture('Lock one', 'first chat password');
    await importLockedFixture('Lock two', 'second chat password', true);
    assert.equal(await page.getByRole('button', { name: /^Actions for/ }).count(), 0);
    if (process.env.CHATVAULT_UI_CAPTURES && width < 840) {
      await tab('Settings').click();
      await page.mouse.move(0, 0);
      await page.setViewportSize({ width, height: 240 });
      await page.evaluate(() => new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve))));
      for (const name of ['Calls', 'Chats', 'Settings']) {
        const bounds = await tab(name).boundingBox();
        assert(bounds && bounds.height >= 48);
      }
      await page.screenshot({ path: path.join(process.env.CHATVAULT_UI_CAPTURES, `navigation-${width}.png`) });
      await tab('Calls').hover();
      await page.screenshot({ path: path.join(process.env.CHATVAULT_UI_CAPTURES, `navigation-hover-${width}.png`) });
      await page.setViewportSize({ width, height: 1050 });
      await tab('Chats').click();
    }

    await tab('Calls').click();
    await label('Your imported chats contain no recognized call records.').waitFor();
    await tab('Chats').click();

    await chatRow('Lock one').click();
    await enterPassword('first chat password');
    assert.match(await reader(), /Only in the first export/);
    await details.click();
    await button('Calls').click();
    await page.getByRole('heading', { name: 'Chat calls' }).waitFor();
    const archivedCall = page.getByRole('button', { name: /Call was made.*06\/February\/2026, 4:29 PM/s });
    await archivedCall.waitFor();
    if (process.env.CHATVAULT_UI_CAPTURES) {
      // Let the Flutter route transition settle before taking the screenshot.
      await page.waitForTimeout(500);
      await page.screenshot({ path: path.join(process.env.CHATVAULT_UI_CAPTURES, `chat-calls-${width}.png`) });
    }
    await archivedCall.click();
    await reader();
    await button('Back').click();

    await chatRow('Lock one').click();
    for (const remaining of [2, 1, 0]) {
      await enterPassword('second chat password');
      if (remaining > 0) {
        await passwordDialog().getByRole('region', { name: 'Alert' })
          .getByText(new RegExp(`Incorrect password.*${remaining} attempt`)).waitFor();
      }
    }
    await passwordDialog().getByRole('region', { name: 'Alert' })
      .getByText('No attempts left today. Try again tomorrow.', { exact: true }).waitFor();
    await button('Close').click();
    await page.reload();
    await enableSemantics();
    await chatRow('Lock one').click();
    await passwordDialog().getByRole('region', { name: 'Alert' })
      .getByText('No attempts left today. Try again tomorrow.', { exact: true }).waitFor();
    assert(await button('Open chat').isDisabled());
    await button('Close').click();
    await chatRow('Lock two').click();
    await enterPassword('second chat password');
    await reader();
    await details.click();
    await label('Remove lock').click();
    await typePassword(/^Password/, 'first chat password');
    await passwordDialog().getByRole('button', { name: 'Remove lock', exact: true }).click();
    await passwordDialog().getByRole('region', { name: 'Alert' })
      .getByText(/Incorrect password.*2 attempts/).waitFor();
    await button('Cancel').click();
    await passwordDialog().waitFor({ state: 'hidden' });
    await button('Remove lock').click();
    await typePassword(/^Password/, 'second chat password');
    await passwordDialog().getByRole('button', { name: 'Remove lock', exact: true }).click();
    await passwordDialog().waitFor({ state: 'hidden' });
    await label('Remove lock').waitFor({ state: 'hidden' });
    await button('Back').click();
    await button('Back').click();
    const unlockedRow = await chatRow('Lock two').ariaSnapshot();
    assert.match(unlockedRow, /Pinned/);
    assert.doesNotMatch(unlockedRow, /Locked/);

    await page.reload();
    await enableSemantics();
    await tab('Calls').click();
    await page.getByRole('button', { name: /Lock two.*Call was made/s }).waitFor();
    await tab('Chats').click();
    await chatRow('Lock two').click();
    assert.match(await reader(), /Only in the first export/);
    if (await button('Back').isVisible()) await button('Back').click();

    await tab('Settings').click();
    await page.getByRole('button', { name: /^Export all chats/ }).click();
    const bulkPending = page.waitForEvent('download');
    await button('Text only').click();
    const bulkText = await readFile(await (await bulkPending).path(), 'utf8');
    const bulkChats = bulkText.trim().split('\n').map(line => JSON.parse(line))
      .filter(row => row.type === 'chat').map(row => row.data);
    assert.ok(bulkChats.some(chat => chat.name === 'Lock two'));
    assert.ok(bulkChats.every(chat => chat.name !== 'Lock one' && !('lock' in chat)));
    await button('Back').click();
    await tab('Chats').click();

    const deleteLockedChat = async () => {
      await chatRow('Lock one').click({ button: 'right' });
      await label('Delete').click();
      await button('Delete chat').click();
      await chatRow('Lock one').waitFor({ state: 'hidden' });
      await button('Undo').waitFor();
    };
    await deleteLockedChat();
    await button('Undo').click();
    await chatRow('Lock one').waitFor();
    await deleteLockedChat();
    await button('Undo').waitFor({ state: 'hidden', timeout: 12000 });
    await chatRow('Lock two').waitFor();

    const archiveState = seed => page.evaluate(async seed => {
      const db = await new Promise((resolve, reject) => {
        const open = indexedDB.open('chatvault', 1);
        open.onsuccess = () => resolve(open.result);
        open.onerror = () => reject(open.error);
      });
      try {
        return await new Promise((resolve, reject) => {
          const tx = db.transaction('archive', seed ? 'readwrite' : 'readonly');
          const store = tx.objectStore('archive');
          const read = store.get('state');
          let state;
          read.onsuccess = () => {
            state = JSON.parse(read.result);
            if (seed) {
              const chat = Object.values(state.chats).find(chat => chat.name === 'Lock two');
              const attachment = { id: 'synthetic-attachment', name: 'receipt.txt', mimeType: 'text/plain' };
              chat.messages[0].attachments = [attachment];
              chat.attachmentBytes = { [attachment.id]: 'cmVjZWlwdA==' };
              store.put(JSON.stringify(state), 'state');
            }
          };
          tx.oncomplete = () => resolve(state);
          tx.onabort = () => reject(tx.error);
        });
      } finally {
        db.close();
      }
    }, seed);
    const before = await archiveState(true);
    await page.reload();
    await enableSemantics();
    const download = async name => {
      const pending = page.waitForEvent('download');
      await button(name).click();
      return readFile(await (await pending).path());
    };
    await chatRow('Lock two').click();
    await reader();
    await details.click();
    await button('Export chat').click();
    await button('Text only').waitFor();
    const textChoice = await button('Text only').boundingBox();
    const zipChoice = await button('Include media in ZIP').boundingBox();
    assert.ok(Math.round(textChoice.height) >= 48 && Math.round(zipChoice.height) >= 48,
      `Expected 48 px export buttons, got ${textChoice.height} and ${zipChoice.height}`);
    assert.ok(Math.round(zipChoice.y - textChoice.y - textChoice.height) >= 12);
    const zip = await download('Include media in ZIP');
    assert.equal(zip.subarray(0, 2).toString(), 'PK');
    const textBackup = await download('Text only');
    const rows = textBackup.toString().trim().split('\n').map(line => JSON.parse(line));
    assert.equal(rows.length, 3);
    assert.equal(rows[1].data.name, 'Lock two');
    assert.equal(rows[1].data.messages[0].attachments, undefined);

    page = await browser.newPage({ viewport: { width, height: 1050 } });
    page.setDefaultTimeout(8000);
    page.on('pageerror', error => errors.push(error.stack ?? error.message));
    await page.goto(url);
    await enableSemantics();
    await tab('Settings').click();
    await button('Restore backup').click();
    const chooseBackup = async (name, buffer, buttonName = 'Choose backup') => {
      const pending = page.waitForEvent('filechooser');
      await button(buttonName).click();
      await (await pending).setFiles({ name, mimeType: 'application/octet-stream', buffer });
    };
    await chooseBackup('round-trip.zip', zip);
    await button('Restore 1 new chats').click();
    await page.getByRole('heading', { name: 'Restore backup' }).waitFor({ state: 'hidden' });
    await label('1 chats restored.').first().waitFor();
    const restored = await archiveState(false);
    const originalChat = Object.values(before.chats).find(chat => chat.name === 'Lock two');
    const restoredChat = Object.values(restored.chats).find(chat => chat.name === 'Lock two');
    assert.deepEqual(restoredChat.messages.map(message => message.id), originalChat.messages.map(message => message.id));
    assert.deepEqual(restoredChat.messages[0].attachments, originalChat.messages[0].attachments);
    await tab('Chats').click();
    await chatRow('Lock two').click();
    await reader();
    assert.equal((await download('receipt.txt')).toString(), 'receipt');
    if (await button('Back').isVisible()) await button('Back').click();
    await tab('Settings').click();
    await button('Restore backup').click();
    await chooseBackup('round-trip.zip', zip);
    await label('1 chats already have the same archive ID and will be skipped.').waitFor();
    await chooseBackup('damaged.zip', zip.subarray(0, zip.length - 22), 'Choose another backup');
    await page.getByRole('main').getByText('Choose an intact ChatVault backup within the 64 MiB limit.', { exact: true }).waitFor();
    await page.reload();
    await enableSemantics();
    assert.deepEqual(await archiveState(false), restored);
    await tab('Chats').click();

    const zipText = [
      '[2026.06.02, 4:25:00 PM] 🎧: sample.pdf (file attached)',
      '[2026.06.02, 4:26:00 PM] Friend: missing.jpg (file attached)',
      '[2026.06.02, 4:27:00 PM] 🎧: pixel.png (file attached)',
      '[2026.06.02, 4:28:00 PM] Friend: clip.webm (file attached)',
    ].join('\n');
    const pixel = Buffer.from(await page.evaluate(() => {
      const canvas = document.createElement('canvas');
      canvas.width = canvas.height = 2;
      canvas.getContext('2d').fillRect(0, 0, 2, 2);
      return canvas.toDataURL().split(',')[1];
    }), 'base64');
    const clip = Buffer.from(await page.evaluate(async () => {
      const canvas = document.createElement('canvas');
      canvas.width = canvas.height = 64;
      const context = canvas.getContext('2d');
      const stream = canvas.captureStream(20);
      const recorder = new MediaRecorder(stream, { mimeType: 'video/webm' });
      const data = [];
      recorder.ondataavailable = event => data.push(event.data);
      const stopped = new Promise(resolve => recorder.onstop = resolve);
      recorder.start();
      for (let frame = 0; frame < 8; frame++) {
        context.fillStyle = frame % 2 ? '#222' : '#ddd';
        context.fillRect(0, 0, 64, 64);
        await new Promise(resolve => setTimeout(resolve, 60));
      }
      recorder.stop();
      await stopped;
      stream.getTracks().forEach(track => track.stop());
      return Array.from(new Uint8Array(await new Blob(data).arrayBuffer()));
    }));
    const zipImport = makeZip({
      'ZIP example.txt': zipText,
      'media/sample.pdf': '%PDF-1.4 sample',
      'media/pixel.png': pixel,
      'media/clip.webm': clip,
      'media/extra.pdf': '%PDF-1.4 unattached',
    });
    const pickImport = async files => {
      const pending = page.waitForEvent('filechooser');
      await button('Choose file').click();
      await (await pending).setFiles(files);
    };
    const zipFile = { name: 'WhatsApp.zip', mimeType: 'application/zip', buffer: zipImport };
    await button('Import a WhatsApp export').or(button('Import exported chat')).click();
    await pickImport([{ ...zipFile, buffer: zipImport.subarray(0, zipImport.length - 22) }]);
    await label('This ZIP is damaged, unsupported, or exceeds the import limits.').waitFor();
    assert.deepEqual(await archiveState(false), restored);
    await pickImport([zipFile]);
    await page.getByRole('group', { name: /3 of 4 named attachments matched.*missing\.jpg.*extra\.pdf/ }).waitFor();
    await button('Back').click();
    assert.deepEqual(await archiveState(false), restored);

    await button('Import a WhatsApp export').or(button('Import exported chat')).click();
    await pickImport([
      { name: 'Loose example.txt', mimeType: 'text/plain', buffer: Buffer.from(zipText) },
      { name: 'sample.pdf', mimeType: 'application/pdf', buffer: Buffer.from('%PDF-1.4 sample') },
    ]);
    await page.getByRole('group', { name: /1 of 4 named attachments matched/ }).waitFor();
    await button('Back').click();
    assert.deepEqual(await archiveState(false), restored);

    await button('Import a WhatsApp export').or(button('Import exported chat')).click();
    await pickImport([zipFile]);
    await page.getByRole('group', { name: /3 of 4 named attachments matched/ }).waitFor();
    await page.getByRole('switch', { name: /Keep 1 unattached files/ }).click();
    await page.getByRole('heading', { name: 'Which sender are you?' }).waitFor();
    await page.getByRole('button', { name: /Keep original sender labels/ })
      .or(page.getByRole('combobox', { name: /Keep original sender labels|Sender in the export/ }))
      .first().click();
    await label('🎧').click();
    await button('Save and open chat').click();
    await reader();
    assert.equal((await download('sample.pdf')).toString(), '%PDF-1.4 sample');
    await button('pixel.png').click();
    await page.getByRole('img', { name: 'pixel.png' }).waitFor();
    await button('Close').click();
    await button('clip.webm').click();
    const player = page.locator('video[aria-label="clip.webm"]');
    await player.waitFor();
    await player.evaluate(async video => {
      video.muted = true;
      await video.play();
    });
    assert.ok(await player.evaluate(async video => {
      for (let attempt = 0; attempt < 20 && video.currentTime === 0; attempt++) {
        await new Promise(resolve => setTimeout(resolve, 50));
      }
      return video.currentTime > 0;
    }));
    await button('Close').click();
    await player.waitFor({ state: 'detached' });
    await page.getByRole('button', { name: 'Chat details for ZIP example' }).click();
    assert.equal(await label('Unattached files').count(), 0);
    await button('Media').click();
    await page.getByRole('heading', { name: 'All media' }).waitFor();
    await page.getByRole('button', { name: /missing\.jpg.*Media not found/s }).waitFor();
    await label('Unattached files').waitFor();
    if (process.env.CHATVAULT_UI_CAPTURES) {
      // Let the Flutter route transition settle before taking the screenshot.
      await page.waitForTimeout(500);
      await page.screenshot({ path: path.join(process.env.CHATVAULT_UI_CAPTURES, `chat-media-${width}.png`) });
    }
    assert.equal((await download('extra.pdf')).toString(), '%PDF-1.4 unattached');
    await button('Back').click();
    await label('Chat details').waitFor();
    await button('Calls').click();
    await label('No call records in this chat.').waitFor();
    const savedZip = Object.values((await archiveState(false)).chats).find(chat => chat.name === 'ZIP example');
    assert.equal(Object.keys(savedZip.attachmentBytes).length, 4);
    assert.equal(savedZip.ownSender, '🎧');
    assert.equal(savedZip.messages[0].sourceSender, '🎧');
    assert.equal(savedZip.messages[0].side, 'out');
    assert.equal(savedZip.messages[1].attachments, undefined);
    assert.equal(savedZip.messages[1].side, 'in');

    assert.deepEqual(errors, []);
    assert.deepEqual(external, []);
    console.log('Edge archive smoke check passed.');
  } catch (error) {
    if (page) console.error(await page.locator('body').ariaSnapshot());
    throw error;
  } finally {
    await browser?.close();
    await new Promise(resolve => server.close(resolve));
  }
}

check().catch(error => {
  console.error(error);
  process.exitCode = 1;
});
