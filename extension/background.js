const EMAIL_RE = /[a-zA-Z0-9.!#$%&'*+/=?^_`{|}~-]+@[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?(?:\\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)+/g;

function decodeEntities(value) {
  return value.replace(/&commat;/gi, '@').replace(/&#64;|&#x40;/gi, '@')
    .replace(/&period;|&#46;|&#x2e;/gi, '.').replace(/&amp;/gi, '&')
    .replace(/&nbsp;/gi, ' ');
}

function extractEmails(html) {
  const found = new Map();
  const add = (candidate, source) => {
    const email = candidate.toLowerCase().replace(/^[<("'\s]+|[>),;:!?'"\s]+$/g, '').replace(/[.,;:!?]+$/, '');
    if (!email || email.length > 254 || email.includes('..')) return;
    const at = email.lastIndexOf('@');
    if (at < 1 || at === email.length - 1 || !email.slice(at + 1).includes('.')) return;
    const previous = found.get(email) || {email, sources: []};
    if (!previous.sources.includes(source)) previous.sources.push(source);
    found.set(email, previous);
  };
  const text = decodeEntities(html
    .replace(/<!--[\\s\\S]*?-->/g, ' ')
    .replace(/<(script|style|template|noscript|svg|head)\\b[^>]*>[\\s\\S]*?<\\/\\1\\s*>/gi, ' ')
    .replace(/<[^>]+>/g, ' '));
  for (const match of text.matchAll(EMAIL_RE)) add(match[0], 'Visible page text');
  for (const match of html.matchAll(/href\\s*=\\s*["']mailto:([^"'?#]+)[^"']*["']/gi)) {
    let recipients = match[1];
    try { recipients = decodeURIComponent(recipients); } catch (_) {}
    recipients.split(/[;,]/).forEach(value => add(value, 'Mailto link'));
  }
  return [...found.values()].sort((a, b) => a.email.localeCompare(b.email));
}

chrome.runtime.onMessage.addListener((message, sender, sendResponse) => {
  if (message?.type !== 'BRANDIT_BULK_SCAN') return;
  (async () => {
    const records = [], errors = [];
    for (const url of message.urls || []) {
      try {
        const parsed = new URL(url);
        if (!['http:', 'https:'].includes(parsed.protocol)) throw new Error('Unsupported URL scheme');
        const controller = new AbortController();
        const timeout = setTimeout(() => controller.abort(), 12000);
        let response;
        try {
          response = await fetch(parsed.href, {
            credentials: 'omit', redirect: 'follow', signal: controller.signal,
            headers: {'Accept': 'text/html,application/xhtml+xml'},
          });
        } finally { clearTimeout(timeout); }
        if (!response.ok) throw new Error(`HTTP ${response.status}`);
        const type = response.headers.get('content-type') || '';
        if (!/text\\/html|application\\/xhtml\\+xml/i.test(type)) throw new Error('The URL did not return an HTML page.');
        const reader = response.body?.getReader();
        let html = '';
        if (reader) {
          const decoder = new TextDecoder();
          let size = 0;
          while (true) {
            const {done, value} = await reader.read();
            if (done) break;
            size += value.byteLength;
            if (size > 2 * 1024 * 1024) { await reader.cancel(); throw new Error('Page exceeds the 2 MB scan limit.'); }
            html += decoder.decode(value, {stream: true});
          }
          html += decoder.decode();
        } else {
          html = await response.text();
          if (html.length > 2 * 1024 * 1024) throw new Error('Page exceeds the 2 MB scan limit.');
        }
        records.push({
          url: response.url || url,
          title: (html.match(/<title[^>]*>([\\s\\S]*?)<\\/title>/i)?.[1] || '').replace(/<[^>]+>/g, '').trim(),
          scannedAt: new Date().toISOString(),
          emails: extractEmails(html),
        });
      } catch (error) {
        errors.push({url, error: error?.name === 'AbortError' ? 'Request timed out after 12 seconds.' : (error?.message || 'Request failed')});
      }
    }
    sendResponse({ok: true, records, errors});
  })().catch(error => sendResponse({ok: false, error: error?.message || 'Bulk scan failed'}));
  return true;
});
