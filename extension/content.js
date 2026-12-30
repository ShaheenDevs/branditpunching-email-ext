(() => {
  const pattern = /[a-zA-Z0-9.!#$%&'*+/=?^_`{|}~-]+@[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?(?:\.[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?)+/g;
  const found = new Set();
  const add = value => {
    const email = String(value || '').replace(/^mailto:/i, '').split('?')[0].trim().toLowerCase().replace(/[.,;:]+$/, '');
    pattern.lastIndex = 0;
    if (email.length <= 254 && !email.includes('..') && pattern.test(email)) found.add(email);
  };
  for (const match of (document.body?.innerText || '').matchAll(pattern)) add(match[0]);
  document.querySelectorAll('a[href^="mailto:"]').forEach(a => add(a.getAttribute('href').slice(7)));
  return {url: location.href, title: document.title, emails: [...found]};
})();
