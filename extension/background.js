const EMAIL_RE = /[a-zA-Z0-9.!#$%&'*+/=?^_`{|}~-]+@[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?(?:\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)+/g;
function extractEmails(html) {
  const found = new Set();
  for (const match of html.matchAll(EMAIL_RE)) found.add(match[0].toLowerCase().replace(/[.,;:]+$/, ''));
  return [...found];
}
chrome.runtime.onMessage.addListener((message, sender, sendResponse) => {
  if (message?.type !== 'BRANDIT_BULK_SCAN') return;
  (async () => {
    const records = [], errors = [];
    for (const url of message.urls || []) {
      try {
        const parsed = new URL(url);
        if (!['http:', 'https:'].includes(parsed.protocol)) throw new Error('Unsupported URL scheme');
        const response = await fetch(parsed.href, {credentials: 'omit', redirect: 'follow'});
        if (!response.ok) throw new Error(`HTTP ${response.status}`);
        records.push({url: response.url || url, emails: extractEmails(await response.text())});
      } catch (error) { errors.push({url, error: error?.message || 'Request failed'}); }
    }
    sendResponse({ok: true, records, errors});
  })().catch(error => sendResponse({ok: false, error: error?.message || 'Bulk scan failed'}));
  return true;
});
