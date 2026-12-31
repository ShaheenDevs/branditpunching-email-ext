const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const path = require('node:path');

const source = fs.readFileSync(path.join(__dirname, '..', 'extension', 'content.js'), 'utf8');

function runExtractor({visibleText = '', mailto = []} = {}) {
  const anchors = mailto.map((entry) => ({
    getAttribute: () => typeof entry === 'string' ? entry : entry.href,
    getClientRects: () => typeof entry === 'string' || entry.visible !== false ? [{}] : [],
  }));
  const context = {
    document: {
      body: {innerText: visibleText},
      title: 'Example contact page',
      querySelectorAll: () => anchors,
    },
    location: {href: 'https://example.com/contact', hostname: 'example.com'},
    URL,
    Date,
    decodeURIComponent,
  };
  return vm.runInNewContext(source, context);
}

test('extracts addresses from visible page text and normalizes case', () => {
  const result = runExtractor({visibleText: 'Contact Sales@Example.com or SUPPORT@example.org.'});
  assert.deepEqual(JSON.parse(JSON.stringify(result.emails.map((item) => item.email))), [
    'sales@example.com', 'support@example.org',
  ]);
});

test('extracts multiple recipients from mailto links', () => {
  const result = runExtractor({mailto: ['mailto:Sales%40Example.com%2Chello@example.org;support@example.net?subject=Hello']});
  assert.deepEqual(JSON.parse(JSON.stringify(result.emails.map((item) => item.email))), [
    'hello@example.org', 'sales@example.com', 'support@example.net',
  ]);
});

test('deduplicates the same address across text and mailto sources', () => {
  const result = runExtractor({
    visibleText: 'sales@example.com',
    mailto: ['mailto:sales@example.com'],
  });
  assert.equal(result.emails.length, 1);
  assert.deepEqual(JSON.parse(JSON.stringify(result.emails[0].sources)), [
    'Visible page text', 'Mailto link',
  ]);
});

test('ignores malformed address-like text', () => {
  const result = runExtractor({visibleText: 'bad@@example.com, user@localhost, @example.com'});
  assert.equal(result.emails.length, 0);
});

test('ignores hidden mailto links', () => {
  const result = runExtractor({mailto: [
    {href: 'mailto:hidden@example.com', visible: false},
    'mailto:visible@example.com',
  ]});
  assert.deepEqual(JSON.parse(JSON.stringify(result.emails.map((item) => item.email))), [
    'visible@example.com',
  ]);
});
