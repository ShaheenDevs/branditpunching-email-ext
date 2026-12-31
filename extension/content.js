(() => {
  // Match complete email-like tokens; final validation below rejects malformed addresses.
  const EMAIL_PATTERN = /[A-Z0-9.!#$%&'*+/=?^_`{|}~-]+@[A-Z0-9](?:[A-Z0-9-]{0,61}[A-Z0-9])?(?:\.[A-Z0-9](?:[A-Z0-9-]{0,61}[A-Z0-9])?)+/gi;
  const found = new Map();

  function normalize(candidate) {
    let value = String(candidate || '').trim();
    value = value.replace(/^mailto:/i, '');
    try { value = decodeURIComponent(value); } catch (_) { /* Keep original text if malformed. */ }
    value = value.split(/[?&#]/, 1)[0].trim();
    value = value.replace(/^[<([{"']+|[>),;:!?]}"']+$/g, '');
    value = value.replace(/[.,;:!?]+$/, '').toLowerCase();
    if (value.length > 254 || value.includes('..')) return null;
    const at = value.lastIndexOf('@');
    if (at <= 0 || at === value.length - 1) return null;
    const local = value.slice(0, at), domain = value.slice(at + 1);
    if (local.length > 64 || domain.length > 253 || !domain.includes('.')) return null;
    if (local.startsWith('.') || local.endsWith('.') || domain.startsWith('.') || domain.endsWith('.')) return null;
    if (/[\s<>()[\],;:"\\]/.test(value)) return null;
    return value;
  }

  function add(candidate, source) {
    const email = normalize(candidate);
    if (!email) return;
    const previous = found.get(email);
    if (previous) {
      if (!previous.sources.includes(source)) previous.sources.push(source);
    } else {
      found.set(email, {email, sources: [source]});
    }
  }

  // innerText excludes most hidden content and reflects text rendered to the user.
  const visibleText = document.body?.innerText || '';
  for (const match of visibleText.matchAll(EMAIL_PATTERN)) add(match[0], 'Visible page text');

  // mailto links may contain one or more recipients and URL-encoded addresses.
  document.querySelectorAll('a[href^="mailto:" i]').forEach(anchor => {
    if (typeof anchor.getClientRects === 'function' && anchor.getClientRects().length === 0) return;
    if (typeof window !== 'undefined' && typeof window.getComputedStyle === 'function') {
      const style = window.getComputedStyle(anchor);
      if (style.display === 'none' || style.visibility === 'hidden' || style.opacity === '0') return;
    }
    const raw = anchor.getAttribute('href') || '';
    let recipients = raw.replace(/^mailto:/i, '').split('?', 1)[0];
    try { recipients = decodeURIComponent(recipients); } catch (_) {}
    recipients.split(/[;,]/).forEach(address => add(address, 'Mailto link'));
  });

  return {
    url: location.href,
    title: document.title || location.hostname,
    emails: [...found.values()].sort((a, b) => a.email.localeCompare(b.email)),
    scannedAt: new Date().toISOString(),
  };
})();
