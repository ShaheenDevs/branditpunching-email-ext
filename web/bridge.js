(() => {
  const pattern = /[a-zA-Z0-9.!#$%&'*+/=?^_`{|}~-]+@[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?(?:\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)+/g;
  const normalize = value => String(value || '').toLowerCase().replace(/^mailto:/i, '').split('?')[0].trim().replace(/[.,;:]+$/, '');
  const unique = values => [...new Set(values.map(normalize).filter(e => { pattern.lastIndex = 0; return pattern.test(e) && e.length <= 254 && !e.includes('..'); }))];
  window.brandit = {
    async extractCurrentPage() {
      const [tab] = await chrome.tabs.query({active: true, currentWindow: true});
      if (!tab?.id || !/^https?:/.test(tab.url || '')) throw new Error('Open a regular HTTP or HTTPS webpage.');
      const injected = await chrome.scripting.executeScript({target: {tabId: tab.id}, files: ['content.js']});
      const data = injected?.[0]?.result;
      if (!data) throw new Error('Could not read this webpage.');
      return JSON.stringify({...data, emails: unique(data.emails || [])});
    },
    async getSaved() { return JSON.stringify((await chrome.storage.local.get({savedEmails: []})).savedEmails || []); },
    async clearSaved() { await chrome.storage.local.set({savedEmails: []}); return 'ok'; },
    async saveEmails(json) {
      const incoming = JSON.parse(json), current = (await chrome.storage.local.get({savedEmails: []})).savedEmails || [];
      const map = new Map(current.map(row => [row.email, row])); incoming.forEach(row => map.set(row.email, row));
      await chrome.storage.local.set({savedEmails: [...map.values()]}); return JSON.stringify({ok: true, count: map.size});
    },
    async copyText(text) { await navigator.clipboard.writeText(text); return 'ok'; },
    async exportCsv(json, filename) {
      const rows = JSON.parse(json), cols = ['email', 'source', 'title', 'date'];
      const q = v => '"' + String(v ?? '').replace(/"/g, '""') + '"';
      const csv = [cols.join(','), ...rows.map(row => cols.map(k => q(row[k])).join(','))].join('\r\n');
      const url = URL.createObjectURL(new Blob(['\uFEFF' + csv], {type: 'text/csv;charset=utf-8'}));
      try { await chrome.downloads.download({url, filename, saveAs: true}); } finally { setTimeout(() => URL.revokeObjectURL(url), 60000); }
      return 'ok';
    },
    async bulkScan(json) {
      const urls = JSON.parse(json).map(raw => { const u = new URL(raw); if (!['http:', 'https:'].includes(u.protocol)) throw new Error('Only HTTP/HTTPS URLs are supported.'); return u; });
      const origins = [...new Set(urls.map(u => u.origin + '/*'))];
      if (!await chrome.permissions.request({origins})) throw new Error('Website access permission was not granted.');
      const response = await chrome.runtime.sendMessage({type: 'BRANDIT_BULK_SCAN', urls: urls.map(u => u.href)});
      if (!response?.ok) throw new Error(response?.error || 'Bulk scan failed.'); return JSON.stringify(response);
    }
  };
})();
