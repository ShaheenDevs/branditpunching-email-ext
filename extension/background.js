
async function discoverProvider(provider, query, cursor, settings) {
  const encode = encodeURIComponent;
  const check = async response => {
    const data = await response.json().catch(() => ({}));
    if (!response.ok) throw new Error(data.error?.message || data.message || ('Provider returned HTTP ' + response.status));
    return data;
  };
  if (provider === 'google') {
    if (settings.serpApiKey) {
      const params=new URLSearchParams({engine:'google',q:query,api_key:settings.serpApiKey,start:String(cursor || 0)});
      const data=await check(await fetch('https://serpapi.com/search.json?'+params));
      const hasNext=!!data.serpapi_pagination?.next;
      return {items:(data.organic_results || []).map(x=>({url:x.link,title:x.title,text:x.snippet || '',source:'Google'})).filter(x=>x.url),nextCursor:hasNext?Number(cursor || 0)+10:null,done:!hasNext};
    }
    if (settings.googleApiKey && settings.googleCx) {
      const start = Number(cursor || 1);
      const url = 'https://www.googleapis.com/customsearch/v1?key=' + encode(settings.googleApiKey) + '&cx=' + encode(settings.googleCx) + '&q=' + encode(query) + '&start=' + start + '&num=10';
      const data = await check(await fetch(url));
      return {items:(data.items || []).map(x=>({url:x.link,title:x.title,text:x.snippet || '',source:'Google'})),nextCursor:data.queries?.nextPage?.[0]?.startIndex || null,done:!data.queries?.nextPage};
    }
    throw new Error('Configure a SerpAPI key for Google search. The legacy Google Custom Search JSON API is closed to new customers and is being discontinued on 1 January 2027.');
  }
  if (provider === 'youtube') {
    if (!settings.youtubeApiKey) throw new Error('Configure a YouTube Data API key.');
    const params = new URLSearchParams({key:settings.youtubeApiKey,part:'snippet',q:query,type:'channel,video',maxResults:'25'});
    if (cursor) params.set('pageToken',cursor);
    const data = await check(await fetch('https://www.googleapis.com/youtube/v3/search?' + params));
    const items = (data.items || []).map(x => {
      const id=x.id || {};
      const url=id.channelId ? 'https://www.youtube.com/channel/'+id.channelId : id.videoId ? 'https://www.youtube.com/watch?v='+id.videoId : '';
      return {url,title:x.snippet?.title || '',text:x.snippet?.description || '',source:'YouTube'};
    }).filter(x=>x.url);
    return {items,nextCursor:data.nextPageToken || null,done:!data.nextPageToken};
  }
  if (provider === 'reddit') {
    if (!settings.redditAccessToken) throw new Error('Configure a Reddit OAuth access token.');
    const params = new URLSearchParams({q:query,limit:'25',sort:'relevance',type:'link'});
    if (cursor) params.set('after',cursor);
    const response = await fetch('https://oauth.reddit.com/search?' + params,{headers:{Authorization:'Bearer '+settings.redditAccessToken,'User-Agent':'BranditPunching/1.0 (user-authorized lead discovery)'}});
    const data = await check(response);
    const children=data.data?.children || [];
    return {items:children.map(x=>({url:'https://www.reddit.com'+(x.data?.permalink || ''),title:x.data?.title || '',text:(x.data?.selftext || '')+' '+(x.data?.title || ''),source:'Reddit'})).filter(x=>x.url),nextCursor:data.data?.after || null,done:!data.data?.after};
  }
  if (provider === 'instagram') {
    if (!settings.instagramAccessToken || !settings.instagramUserId) throw new Error('Configure an Instagram Graph API access token and connected Instagram Business/Creator account ID.');
    if (!/^[#]?\w+$/.test(query.trim())) throw new Error('Instagram hashtag discovery requires a single hashtag, for example #marketing.');
    const base='https://graph.facebook.com/v27.0/';
    let url;
    if (cursor) {
      const pageUrl=new URL(cursor);
      pageUrl.searchParams.set('access_token',settings.instagramAccessToken);
      url=pageUrl.toString();
    } else {
      const tag=query.trim().replace(/^#/,'');
      const search=await check(await fetch(base+encode(settings.instagramUserId)+'/ig_hashtag_search?user_id='+encode(settings.instagramUserId)+'&q='+encode(tag)+'&access_token='+encode(settings.instagramAccessToken)));
      const hashtagId=search.data?.[0]?.id;
      if (!hashtagId) return {items:[],nextCursor:null,done:true};
      url=base+encode(hashtagId)+'/recent_media?user_id='+encode(settings.instagramUserId)+'&fields=id,caption,permalink,media_type&limit=25&access_token='+encode(settings.instagramAccessToken);
    }
    const data=await check(await fetch(url));
    let next=data.paging?.next || null;
    if (next) { const safeNext=new URL(next); safeNext.searchParams.delete('access_token'); next=safeNext.toString(); }
    return {items:(data.data || []).map(x=>({url:x.permalink,title:(x.caption || '').slice(0,180),text:x.caption || '',source:'Instagram'})).filter(x=>x.url),nextCursor:next,done:!next};
  }
  throw new Error('This search provider is not supported.');
}

async function discoverSearchProviders(message) {
  const saved=await chrome.storage.local.get('branditProviderSettings');
  const settings=saved.branditProviderSettings || {};
  const results={},errors={};
  for (const provider of message.providers || []) {
    if (provider === 'websites') continue;
    try {
      const state=(message.providerState || {})[provider] || {};
      if (state.done) { results[provider]={items:[],nextCursor:null,done:true}; continue; }
      results[provider]=await discoverProvider(provider,message.query,state.cursor || null,settings);
    } catch(error) {
      errors[provider]=error?.message || 'Provider search failed.';
    }
  }
  return {ok:true,results,errors};
}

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
  if (host === 'localhost' || host === '::' || host === '::1' || host.startsWith('fe80:') || host.startsWith('fc') || host.startsWith('fd') || host.startsWith('2001:db8:') || host.endsWith('.localhost') || host.endsWith('.local')) return false;
  const parts = host.split('.').map(Number);
  if (parts.length === 4 && parts.every(n => Number.isInteger(n) && n >= 0 && n <= 255)) {
    if (parts[0] === 10 || parts[0] === 127 || parts[0] === 0 ||
        (parts[0] === 100 && parts[1] >= 64 && parts[1] <= 127) ||
        (parts[0] === 169 && parts[1] === 254) ||
        (parts[0] === 172 && parts[1] >= 16 && parts[1] <= 31) ||
        (parts[0] === 192 && (parts[1] === 168 || (parts[1] === 0 && (parts[2] === 0 || parts[2] === 2)))) ||
        (parts[0] === 198 && (parts[1] === 18 || parts[1] === 19 || (parts[1] === 51 && parts[2] === 100))) ||
        (parts[0] === 203 && parts[1] === 0 && parts[2] === 113) || parts[0] >= 224) return false;
  }
  return true;
}

chrome.runtime.onMessage.addListener((message, sender, sendResponse) => {
  if (message?.type === 'BRANDIT_DISCOVER') {
    discoverSearchProviders(message).then(sendResponse).catch(error=>sendResponse({ok:false,error:error?.message || 'Provider discovery failed.'}));
    return true;
  }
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
