const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const path = require('node:path');

const source = fs.readFileSync(path.join(__dirname, '..', 'extension', 'background.js'), 'utf8');

function response(data, ok = true) {
  return {ok, status: ok ? 200 : 400, async json() { return data; }};
}

function setup(fetchImpl) {
  let listener;
  const settings = {
    serpApiKey:'serpapi-key', googleApiKey:'google-key', googleCx:'search-engine',
    youtubeApiKey:'youtube-key', redditAccessToken:'reddit-token',
    instagramAccessToken:'instagram-token', instagramUserId:'ig-user-123',
  };
  const chrome = {
    storage:{local:{async get(key){return {[key]:settings};}}},
    runtime:{onMessage:{addListener(fn){listener=fn;}}},
  };
  vm.runInNewContext(source,{chrome,fetch:fetchImpl,URL,URLSearchParams,AbortController,setTimeout,clearTimeout,TextDecoder,TextEncoder,Date,Map,Set,RegExp,Error,Promise,console});
  return async message => new Promise(resolve => {
    const keepAlive=listener(message,{},resolve);
    assert.equal(keepAlive,true);
  });
}

test('Google SerpAPI adapter returns organic result URLs and pagination cursor',async()=>{
  const handler=setup(async url=>{
    assert.match(String(url),/serpapi\.com\/search\.json/);
    assert.match(String(url),/engine=google/);
    assert.match(String(url),/api_key=serpapi-key/);
    return response({organic_results:[{link:'https://example.com',title:'Example',snippet:'hello sales@example.com'}],serpapi_pagination:{next:'https://serpapi.com/search.json?start=10'}});
  });
  const result=await handler({type:'BRANDIT_DISCOVER',query:'agencies',providers:['google'],providerState:{}});
  assert.equal(result.results.google.items[0].url,'https://example.com');
  assert.equal(result.results.google.nextCursor,10);
  assert.equal(result.results.google.done,false);
});

test('YouTube Data API adapter maps channels and videos to public URLs',async()=>{
  const handler=setup(async url=>{
    assert.match(String(url),/youtube\/v3\/search/);
    return response({items:[{id:{channelId:'UC123'},snippet:{title:'Channel',description:'contact@example.com'}},{id:{videoId:'abc'},snippet:{title:'Video'}}],nextPageToken:'page-2'});
  });
  const result=await handler({type:'BRANDIT_DISCOVER',query:'agency',providers:['youtube'],providerState:{}});
  assert.equal(result.results.youtube.items[0].url,'https://www.youtube.com/channel/UC123');
  assert.equal(result.results.youtube.items[1].url,'https://www.youtube.com/watch?v=abc');
  assert.equal(result.results.youtube.nextCursor,'page-2');
});

test('Reddit adapter uses OAuth bearer token and preserves after cursor',async()=>{
  const handler=setup(async (url,options)=>{
    assert.match(String(url),/oauth\.reddit\.com\/search/);
    assert.equal(options.headers.Authorization,'Bearer reddit-token');
    return response({data:{children:[{data:{permalink:'/r/example/comments/1/post',title:'Post',selftext:'hi team@example.com'}}],after:'t3_next'}});
  });
  const result=await handler({type:'BRANDIT_DISCOVER',query:'agency',providers:['reddit'],providerState:{}});
  assert.equal(result.results.reddit.items[0].url,'https://www.reddit.com/r/example/comments/1/post');
  assert.equal(result.results.reddit.nextCursor,'t3_next');
});

test('Instagram Graph API hashtag adapter supports paged public media without persisting access tokens in cursors',async()=>{
  let calls=0;
  const handler=setup(async url=>{
    calls++;
    if(String(url).includes('ig_hashtag_search')) return response({data:[{id:'hashtag-9'}]});
    if(calls===2) {
      assert.match(String(url),/recent_media/);
      return response({data:[{permalink:'https://www.instagram.com/p/abc/',caption:'contact ig@example.com'}],paging:{next:'https://graph.facebook.com/v27.0/hashtag-9/recent_media?after=next&access_token=secret'}});
    }
    assert.match(String(url),/after=next/);
    assert.match(String(url),/access_token=instagram-token/);
    return response({data:[{permalink:'https://www.instagram.com/p/def/',caption:'next post'}]});
  });
  const first=await handler({type:'BRANDIT_DISCOVER',query:'#marketing',providers:['instagram'],providerState:{}});
  assert.equal(first.results.instagram.items.length,1);
  assert.equal(first.results.instagram.nextCursor.includes('access_token'),false);
  const second=await handler({type:'BRANDIT_DISCOVER',query:'#marketing',providers:['instagram'],providerState:{instagram:{cursor:first.results.instagram.nextCursor,done:false}}});
  assert.equal(second.results.instagram.items[0].url,'https://www.instagram.com/p/def/');
  assert.equal(second.results.instagram.done,true);
});
