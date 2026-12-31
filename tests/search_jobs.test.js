const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const path = require('node:path');

const source = fs.readFileSync(path.join(__dirname, '..', 'web', 'bridge.js'), 'utf8');

function setup(failFirst = false) {
  const state = {};
  const permissions = [];
  const grantedOrigins = new Set();
  const messages = [];
  let messageCount = 0;
  const chrome = {
    storage: {local: {async get(key) { return {[key]: state[key]}; }, async set(values) { Object.assign(state, values); }}},
    permissions: {async request(value) { permissions.push(value); for (const origin of value.origins || []) grantedOrigins.add(origin); return true; }, async contains(value) { return (value.origins || []).every(origin => grantedOrigins.has(origin)); }},
    runtime: {async sendMessage(message) {
      messages.push(message);
      messageCount++;
      if (message.type === 'BRANDIT_DISCOVER') return {ok:true,results:{google:{items:[{url:'https://example.com/contact',title:'Example contact',source:'Google'}],nextCursor:null,done:true}},errors:{}};
      if (failFirst && messageCount === 1) return {ok:true,records:[],errors:[{url:message.urls[0],error:'Temporary failure'}]};
      return {ok:true,records:[{url:message.urls[0],title:'Contact',scannedAt:'2026-01-01T00:00:00.000Z',emails:[{email:'Sales@Example.com',sources:['Visible page text']}]}],errors:[]};
    }},
  };
  const window = {};
  class URLMock extends URL { static createObjectURL(){return 'blob:test';} static revokeObjectURL(){} }
  vm.runInNewContext(source,{window,chrome,URL:URLMock,Blob,setTimeout:()=>0,Math,Date});
  return {brandit:window.brandit,state,permissions,messages};
}

test('search jobs checkpoint each processed URL and resume from the next URL', async()=>{
  const {brandit,state,messages}=setup();
  const job=JSON.parse(await brandit.prepareSearch(JSON.stringify({query:'agencies',urls:['https://example.com/contact','https://example.org/about'],platforms:['websites'],listName:'Agency leads'})));
  assert.equal(job.nextIndex,0);
  const first=JSON.parse(await brandit.runSearchJob(job.id));
  assert.equal(first.nextIndex,1);
  assert.equal(first.status,'paused');
  const second=JSON.parse(await brandit.runSearchJob(job.id));
  assert.equal(second.nextIndex,2);
  assert.equal(second.status,'completed');
  assert.equal(messages.length,2);
  assert.equal(state.branditSearchJobs[0].nextIndex,2);
});

test('search results deduplicate globally and can belong to named lists',async()=>{
  const {brandit,state}=setup();
  const job=JSON.parse(await brandit.prepareSearch(JSON.stringify({query:'agency',urls:['https://example.com'],platforms:['websites'],listName:'Prospects'})));
  await brandit.runSearchJob(job.id);
  await brandit.saveSearchJob(job.id);
  const saved=state.branditSavedEmails;
  assert.equal(saved.length,1);
  assert.equal(saved[0].email,'sales@example.com');
  assert.deepEqual(saved[0].lists,['Prospects']);
  const lists=JSON.parse(await brandit.getContactLists());
  assert.deepEqual(lists,[{name:'Prospects',count:1}]);
  assert.equal(JSON.parse(await brandit.getContactsForList('Prospects')).length,1);
  assert.equal(JSON.parse(await brandit.getContactsForList('Missing')).length,0);
  assert.deepEqual(saved[0].queries,['agency']);
  assert.deepEqual(saved[0].sourcePlatforms,['websites']);
  await brandit.renameContactList(JSON.stringify({oldName:'Prospects',newName:'Priority'}));
  assert.deepEqual(JSON.parse(await brandit.getContactLists()),[{name:'Priority',count:1}]);
  await brandit.deleteContactList('Priority');
  assert.deepEqual(JSON.parse(await brandit.getContactLists()),[]);
});

test('failed search pages can be retried without resetting the completed checkpoint',async()=>{
  const {brandit}=setup(true);
  const job=JSON.parse(await brandit.prepareSearch(JSON.stringify({query:'agency',urls:['https://example.com/contact'],platforms:['websites'],listName:'Prospects'})));
  const first=JSON.parse(await brandit.runSearchJob(job.id));
  assert.equal(first.status,'completed');
  assert.equal(first.errors.length,1);
  const retried=JSON.parse(await brandit.retrySearchJob(job.id));
  assert.equal(retried.errors.length,0);
  assert.equal(retried.records.length,1);
  assert.equal(retried.nextIndex,1);
});

test('API provider discovery creates scan URLs and saves a completed provider checkpoint',async()=>{
  const {brandit,state,messages}=setup();
  await brandit.saveProviderSettings(JSON.stringify({googleApiKey:'test-key',googleCx:'test-cx'}));
  const settings=JSON.parse(await brandit.getProviderSettings());
  assert.equal(settings.googleApiKey,'test-key');
  const job=JSON.parse(await brandit.prepareSearch(JSON.stringify({query:'marketing agency',urls:[],platforms:['google'],listName:'Google leads'})));
  assert.equal(job.discoveryComplete,false);
  const result=JSON.parse(await brandit.runSearchJob(job.id));
  assert.equal(result.urls[0],'https://example.com/contact');
  assert.equal(result.discoveryComplete,true);
  assert.equal(result.status,'permission_required');
  const grant=JSON.parse(await brandit.grantSearchPermissions(job.id));
  assert.equal(grant.ok,true);
  const scanned=JSON.parse(await brandit.runSearchJob(job.id));
  assert.equal(scanned.status,'completed');
  assert.equal(scanned.records.length,1);
  assert.ok(messages.some(item=>item.type==='BRANDIT_DISCOVER'));
  assert.equal(state.branditSearchJobs[0].providerState.google.done,true);
});

test('rejects private and reserved network targets before requesting site permission',async()=>{
  const {brandit,permissions}=setup();
  for (const url of ['http://127.0.0.1/admin','http://10.0.0.1/','http://100.64.0.1/','http://[::1]/']) {
    await assert.rejects(()=>brandit.prepareSearch(JSON.stringify({query:'test',urls:[url],platforms:['websites']})));
  }
  assert.equal(permissions.length,0);
});
