const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const path = require('node:path');

const source = fs.readFileSync(path.join(__dirname, '..', 'web', 'bridge.js'), 'utf8');

function setup() {
  const state = {};
  const permissions = [];
  const messages = [];
  const chrome = {
    storage: {local: {async get(key) { return {[key]: state[key]}; }, async set(values) { Object.assign(state, values); }}},
    permissions: {async request(value) { permissions.push(value); return true; }},
    runtime: {async sendMessage(message) {
      messages.push(message);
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
  assert.deepEqual(saved[0].queries,['agency']);
  assert.deepEqual(saved[0].sourcePlatforms,['websites']);
  await brandit.renameContactList(JSON.stringify({oldName:'Prospects',newName:'Priority'}));
  assert.deepEqual(JSON.parse(await brandit.getContactLists()),[{name:'Priority',count:1}]);
  await brandit.deleteContactList('Priority');
  assert.deepEqual(JSON.parse(await brandit.getContactLists()),[]);
});
