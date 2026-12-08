const assert = require('node:assert/strict');
const { createServer } = require('node:http');
const { readFile } = require('node:fs/promises');
const path = require('node:path');
const { chromium } = require('playwright');

const root = path.resolve(process.env.CHATVAULT_WEB_BUILD ?? path.join(__dirname, '../build/web'));
const types = {
  '.html': 'text/html', '.js': 'application/javascript', '.json': 'application/json',
  '.wasm': 'application/wasm', '.png': 'image/png',
};

const original = [
  '11/17/26, 4:25 PM - Me: Only in the first export',
  '11/17/26, 4:26 PM - Me: Shared message one',
  '11/17/26, 4:27 PM - Friend: Shared message two',
].join('\n');
const appended = [
  '17/11/26, 4:26 PM - My export name: Shared message one',
  '17/11/26, 4:27 PM - Friend: Shared message two',
  '17/11/26, 4:28 PM - Friend: Only in the second export',
  '12/11/26, 4:29 PM - My export name: Date-order check',
].join('\n');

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
    page.on('pageerror', error => errors.push(error.message));
    const url = 'http://127.0.0.1:' + server.address().port;
    page.on('request', request => {
      if (!request.url().startsWith(url + '/') && /^https?:/.test(request.url())) {
        external.push(request.url());
      }
    });
    const button = name => page.getByRole('button', { name, exact: true });
    const label = name => page.getByText(name, { exact: true }).or(page.getByLabel(name, { exact: true }));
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
    await tab('Calls').click();
    await label('Import a WhatsApp chat to see its call records.').waitFor();
    await tab('Settings').click();
    await label('Light theme').waitFor();
    await tab('Chats').click();

    await label('Import a WhatsApp text export').click();
    await importFile('First.txt', original);
    await page.getByRole('button', { name: /Choose your sender name/ }).click();
    await page.getByRole('menuitem', { name: 'Me', exact: true }).click();
    await button('Save and open chat').click();
    assert.match(await reader(), /Only in the first export/);
    await button('Add import').click();
    await importFile('Conflict.txt', '11/17/26, 4:28 PM - Friend: Wrong sender selection');
    await page.getByRole('button', { name: /Choose your sender name/ }).click();
    await page.getByRole('menuitem', { name: 'Friend', exact: true }).click();
    await label('I verified this export belongs to the same WhatsApp chat').click();
    await label('That sender already belongs to another participant in this chat. Choose the sender who represents you.').waitFor();
    assert(await button('Save and open chat').isDisabled());
    await button('Back').click();

    await button('Add import').click();
    await importFile('Second.txt', appended);
    await page.getByRole('button', { name: /Day \/ month \/ year/ }).click();
    await page.getByRole('menuitem', { name: 'Keep uncertain', exact: true }).click();
    await page.getByRole('button', { name: /Keep uncertain/ }).click();
    await page.getByRole('menuitem', { name: 'Day / month / year', exact: true }).click();
    await page.getByRole('button', { name: /Choose your sender name/ }).click();
    await page.getByRole('menuitem', { name: 'My export name', exact: true }).click();
    await label('I verified this export belongs to the same WhatsApp chat').click();
    await label('2 matches · 0 possible duplicates kept').waitFor();
    await button('Save and open chat').click();
    assert.match(await reader(), /Only in the second export/);
    assert.equal((await reader()).match(/Shared message one/g)?.length, 1);

    await button('Chat details').click();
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

    await page.reload();
    await enableSemantics();
    await button('WhatsApp export Renamed archive').click();
    assert.match(await reader(), /Only in the second export/);
    await button('Chat details').click();
    await button('Change picture').waitFor();
    await page.getByRole('group', { name: 'First.txt', exact: true }).getByRole('button', { name: 'Delete import' }).click();
    await page.getByText(/1 unique entries will be removed.*2 entries backed by other imports will stay/).waitFor();
    await page.getByRole('alertdialog').getByRole('button', { name: 'Delete import', exact: true }).click();
    await page.getByRole('group', { name: 'First.txt', exact: true }).waitFor({ state: 'hidden' });
    await page.getByRole('group', { name: 'Second.txt', exact: true }).waitFor();
    await button('Back').click();
    const afterDelete = await reader();
    assert.match(afterDelete, /Shared message one/);
    assert.doesNotMatch(afterDelete, /Only in the first export/);
    await button('Chat details').click();
    await button('Delete import').click();
    await page.getByRole('alertdialog').getByRole('button', { name: 'Delete import', exact: true }).click();
    await label('Import a WhatsApp text export').waitFor();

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
