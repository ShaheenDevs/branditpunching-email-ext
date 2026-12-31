(() => {
  window.brandit = window.brandit || {};
  const STORAGE_KEY = 'branditSavedEmails';
  const json = (value) => JSON.stringify(value);
  const EMAIL_RE = /[a-zA-Z0-9.!#$%&'*+/=?^_\x60{|}~-]+@[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?(?:\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)+/g;
  const isPublicSearchUrl = value => {
    const url=new URL(value);
    if(!['http:','https:'].includes(url.protocol)||url.username||url.password)return false;
    const host=url.hostname.toLowerCase().replace(/^\[|\]$/g,'');
    if(host==='localhost'||host==='::'||host==='::1'||host.endsWith('.localhost')||host.endsWith('.local')||host.startsWith('fe80:')||host.startsWith('fc')||host.startsWith('fd')||host.startsWith('2001:db8:'))return false;
    const parts=host.split('.').map(Number);
    if(parts.length===4&&parts.every(n=>Number.isInteger(n)&&n>=0&&n<=255)){
      if(parts[0]===0||parts[0]===10||parts[0]===127||(parts[0]===100&&parts[1]>=64&&parts[1]<=127)||(parts[0]===169&&parts[1]===254)||(parts[0]===172&&parts[1]>=16&&parts[1]<=31)||(parts[0]===192&&(parts[1]===168||(parts[1]===0&&(parts[2]===0||parts[2]===2))))||(parts[0]===198&&(parts[1]===18||parts[1]===19||(parts[1]===51&&parts[2]===100)))||(parts[0]===203&&parts[1]===0&&parts[2]===113)||parts[0]>=224)return false;
    }
    return true;
  };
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
      const columns = ['email', 'sources', 'pageTitle', 'pageUrl', 'pageTitles', 'pageUrls', 'queries', 'sourcePlatforms', 'lists', 'scannedAt', 'savedAt'];
      const quote = value => '"' + String(value ?? '').replace(/"/g, '""') + '"';
      const lines = [columns.join(','), ...rows.map(row => columns.map(key =>
        quote(['sources', 'pageTitles', 'pageUrls', 'queries', 'sourcePlatforms', 'lists'].includes(key) ? (row[key] || []).join('; ') : row[key])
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

    async getProviderSettings() {
      const result = await chrome.storage.local.get('branditProviderSettings');
      return json(result.branditProviderSettings || {});
    },
    async saveProviderSettings(raw) {
      const incoming = parse(raw) || {};
      const allowed = ['serpApiKey','googleApiKey','googleCx','youtubeApiKey','redditAccessToken','instagramAccessToken','instagramUserId'];
      const clean = {};
      for (const key of allowed) clean[key] = String(incoming[key] || '').trim();
      await chrome.storage.local.set({branditProviderSettings: clean});
      return json({ok:true});
    },
    async prepareSearch(raw) {
      const config = parse(raw);
      if (!config || !Array.isArray(config.urls)) throw new Error('Invalid search configuration.');
      const platforms = Array.isArray(config.platforms) ? config.platforms : [];
      if (!platforms.length) throw new Error('Select at least one search provider.');
      if (!config.urls.length && !platforms.some(value => value !== 'websites')) throw new Error('Add public website URLs or select a configured search provider.');
      const urls = [...new Set(config.urls.map(value => {
        const url = new URL(String(value).trim());
        if (!isPublicSearchUrl(url.href)) throw new Error('Only public internet HTTP and HTTPS URLs are supported.');
        return url.href;
      }))];
      if (urls.length > 20) throw new Error('A search job can contain up to 20 manual URLs.');
      const domain = String(config.filters?.domain || '').trim().toLowerCase();
      const filteredUrls = domain ? urls.filter(value => new URL(value).hostname.toLowerCase() === domain || new URL(value).hostname.toLowerCase().endsWith('.' + domain)) : urls;
      if (urls.length && !filteredUrls.length && !platforms.some(value => value !== 'websites')) throw new Error('No URLs matched the domain filter.');
      const providerConfigResult = await chrome.storage.local.get('branditProviderSettings');
      const providerConfig = providerConfigResult.branditProviderSettings || {};
      const googleOrigin = providerConfig.serpApiKey ? 'https://serpapi.com/*' : 'https://www.googleapis.com/*';
      const origins = [...new Set([
        ...filteredUrls.map(value => { const u = new URL(value); return u.origin + '/*'; }),
        ...(platforms.includes('google') ? [googleOrigin] : []),
        ...(platforms.includes('youtube') ? ['https://www.googleapis.com/*'] : []),
        ...(platforms.includes('reddit') ? ['https://oauth.reddit.com/*'] : []),
        ...(platforms.includes('instagram') ? ['https://graph.facebook.com/*'] : []),
      ])];
      const granted = await chrome.permissions.request({origins});
      if (!granted) throw new Error('Site access was not granted. The search job was not started.');
      const key = 'branditSearchJobs';
      const stored = await chrome.storage.local.get(key);
      const jobs = Array.isArray(stored[key]) ? stored[key] : [];
      const job = {
        id: 'job_' + Date.now().toString(36) + '_' + Math.random().toString(36).slice(2, 8),
        query: String(config.query || '').trim(),
        platforms,
        filters: config.filters || {},
        listName: String(config.listName || 'New leads').trim() || 'New leads',
        urls: filteredUrls, nextIndex: 0, status: 'ready', records: [], errors: [],
        providerState: Object.fromEntries(platforms.filter(value=>value!=='websites').map(value=>[value,{cursor:null,done:false}])),
        providerErrors: {}, discoveryComplete: !platforms.some(value=>value!=='websites'),
        createdAt: new Date().toISOString(), updatedAt: new Date().toISOString(),
      };
      jobs.unshift(job);
      await chrome.storage.local.set({[key]: jobs});
      return json(job);
    },
    async getSearchJobs() {
      const result = await chrome.storage.local.get('branditSearchJobs');
      return json(Array.isArray(result.branditSearchJobs) ? result.branditSearchJobs : []);
    },
    async runSearchJob(jobId) {
      const key = 'branditSearchJobs';
      const stored = await chrome.storage.local.get(key);
      const jobs = Array.isArray(stored[key]) ? stored[key] : [];
      const job = jobs.find(item => item.id === jobId);
      if (!job) throw new Error('Search job was not found.');
      if (job.nextIndex >= job.urls.length && !job.discoveryComplete) {
        job.status = 'discovering';
        await chrome.storage.local.set({[key]: jobs});
        const discovery = await chrome.runtime.sendMessage({type:'BRANDIT_DISCOVER',query:job.query,providers:job.platforms,providerState:job.providerState});
        if (!discovery?.ok) {
          job.providerErrors = {discovery:discovery?.error || 'Search provider discovery failed.'};
          job.status = 'paused';
          job.updatedAt = new Date().toISOString();
          await chrome.storage.local.set({[key]:jobs});
          return json(job);
        }
        for (const [provider,result] of Object.entries(discovery.results || {})) {
          const previous=job.providerState[provider] || {cursor:null,done:false};
          job.providerState[provider]={cursor:result.nextCursor || null,done:!!result.done};
          for (const item of result.items || []) {
            try {
              const url=new URL(item.url);
              if (!isPublicSearchUrl(url.href)) continue;
              if (job.filters?.domain) {
                const domain=String(job.filters.domain).toLowerCase();
                if (url.hostname.toLowerCase()!==domain && !url.hostname.toLowerCase().endsWith('.'+domain)) continue;
              }
              if (!job.urls.includes(url.href)) job.urls.push(url.href);
              job.discoveredMeta=job.discoveredMeta || {};
              job.discoveredMeta[url.href]={title:item.title || '',provider:item.source || provider,text:item.text || ''};
              for (const match of String(item.text || '').matchAll(EMAIL_RE)) {
                const email=match[0].trim().toLowerCase();
                if (!email || email.length>254) continue;
                const old=job.records.find(record=>record.email===email);
                const source=(item.source || provider)+' public search result';
                const entry={email,sources:[...new Set([...(old?.sources || []),source])],pageUrls:[...new Set([...(old?.pageUrls || []),url.href])],pageTitles:[...new Set([...(old?.pageTitles || []),item.title || ''])].filter(Boolean),scannedAt:new Date().toISOString()};
                if(old) Object.assign(old,entry); else job.records.push(entry);
              }
            } catch (_) {}
          }
        }
        job.providerErrors=discovery.errors || {};
        job.discoveryComplete=Object.values(job.providerState).every(value=>value.done);
        job.updatedAt=new Date().toISOString();
        if (job.nextIndex >= job.urls.length) {
          job.status=Object.keys(job.providerErrors).length ? 'paused' : (job.discoveryComplete ? 'completed' : 'discovering');
          await chrome.storage.local.set({[key]:jobs});
          return json(job);
        }
      }
      const pendingOrigins=[...new Set(job.urls.slice(job.nextIndex).map(value=>new URL(value).origin+'/*'))];
      if(pendingOrigins.length && !await chrome.permissions.contains({origins:pendingOrigins})) {
        job.status='permission_required';
        job.pendingOrigins=pendingOrigins;
        await chrome.storage.local.set({[key]:jobs});
        return json(job);
      }
      if (job.nextIndex >= job.urls.length && job.discoveryComplete) {
        job.status = Object.keys(job.providerErrors || {}).length ? 'paused' : 'completed';
        await chrome.storage.local.set({[key]: jobs});
        return json(job);
      }
      job.status = 'running';
      const url = job.urls[job.nextIndex];
      await chrome.storage.local.set({[key]: jobs});
      try {
        const response = await chrome.runtime.sendMessage({type: 'BRANDIT_BULK_SCAN', urls: [url]});
        if (!response?.ok) throw new Error(response?.error || 'Page scan failed.');
        for (const page of response.records || []) {
          for (const found of page.emails || []) {
            const email = String(found.email || '').trim().toLowerCase();
            if (!email) continue;
            const old = job.records.find(item => item.email === email);
            const entry = {
              email,
              sources: [...new Set([...(old?.sources || []), ...(found.sources || []), 'Search: ' + (job.discoveredMeta?.[url]?.provider || (job.platforms || []).join(', '))])],
              pageUrls: [...new Set([...(old?.pageUrls || []), page.url || url])],
              pageTitles: [...new Set([...(old?.pageTitles || []), page.title || job.discoveredMeta?.[url]?.title || ''])].filter(Boolean),
              scannedAt: page.scannedAt || new Date().toISOString(),
            };
            if (old) Object.assign(old, entry); else job.records.push(entry);
          }
        }
        job.errors.push(...(response.errors || []));
      } catch (error) {
        job.errors.push({url, error: error?.message || 'Page scan failed.'});
      }
      // Advance only after this URL's results and errors have been added to the persisted job.
      job.nextIndex += 1;
      job.status = job.nextIndex >= job.urls.length && job.discoveryComplete ? 'completed' : 'paused';
      job.updatedAt = new Date().toISOString();
      await chrome.storage.local.set({[key]: jobs});
      return json(job);
    },
    async grantSearchPermissions(jobId) {
      const stored=await chrome.storage.local.get('branditSearchJobs');
      const jobs=Array.isArray(stored.branditSearchJobs)?stored.branditSearchJobs:[];
      const job=jobs.find(item=>item.id===jobId);
      if(!job)throw new Error('Search job was not found.');
      const origins=[...new Set(job.urls.slice(job.nextIndex).map(value=>new URL(value).origin+'/*'))];
      if(!origins.length)return json({ok:true});
      const granted=await chrome.permissions.request({origins});
      if(!granted)throw new Error('Site access was not granted. No discovered pages were scanned.');
      job.pendingOrigins=[];
      job.status='paused';
      await chrome.storage.local.set({branditSearchJobs:jobs});
      return json({ok:true,origins});
    },
    async retrySearchJob(jobId) {
      const key = 'branditSearchJobs';
      const stored = await chrome.storage.local.get(key);
      const jobs = Array.isArray(stored[key]) ? stored[key] : [];
      const job = jobs.find(item => item.id === jobId);
      if (!job) throw new Error('Search job was not found.');
      const failed = job.errors[0];
      if (!failed) return json(job);
      const response = await chrome.runtime.sendMessage({type: 'BRANDIT_BULK_SCAN', urls: [failed.url]});
      if (!response?.ok) throw new Error(response?.error || 'Retry failed.');
      if ((response.errors || []).length) {
        job.errors[0] = response.errors[0];
      } else {
        job.errors.shift();
      }
      for (const page of response.records || []) {
        for (const found of page.emails || []) {
          const email = String(found.email || '').trim().toLowerCase();
          if (!email) continue;
          const old = job.records.find(item => item.email === email);
          const entry = {
            email,
            sources: [...new Set([...(old?.sources || []), ...(found.sources || []), 'Search: ' + (job.platforms || []).join(', ')])],
            pageUrls: [...new Set([...(old?.pageUrls || []), page.url || failed.url])],
            pageTitles: [...new Set([...(old?.pageTitles || []), page.title || ''])].filter(Boolean),
            scannedAt: page.scannedAt || new Date().toISOString(),
          };
          if (old) Object.assign(old, entry); else job.records.push(entry);
        }
      }
      job.updatedAt = new Date().toISOString();
      await chrome.storage.local.set({[key]: jobs});
      return json(job);
    },
    async saveSearchJob(jobId) {
      const jobsResult = await chrome.storage.local.get('branditSearchJobs');
      const jobs = Array.isArray(jobsResult.branditSearchJobs) ? jobsResult.branditSearchJobs : [];
      const job = jobs.find(item => item.id === jobId);
      if (!job) throw new Error('Search job was not found.');
      const storageKey = 'branditSavedEmails';
      const stored = await chrome.storage.local.get(storageKey);
      const contacts = Array.isArray(stored[storageKey]) ? stored[storageKey] : [];
      const byEmail = new Map(contacts.map(item => [String(item.email || '').toLowerCase(), item]));
      for (const item of job.records || []) {
        const key = String(item.email || '').trim().toLowerCase();
        if (!key) continue;
        const old = byEmail.get(key);
        byEmail.set(key, {
          ...old, ...item, email: key,
          sources: [...new Set([...(old?.sources || []), ...(item.sources || [])])],
          pageUrls: [...new Set([...(old?.pageUrls || (old?.pageUrl ? [old.pageUrl] : [])), ...(item.pageUrls || [])])],
          pageTitles: [...new Set([...(old?.pageTitles || (old?.pageTitle ? [old.pageTitle] : [])), ...(item.pageTitles || [])])],
          queries: [...new Set([...(old?.queries || []), job.query])],
          sourcePlatforms: [...new Set([...(old?.sourcePlatforms || []), ...(job.platforms || [])])],
          lists: [...new Set([...(old?.lists || []), job.listName])],
          savedAt: old?.savedAt || new Date().toISOString(),
        });
      }
      const next = [...byEmail.values()].sort((a, b) => a.email.localeCompare(b.email));
      await chrome.storage.local.set({[storageKey]: next});
      return json({ok: true, count: next.length, added: next.length - contacts.length, listName: job.listName});
    },
    async getContactsForList(name) {
      const listName=String(name || '').trim();
      const stored=await chrome.storage.local.get('branditSavedEmails');
      const contacts=Array.isArray(stored.branditSavedEmails)?stored.branditSavedEmails:[];
      return json(contacts.filter(contact=>(contact.lists || []).includes(listName)));
    },
    async getContactLists() {
      const stored = await chrome.storage.local.get('branditSavedEmails');
      const contacts = Array.isArray(stored.branditSavedEmails) ? stored.branditSavedEmails : [];
      const counts = new Map();
      for (const contact of contacts) for (const name of contact.lists || []) counts.set(name, (counts.get(name) || 0) + 1);
      return json([...counts.entries()].map(([name, count]) => ({name, count})).sort((a,b) => a.name.localeCompare(b.name)));
    },
    async renameContactList(raw) {
      const data = parse(raw) || {};
      const oldName = String(data.oldName || '').trim();
      const newName = String(data.newName || '').trim();
      if (!oldName || !newName) throw new Error('List names cannot be empty.');
      const stored = await chrome.storage.local.get('branditSavedEmails');
      const contacts = Array.isArray(stored.branditSavedEmails) ? stored.branditSavedEmails : [];
      for (const contact of contacts) contact.lists = [...new Set((contact.lists || []).map(name => name === oldName ? newName : name))];
      await chrome.storage.local.set({branditSavedEmails: contacts});
      return json({ok: true});
    },
    async deleteContactList(name) {
      const listName = String(name || '').trim();
      const stored = await chrome.storage.local.get('branditSavedEmails');
      const contacts = Array.isArray(stored.branditSavedEmails) ? stored.branditSavedEmails : [];
      for (const contact of contacts) contact.lists = (contact.lists || []).filter(value => value !== listName);
      await chrome.storage.local.set({branditSavedEmails: contacts});
      return json({ok: true});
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