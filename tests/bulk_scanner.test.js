const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const path = require('node:path');

const source = fs.readFileSync(path.join(__dirname, '..', 'extension', 'background.js'), 'utf8');

function createWorker(fetchImpl) {
  let listener;
  const context = {
    chrome: {runtime: {onMessage: {addListener: callback => { listener = callback; }}}},
    fetch: fetchImpl,
    URL,
    AbortController,
    TextDecoder,
    TextEncoder,
    Date,
    setTimeout,
    clearTimeout,
  };
  vm.runInNewContext(source, context);
  return async (urls) => new Promise((resolve) => {
    const keepAlive = listener({type: 'BRANDIT_BULK_SCAN', urls}, {}, resolve);
    assert.equal(keepAlive, true);
  });
}

test('bulk scan extracts visible text and mailto recipients but ignores scripts', async () => {
  const html = '<html><head><title>Contact</title></head><body>' +
    '<script>hidden@example.com</script><div hidden>private@example.net</div>' +
    '<div style="display:none">css-hidden@example.net</div>' +
    '<a hidden href="mailto:hidden-link@example.net">Hidden contact</a><p>Visible Team@Example.com</p>' +
    '<a href="mailto:sales%40example.com,info@example.org?subject=Hi">Email</a></body></html>';
  const run = createWorker(async url => ({
    ok: true, status: 200, url,
    headers: {get: () => 'text/html; charset=utf-8'},
    text: async () => html,
  }));
  const result = await run(['https://example.com/contact']);
  assert.equal(result.records.length, 1);
  assert.deepEqual(
    JSON.parse(JSON.stringify(result.records[0].emails.map(item => item.email))),
    ['info@example.org', 'sales@example.com', 'team@example.com'],
  );
  assert.equal(result.errors.length, 0);
});

test('bulk scan rejects private network URLs without fetching them', async () => {
  let fetched = false;
  const run = createWorker(async () => { fetched = true; throw new Error('should not fetch'); });
  const result = await run(['http://192.168.1.1/admin']);
  assert.equal(fetched, false);
  assert.equal(result.records.length, 0);
  assert.match(result.errors[0].error, /public HTTP and HTTPS/);
});

test('bulk scan reports non-HTML responses as errors', async () => {
  const run = createWorker(async url => ({
    ok: true, status: 200, url,
    headers: {get: () => 'application/pdf'},
    text: async () => 'not html',
  }));
  const result = await run(['https://example.com/file.pdf']);
  assert.equal(result.records.length, 0);
  assert.match(result.errors[0].error, /HTML page/);
});
