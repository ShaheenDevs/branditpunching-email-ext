const EMAIL_RE = /[a-zA-Z0-9.!#$%&'*+/=?^_\x60{|}~-]+@[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?(?:\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)+/g;

function decodeEntities(value) {
  return value.replace(/&commat;/gi, '@').replace(/&#64;|&#x40;/gi, '@')
    .replace(/&period;|&#46;|&#x2e;/gi, '.').replace(/&amp;/gi, '&')
    .replace(/&nbsp;/gi, ' ');
}

function extractEmails(html) {
  const found = new Map();
  const add = (candidate, source) => {
    const email = candidate.toLowerCase().replace(/^[<("'\s]+|[>),;:!?'\"\s]+$/g, '').replace(/[.,;:!?]+$/, '');
    if (!email || email.length > 254 || email.includes('..')) return;
    const at = email.lastIndexOf('@');
    if (at < 1 || at === email.length - 1 || !email.slice(at + 1).includes('.')) return;
    const previous = found.get(email) || {email, sources: []};
    if (!previous.sources.includes(source)) previous.sources.push(source);
    found.set(email, previous);
  };
  const visibleHtml = html
    .replace(/<!--[\s\S]*?-->/g, ' ')
    .replace(/<(script|style|template|noscript|svg|head)\b[^>]*>[\s\S]*?<\/\1\s*>/gi, ' ')
    .replace(/<([a-z][\w:-]*)\b[^>]*(?:\shidden\b|aria-hidden\s*=\s*["']true["']|style\s*=\s*["'][^"']*(?:display\s*:\s*none|visibility\s*:\s*hidden))[^>]*>[\s\S]*?<\/\1\s*>/gi, ' ');
  const text = decodeEntities(visibleHtml.replace(/<[^>]+>/g, ' '));
  for (const match of text.matchAll(EMAIL_RE)) add(match[0], 'Visible page text');
  for (const match of visibleHtml.matchAll(/href\s*=\s*["']mailto:([^"'?#]+)[^"']*["']/gi)) {
    let recipients = match[1];
    try { recipients = decodeURIComponent(recipients); } catch (_) {}
    recipients.split(/[;,]/).forEach(value => add(value, 'Mailto link'));
  }
  return [...found.values()].sort((a, b) => a.email.localeCompare(b.email));
}

function isPublicWebUrl(value) {
  const url = new URL(value);
  if (!['http:', 'https:'].includes(url.protocol) || url.username || url.password) return false;
  const host = url.hostname.toLowerCase().replace(/^\[|\]$/g, '');
  if (host === 'localhost' || host === '::1' || host.startsWith('fe80:') || host.startsWith('fc') || host.startsWith('fd') || host.endsWith('.localhost') || host.endsWith('.local')) return false;
  const parts = host.split('.').map(Number);
  if (parts.length === 4 && parts.every(n => Number.isInteger(n) && n >= 0 && n <= 255)) {
    if (parts[0] === 10 || parts[0] === 127 || parts[0] === 0 ||
        (parts[0] === 169 && parts[1] === 254) ||
        (parts[0] === 172 && parts[1] >= 16 && parts[1] <= 31) ||
        (parts[0] === 192 && parts[1] === 168)) return false;
  }
  return true;
}

chrome.runtime.onMessage.addListener((message, sender, sendResponse) => {
  if (message?.type !== 'BRANDIT_BULK_SCAN') return;
  (async () => {
    const records = [], errors = [];
    for (const url of message.urls || []) {
      const controller = new AbortController();
      const timeout = setTimeout(() => controller.abort(), 12000);
      try {
        if (!isPublicWebUrl(url)) throw new Error('Only public HTTP and HTTPS webpages can be scanned.');
        const response = await fetch(url, {
          credentials: 'omit', redirect: 'follow', signal: controller.signal,
          headers: {'Accept': 'text/html,application/xhtml+xml'},
        });
        if (!response.ok) throw new Error('HTTP ' + response.status);
        const type = response.headers.get('content-type') || '';
        if (!/text\/html|application\/xhtml\+xml/i.test(type)) throw new Error('The URL did not return an HTML page.');
        const reader = response.body?.getReader();
        let html = '';
        if (reader) {
          const decoder = new TextDecoder();
          let size = 0;
          while (true) {
            const {done, value} = await reader.read();
            if (done) break;
            size += value.byteLength;
            if (size > 2 * 1024 * 1024) {
              await reader.cancel();
              throw new Error('Page exceeds the 2 MB scan limit.');
            }
            html += decoder.decode(value, {stream: true});
          }
          html += decoder.decode();
        } else {
          html = await response.text();
          if (new TextEncoder().encode(html).byteLength > 2 * 1024 * 1024) {
            throw new Error('Page exceeds the 2 MB scan limit.');
          }
        }
        records.push({
          url: response.url || url,
          title: decodeEntities((html.match(/<title[^>]*>([\s\S]*?)<\/title>/i)?.[1] || '').replace(/<[^>]+>/g, '').trim()),
          scannedAt: new Date().toISOString(),
          emails: extractEmails(html),
        });
      } catch (error) {
        errors.push({url, error: error?.name === 'AbortError' ? 'Request timed out after 12 seconds.' : (error?.message || 'Request failed')});
      } finally {
        clearTimeout(timeout);
      }
    }
    sendResponse({ok: true, records, errors});
  })().catch(error => sendResponse({ok: false, error: error?.message || 'Bulk scan failed'}));
  return true;
});
