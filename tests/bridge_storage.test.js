const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const path = require('node:path');

const source = fs.readFileSync(path.join(__dirname, '..', 'web', 'bridge.js'), 'utf8');

function createBridge() {
  const state = {};
  const chrome = {
    storage: {
      local: {
        async get(key) { return {[key]: state[key]}; },
        async set(values) { Object.assign(state, values); },
      },
    },
  };
  const window = {};
  vm.runInNewContext(source, {window, chrome});
  return {brandit: window.brandit, state};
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
