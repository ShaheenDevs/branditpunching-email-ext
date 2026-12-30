(() => {
  window.brandit = window.brandit || {};
  Object.assign(window.brandit, {
    async extractCurrentPage() {
      const [tab] = await chrome.tabs.query({active: true, currentWindow: true});
      if (!tab?.id || !/^https?:/i.test(tab.url || '')) {
        throw new Error('This page cannot be scanned. Open a regular HTTP or HTTPS webpage.');
      }
      const injected = await chrome.scripting.executeScript({
        target: {tabId: tab.id},
        files: ['content.js'],
      });
      const data = injected?.[0]?.result;
      if (!data || !Array.isArray(data.emails)) throw new Error('The page scan did not return any results.');
      return JSON.stringify(data);
    },
  });
})();
