const assert = require('node:assert/strict');
const { mkdir, mkdtemp, open, rm, writeFile } = require('node:fs/promises');
const os = require('node:os');
const path = require('node:path');

async function checkFolderImport({ page, button, details, makeZip, label }) {
  const browserErrors = [];
  page.on('pageerror', error => browserErrors.push(error.stack ?? error.message));
  page.on('console', message => {
    if (message.type() === 'error') browserErrors.push(message.text());
  });
  const temp = await mkdtemp(path.join(os.tmpdir(), 'chatvault-folder-'));
  try {
    const mixed = path.join(temp, 'mixed');
    const extra = path.join(temp, 'extra');
    await mkdir(mixed);
    await mkdir(extra);
    const transcript = i => {
      const [owner, contact] = i < 25 ? ['You', 'Sam'] : ['🎧', 'Sam Work'];
      return [
        `2026-06-01, 10:00:00 - ${owner}: Booked the room`,
        `2026-06-01, 10:01:00 - ${contact}: I will bring the keys`,
        `2026-06-01, 10:02:00 - ${owner}: See you there`,
        `2026-06-02, 10:00:00 - ${contact}: Message from export ${i}`,
        ...(i === 0 ? [`2026-06-02, 10:01:00 - ${contact}: receipt.pdf (file attached)`] : []),
      ].join('\n');
    };
    await Promise.all(Array.from({ length: 49 }, (_, i) =>
      writeFile(path.join(mixed, `archive-${String(i).padStart(2, '0')}.txt`), transcript(i))));
    await writeFile(path.join(mixed, 'archive-49.zip'), makeZip({ 'chat.txt': transcript(49) }));
    await writeFile(path.join(mixed, 'copy.txt'), transcript(0));
    await writeFile(path.join(mixed, 'notes.txt'), 'An unrelated shopping list.');
    await writeFile(path.join(mixed, 'receipt.pdf'), '%PDF-1.4 synthetic receipt');
    await writeFile(path.join(mixed, 'unrelated.txt'), '2026-06-01, 10:00:00 - You: Different chat');
    await writeFile(path.join(extra, 'append.txt'), transcript(50) +
      '\n2026-06-02, 10:03:00 - Sam Work: missing.jpg (file attached)');
    const movie = await open(path.join(mixed, 'unrelated.mp4'), 'w');
    try {
      await movie.truncate(65 * 1024 * 1024);
    } finally {
      await movie.close();
    }

    const pick = async directory => {
      const files = page.getByRole('radio', { name: 'Files', exact: true });
      assert.equal(await files.getAttribute('aria-checked'), 'true');
      await page.getByRole('radio', { name: 'Folder', exact: true }).click();
      if (process.env.CHATVAULT_UI_CAPTURES) {
        await page.waitForTimeout(450);
        await page.screenshot({ path: path.join(process.env.CHATVAULT_UI_CAPTURES, 'import-source.png') });
      }
      const chooser = page.waitForEvent('filechooser');
      await button('Choose folder').click();
      await (await chooser).setFiles(directory);
    };
    const library = () => page.evaluate(async () => {
      const db = await new Promise((resolve, reject) => {
        const request = indexedDB.open('chatvault', 1);
        request.onsuccess = () => resolve(request.result);
        request.onerror = reject;
      });
      try {
        return await new Promise((resolve, reject) => {
          const request = db.transaction('archive').objectStore('archive').get('state');
          request.onsuccess = () => resolve(Object.values(JSON.parse(request.result ?? '{}').chats ?? {}));
          request.onerror = reject;
        });
      } finally {
        db.close();
      }
    });

    const tab = name => page.getByRole('button', { name: new RegExp(`^${name}( Tab \\d of \\d)?$`) });
    const heading = name => page.getByRole('heading', { name, exact: true });
    await tab('Calls').click();
    await heading('Calls').waitFor();
    if (process.env.CHATVAULT_UI_CAPTURES) {
      await page.waitForTimeout(200);
      await page.screenshot({ path: path.join(process.env.CHATVAULT_UI_CAPTURES, 'navigation-calls.png') });
    }
    await tab('Chats').click();
    await heading('Chats').waitFor();
    const firstImport = button('Import a WhatsApp export');
    await firstImport.waitFor();
    assert.equal(await page.getByRole('textbox', { name: 'Search chat names' }).count(), 0);
    const holdImport = async name => {
      const bounds = await firstImport.boundingBox();
      assert(bounds);
      await page.reload();
      const semantics = page.locator('flt-semantics-placeholder');
      await semantics.waitFor({ state: 'attached' });
      await page.waitForTimeout(300);
      await page.mouse.move(bounds.x + bounds.width / 2, bounds.y + bounds.height / 2);
      await page.mouse.down();
      await page.waitForTimeout(180);
      await page.screenshot({ path: path.join(process.env.CHATVAULT_UI_CAPTURES, name) });
      await page.mouse.move(0, 0);
      await page.mouse.up();
      await semantics.evaluate(node => node.click());
      await firstImport.waitFor();
    };
    if (process.env.CHATVAULT_UI_CAPTURES) {
      await page.screenshot({ path: path.join(process.env.CHATVAULT_UI_CAPTURES, 'empty-chats.png') });
      await holdImport('import-pressed.png');
    }
    await page.emulateMedia({ reducedMotion: 'reduce' });
    await tab('Settings').press('Enter');
    await heading('Settings').waitFor();
    assert.equal(await tab('Settings').and(page.locator(':focus')).count(), 1);
    await tab('Chats').press('Enter');
    await heading('Chats').waitFor();
    if (process.env.CHATVAULT_UI_CAPTURES) await holdImport('import-pressed-reduced.png');
    await page.emulateMedia({ reducedMotion: 'no-preference' });
    await firstImport.press('Enter');
    await pick(mixed);
    await label('Do these exports belong to the same chat?').waitFor();
    const sameChat = button('Same chat');
    const differentChats = button('Different chats');
    const conversation = page.getByRole('button', { name: /Conversation 1 · 50 exports/ });
    await sameChat.click();
    await conversation.click();
    const firstFile = page.getByRole('checkbox', { name: /archive-00\.txt/ });
    await firstFile.waitFor();
    const beforeScroll = await sameChat.boundingBox();
    const fileBounds = await firstFile.boundingBox();
    await page.mouse.move(fileBounds.x + fileBounds.width / 2, fileBounds.y + fileBounds.height / 2);
    await page.mouse.wheel(0, 2600);
    await firstFile.waitFor({ state: 'hidden' });
    assert.deepEqual(await sameChat.boundingBox(), beforeScroll);
    assert.equal(await differentChats.isVisible(), true);
    assert.equal(await button('Continue to participants').isVisible(), true);
    if (process.env.CHATVAULT_UI_CAPTURES) {
      await page.screenshot({ path: path.join(process.env.CHATVAULT_UI_CAPTURES, 'conversation-choice.png') });
    }
    await differentChats.click();
    await page.getByRole('button', { name: /Conversation 2 · 1 export/ }).waitFor();
    assert.equal(await firstFile.isVisible(), false);
    if (process.env.CHATVAULT_UI_CAPTURES) {
      await page.waitForTimeout(300);
      await page.screenshot({ path: path.join(process.env.CHATVAULT_UI_CAPTURES, 'different-chats.png') });
    }
    await page.getByRole('radio', { name: /archive-00\.txt/ }).click();
    await button('Continue to participants').click();
    await page.getByRole('heading', { name: 'Who is You?' }).waitFor();
    await page.getByRole('textbox', { name: 'Chat name' }).click();
    await page.locator('input:focus').fill('Folder group');
    await page.getByRole('checkbox', { name: '🎧', exact: true }).click();
    await button('Assign names to a person').click();
    const dialog = page.getByRole('alertdialog');
    await dialog.getByRole('checkbox', { name: 'Sam', exact: true }).click();
    await dialog.getByRole('checkbox', { name: 'Sam Work', exact: true }).click();
    await dialog.getByRole('textbox', { name: 'Nickname' }).click();
    await page.locator('input:focus').fill('Sam');
    await button('Assign').click();
    await dialog.waitFor({ state: 'hidden' });
    await button('Review import').click();
    await button('Save and open chat').waitFor();
    const summary = await page.locator('body').ariaSnapshot();
    assert.match(summary, /Exports to import · 50/);
    assert.match(summary, /Exact copies skipped\s+1/);
    assert.match(summary, /Other files skipped\s+2/);
    if (process.env.CHATVAULT_UI_CAPTURES) {
      await page.waitForTimeout(300);
      await page.screenshot({ path: path.join(process.env.CHATVAULT_UI_CAPTURES, 'folder-review.png') });
    }
    assert.deepEqual(await library(), []);
    await button('Save and open chat').click();
    await details.waitFor();
    const [first] = await library();
    assert.equal(first.name, 'Folder group');
    assert.equal(Object.keys(first.sources).length, 50);
    assert.equal(first.sourceAliases['🎧'], first.sourceAliases.You);
    assert.equal(first.sourceAliases['Sam Work'], first.sourceAliases.Sam);
    assert.equal(first.messages.filter(message => message.text === 'Booked the room').length, 1);
    assert.equal(first.messages.filter(message => message.text === 'Different chat').length, 0);
    assert.equal(Object.keys(first.attachmentBytes).length, 1);

    await button('Back').click();
    await button('Import exported chat').click();
    await pick(extra);
    await page.getByText('Saves the selected exports as a separate chat.').waitFor();
    if (process.env.CHATVAULT_UI_CAPTURES) {
      await page.waitForTimeout(300);
      await page.screenshot({ path: path.join(process.env.CHATVAULT_UI_CAPTURES, 'import-destination.png') });
    }
    await page.getByRole('button', { name: /Create new chat/ })
      .or(page.getByRole('combobox', { name: /Import destination/ })).first().click();
    await label('Add to Folder group').click();
    await button('Continue to participants').click();
    await button('Review import').press('Enter');
    await button('Save and open chat').waitFor();
    assert.match(await page.locator('body').ariaSnapshot(), /Exports to import · 1/);
    await button('Save and open chat').click();
    await details.waitFor();
    const added = await library();
    assert.equal(added.length, 1);
    assert.equal(added[0].id, first.id);
    assert.equal(Object.keys(added[0].sources).length, 51);
    assert(added[0].messages.some(message => message.text === 'Message from export 50'));

    await button('Back').click();
    await button('Import exported chat').click();
    await pick(extra);
    await button('Continue to participants').click();
    const ownHeading = page.getByRole('heading', { name: 'Who is You?' });
    const contactHeading = page.getByRole('heading', { name: 'Private contact' });
    await ownHeading.waitFor();
    await page.getByRole('checkbox', { name: '🎧', exact: true }).click();
    await contactHeading.waitFor();
    const confirmContact = page.getByRole('checkbox', { name: 'This is the other person in the chat' });
    assert.equal(await button('Review import').isDisabled(), true);
    await confirmContact.click();
    await button('Review import').and(page.locator(':not([aria-disabled="true"])')).waitFor();
    if (process.env.CHATVAULT_UI_CAPTURES) {
      await page.locator('body').press('Home');
      await page.waitForTimeout(300);
      await page.screenshot({ path: path.join(process.env.CHATVAULT_UI_CAPTURES, 'participants-private.png') });
    }
    await button('Review import').click();
    await page.getByRole('heading', { name: 'Destination' }).waitFor();
    assert.match(await page.locator('body').ariaSnapshot(), /New private chat/);
    await page.getByRole('button', { name: /Missing or ambiguous\s+1/ }).click();
    await label('extra/append.txt · missing.jpg').waitFor();
    if (process.env.CHATVAULT_UI_CAPTURES) {
      await page.waitForTimeout(300);
      await page.screenshot({ path: path.join(process.env.CHATVAULT_UI_CAPTURES, 'review-private.png') });
    }
    const viewport = page.viewportSize();
    await page.setViewportSize({ width: viewport.width, height: 690 });
    await page.evaluate(() => new Promise(resolve => requestAnimationFrame(() => requestAnimationFrame(resolve))));
    const save = button('Save and open chat');
    await save.waitFor();
    const saveBounds = await save.boundingBox();
    assert.ok(saveBounds && saveBounds.y + saveBounds.height <= 690);
    await page.mouse.move(viewport.width / 2, 540);
    await page.mouse.wheel(0, 380);
    assert.deepEqual(await save.boundingBox(), saveBounds);
    await page.setViewportSize(viewport);
    assert.equal((await library()).length, 1);
  } catch (error) {
    if (browserErrors.length) console.error(browserErrors);
    throw error;
  } finally {
    await rm(temp, { recursive: true, force: true });
  }
  console.log('Edge folder import check passed.');
}

module.exports = { checkFolderImport };
