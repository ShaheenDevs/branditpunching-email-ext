(() => {
  window.brandit = window.brandit || {};
  const STORAGE_KEY = 'branditSavedEmails';
  const json = (value) => JSON.stringify(value);
  const parse = (value) => {
    try { return JSON.parse(value); } catch (_) { return null; }
  };
  const activeTab = async () => {
    const [tab] = await chrome.tabs.query({active: true, currentWindow: true});
    if (!tab?.id || !/^https?:/i.test(tab.url || '')) {
      throw new Error('This page cannot be scanned. Open a regular HTTP or HTTPS webpage.');
    }
    return tab;
  };
  Object.assign(window.brandit, {
    async extractCurrentPage() {
      const tab = await activeTab();
      const injected = await chrome.scripting.executeScript({
        target: {tabId: tab.id}, files: ['content.js'],
      });
      const data = injected?.[0]?.result;
      if (!data || !Array.isArray(data.emails)) throw new Error('The page scan did not return any results.');
      return json(data);
    },
    async getSavedEmails() {
      const result = await chrome.storage.local.get(STORAGE_KEY);
      return json(result[STORAGE_KEY] || []);
    },
    async saveEmails(raw) {
      const incoming = parse(raw);
      if (!Array.isArray(incoming)) throw new Error('Invalid email collection.');
      const stored = await chrome.storage.local.get(STORAGE_KEY);
      const saved = Array.isArray(stored[STORAGE_KEY]) ? stored[STORAGE_KEY] : [];
      const byEmail = new Map(saved.map(item => [item.email, item]));
      for (const item of incoming) {
        if (!item || typeof item.email !== 'string') continue;
        const key = item.email.trim().toLowerCase();
        if (!key) continue;
        const old = byEmail.get(key);
        byEmail.set(key, {
          ...old, ...item, email: key,
          sources: [...new Set([...(old?.sources || []), ...(item.sources || [])])],
          pageUrls: [...new Set([...(old?.pageUrls || (old?.pageUrl ? [old.pageUrl] : [])), ...(item.pageUrls || (item.pageUrl ? [item.pageUrl] : []))])],
          pageTitles: [...new Set([...(old?.pageTitles || (old?.pageTitle ? [old.pageTitle] : [])), ...(item.pageTitles || (item.pageTitle ? [item.pageTitle] : []))])],
          savedAt: old?.savedAt || new Date().toISOString(),
        });
      }
      const next = [...byEmail.values()].sort((a, b) => a.email.localeCompare(b.email));
      await chrome.storage.local.set({[STORAGE_KEY]: next});
      return json({ok: true, count: next.length, added: next.length - saved.length, emails: next});
    },
    async removeSavedEmail(email) {
      const stored = await chrome.storage.local.get(STORAGE_KEY);
      const next = (stored[STORAGE_KEY] || []).filter(item => item.email !== email);
      await chrome.storage.local.set({[STORAGE_KEY]: next});
      return json({ok: true, emails: next});
    },
    async clearSavedEmails() {
      await chrome.storage.local.set({[STORAGE_KEY]: []});
      return json({ok: true});
    },
    async copyText(value) {
      try {
        await navigator.clipboard.writeText(value);
      } catch (_) {
        const area = document.createElement('textarea');
        area.value = value;
        area.style.position = 'fixed';
        area.style.opacity = '0';
        document.body.appendChild(area);
        area.select();
        const copied = document.execCommand('copy');
        area.remove();
        if (!copied) throw new Error('Clipboard access was denied by the browser.');
      }
      return json({ok: true});
    },
    async exportCsv(raw) {
      const rows = parse(raw);
      if (!Array.isArray(rows)) throw new Error('Invalid CSV data.');
      const columns = ['email', 'sources', 'pageTitle', 'pageUrl', 'pageTitles', 'pageUrls', 'scannedAt', 'savedAt'];
      const quote = value => '"' + String(value ?? '').replace(/"/g, '""') + '"';
      const lines = [columns.join(','), ...rows.map(row => columns.map(key =>
        quote(['sources', 'pageTitles', 'pageUrls'].includes(key) ? (row[key] || []).join('; ') : row[key])
      ).join(','))];
      const blob = new Blob(['\uFEFF' + lines.join('\r\n')], {type: 'text/csv;charset=utf-8'});
      const url = URL.createObjectURL(blob);
      try {
        await chrome.downloads.download({
          url, filename: 'brandit-punching-emails.csv', saveAs: true,
        });
      } finally {
        setTimeout(() => URL.revokeObjectURL(url), 60000);
      }
      return json({ok: true, count: rows.length});
    },
    async bulkScan(raw) {
      const urls = parse(raw);
      if (!Array.isArray(urls) || !urls.length) throw new Error('Enter at least one URL.');
      const normalized = [...new Set(urls.map(value => {
        const url = new URL(String(value).trim());
        const host = url.hostname.toLowerCase();
        if (!['http:', 'https:'].includes(url.protocol) || url.username || url.password) {
          throw new Error('Only public HTTP and HTTPS URLs are supported.');
        }
        if (host === 'localhost' || host === '::1' || host.startsWith('fe80:') || host.startsWith('fc') || host.startsWith('fd') || host.endsWith('.localhost') || host.endsWith('.local') ||
            /^127\./.test(host) || /^10\./.test(host) || /^192\.168\./.test(host) ||
            /^172\.(1[6-9]|2[0-9]|3[01])\./.test(host) || /^169\.254\./.test(host)) {
          throw new Error('Local and private network addresses cannot be scanned.');
        }
        return url.href;
      }))];
      if (normalized.length > 20) throw new Error('You can scan up to 20 URLs per batch.');
      const origins = [...new Set(normalized.map(value => {
        const url = new URL(value);
        return url.protocol + '//' + url.hostname + '/*';
      }))];
      const granted = await chrome.permissions.request({origins});
      if (!granted) throw new Error('Site access was not granted. No pages were scanned.');
      const response = await chrome.runtime.sendMessage({type: 'BRANDIT_BULK_SCAN', urls: normalized});
      if (!response?.ok) throw new Error(response?.error || 'Bulk scan failed.');
      return json(response);
    },
  });
})();