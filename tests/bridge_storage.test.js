const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const path = require('node:path');

const source = fs.readFileSync(path.join(__dirname, '..', 'web', 'bridge.js'), 'utf8');

function createBridge() {
  const state = {};
  const downloads = [];
  let exportedBlob;
  const chrome = {
    storage: {
      local: {
        async get(key) { return {[key]: state[key]}; },
        async set(values) { Object.assign(state, values); },
      },
    },
    downloads: {async download(options) { downloads.push(options); return 1; }},
  };
  const window = {};
  const URLApi = {
    createObjectURL(blob) { exportedBlob = blob; return 'blob:brandit-test'; },
    revokeObjectURL() {},
  };
  vm.runInNewContext(source, {window, chrome, Blob, URL: URLApi, setTimeout: () => 0});
  return {brandit: window.brandit, state, downloads, getExportedBlob: () => exportedBlob};
}

test('saved contacts merge duplicates and preserve source metadata', async () => {
  const {brandit} = createBridge();
  await brandit.saveEmails(JSON.stringify([{
    email: 'Sales@Example.com', sources: ['Visible page text'], pageUrl: 'https://example.com',
  }]));
  await brandit.saveEmails(JSON.stringify([{
    email: 'sales@example.com', sources: ['Mailto link'], pageUrl: 'https://example.com/contact',
  }]));
  const saved = JSON.parse(await brandit.getSavedEmails());
  assert.equal(saved.length, 1);
  assert.equal(saved[0].email, 'sales@example.com');
  assert.deepEqual(JSON.parse(JSON.stringify(saved[0].sources)), ['Visible page text', 'Mailto link']);
  assert.deepEqual(JSON.parse(JSON.stringify(saved[0].pageUrls)), ['https://example.com', 'https://example.com/contact']);
  assert.ok(saved[0].savedAt);
});

test('saved contacts can be removed and cleared', async () => {
  const {brandit} = createBridge();
  await brandit.saveEmails(JSON.stringify([
    {email: 'one@example.com', sources: []},
    {email: 'two@example.com', sources: []},
  ]));
  await brandit.removeSavedEmail('one@example.com');
  assert.deepEqual(JSON.parse(await brandit.getSavedEmails()).map(item => item.email), ['two@example.com']);
  await brandit.clearSavedEmails();
  assert.deepEqual(JSON.parse(await brandit.getSavedEmails()), []);
});

test('CSV export downloads UTF-8 BOM data with escaped CSV fields', async () => {
  const {brandit, downloads, getExportedBlob} = createBridge();
  await brandit.exportCsv(JSON.stringify([{
    email: 'sales@example.com',
    sources: ['Visible page text'],
    pageTitle: 'Sales, "HQ"',
    pageUrl: 'https://example.com',
    pageTitles: ['Sales, "HQ"'],
    pageUrls: ['https://example.com'],
  }]));
  assert.equal(downloads.length, 1);
  assert.equal(downloads[0].filename, 'brandit-punching-emails.csv');
  const csv = await getExportedBlob().text();
  assert.equal(csv.charCodeAt(0), 0xFEFF);
  assert.ok(csv.includes('"Sales, ""HQ"""'));
});
