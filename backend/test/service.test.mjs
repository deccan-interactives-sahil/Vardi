import assert from 'node:assert/strict';
import test from 'node:test';
import { mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { service } from '../service.mjs';

test('local editorial publishing requires an independent reviewer and respects schedule', async () => {
  const folder=await mkdtemp(join(tmpdir(),'vardi-editor-'));
  const editor='editor-only-test-credential-123456789';
  const reviewer='reviewer-only-test-credential-987654321';
  const verifyPlay=async (product,token)=>product==='vardi_force_army'&&token==='test-token-valid';
  let readiness=true;
  verifyPlay.ready=async()=>readiness;
  const server=await service({dataPath:join(folder,'state.json'),editorToken:editor,reviewerToken:reviewer,verifyPlay});
  await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
  const origin='http://127.0.0.1:'+server.address().port;
  async function send(path, data, role){
    const result=await fetch(origin+path,{method:data?'POST':'GET',
      headers:{'Content-Type':'application/json',...(role?{Authorization:'Bearer '+role}:{})},
      body:data?JSON.stringify(data):undefined});
    return {status:result.status,data:await result.json()};
  }
  try {
    assert.deepEqual((await send('/v1/capabilities')).data, {version:1,playVerification:true});
    readiness=false;
    assert.deepEqual((await send('/v1/capabilities')).data, {version:1,playVerification:false});
    readiness=true;
    const path='/v2/editor/entries';
    const question={id:'one',pack:'army',subj:'Maths',q:'What is 3 + 4?',ans:1,opts:['6','7','8','9'],exp:'3 + 4 = 7.'};
    const draft={id:'practice-demo',family:'question_set',title:'Practice set',content:{
      date:'2026-01-02',durationMinutes:4,questions:[question]}};
    assert.equal((await send(path,draft)).status,401);
    const malformed = {...draft, content:{...draft.content, questions:[{...question,opts:['A','a','B','C']}]}};
    assert.equal((await send(path,malformed,editor)).status,422);
    const notice = {id:'bad-date',family:'notice',title:'Notice',
      source:'https://example.invalid',content:{body:'Details',events:[{title:'Test',date:'2026-02-30'}]}};
    assert.equal((await send(path,notice,editor)).status,422);
    const labelled = {...draft,content:{...draft.content,
      questions:[{...question,topic:'Addition',difficulty:'easy',language:'en'}]}};
    const response = await send(path,labelled,editor);
    assert.equal(response.status,201);
    assert.equal(response.data.content.questions[0].topic,'Addition');
    const transition=(state,role,id=draft.id)=>send('/v2/editor/transition',{id,revision:1,state},role);
    assert.equal((await transition('Review',editor)).status,200);
    assert.equal((await transition('Approved',editor)).status,403);
    assert.equal((await transition('Approved',reviewer)).status,200);
    assert.deepEqual((await send('/v1/content')).data.questionSets,[]);
    assert.equal((await transition('Published',reviewer)).status,200);
    assert.equal((await send('/v1/content')).data.questionSets[0].title,'Practice set');
    const future={...draft,id:'future-demo',publishAt:'2099-01-02T00:00:00Z',content:{...draft.content,date:'2099-01-02'}};
    assert.equal((await send(path,future,editor)).status,201);
    for(const [state,token] of [['Review',editor],['Approved',reviewer],['Published',reviewer]]){
      assert.equal((await transition(state,token,future.id)).status,200);
    }
    assert.equal((await send('/v2/catalog')).data.entries.length,1);
    assert.equal((await send('/v2/editor/audit',null,editor)).status,404);
    assert.equal((await send('/v2/editor/audit',null,reviewer)).data.events.length,6);
    const ticket=await send('/v1/support',{category:'Practice',message:'Please review this set.'});
    assert.equal(ticket.status,201);
    await send('/v2/editor/ticket',{id:ticket.data.id,status:'Resolved'},reviewer);
    assert.equal((await send('/v1/support/'+ticket.data.id)).data.status,'Resolved');
    assert.equal((await send('/v1/verify-play',{product:'vardi_force_army',purchaseToken:'test-token-valid'})).data.purchased,true);
    assert.equal((await send('/v1/verify-play',{product:'vardi_force_army',purchaseToken:'test-token-invalid'})).data.purchased,false);
  } finally {
    await new Promise(resolve=>server.close(resolve));
    await rm(folder,{recursive:true,force:true});
  }
});

test('catalog keeps same-day sets, validates metadata and identifies unchanged downloads', async () => {
  const folder = await mkdtemp(join(tmpdir(), 'vardi-catalog-'));
  const editor = 'catalog-editor-local-test-1234567890';
  const reviewer = 'catalog-reviewer-local-test-1234567';
  const server = await service({dataPath:join(folder,'state.json'),editorToken:editor,reviewerToken:reviewer});
  await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));
  const origin = 'http://127.0.0.1:'+server.address().port;
  async function call(path, data, token) {
    const res = await fetch(origin+path, {method:data?'POST':'GET',
      headers:{'Content-Type':'application/json', ...(token?{Authorization:'Bearer '+token}:{})},
      body:data?JSON.stringify(data):undefined});
    return {status:res.status, body:await res.json()};
  }
  try {
    assert.equal((await call('/v1/capabilities')).body.playVerification,false);
    assert.equal((await call('/v1/verify-play',{product:'vardi_force_army',purchaseToken:'test-token-local-only'})).status,503);
    const q = {id:'q1',pack:'police',subj:'Mathematics',q:'What is 3 + 4?',opts:['6','7','8','9'],ans:1,
      exp:'3 + 4 equals 7',subjectId:'mathematics',topicId:'arithmetic',subtopicId:'addition',
      tracks:['ssc_gd'],difficulty:'easy',language:'en',revision:1,
      publishedOn:'2026-01-02',source:'Original practice'};
    const draft = (id, questions, extra={}) => ({id,family:'question_set',title:id,
      content:{date:'2026-01-02',questions,...extra}});
    const entries='/v2/editor/entries';
    assert.equal((await call(entries,draft('missing-locales',[q],{metadataVersion:2}),editor)).status,422);
    assert.equal((await call(entries,draft('unknown-pattern',[q],{patternId:'unverified'}),editor)).status,422);
    assert.equal((await call(entries,draft('short-pattern',[q],{patternId:'ssc_gd_2026',durationMinutes:60}),editor)).status,422);
    assert.equal((await call(entries,draft('duplicate',[q,{...q,id:'q2',q:'What is 3 + 4 !'}]),editor)).status,422);
    const copy = {
      hi:{q:'3 + 4 कितने हैं?',opts:['6','7','8','9'],exp:'जोड़ने पर 7 मिलता है।'},
      mr:{q:'3 + 4 किती?',opts:['6','7','8','9'],exp:'बेरीज 7 आहे.'},
    };
    for (const id of ['one','two']) {
      const response = await call(entries,draft(id,[{...q,translations:copy}],{metadataVersion:2}),editor);
      assert.equal(response.status,201);
      assert.deepEqual(response.body.content.questions[0].translations,copy);
      for (const [state,token] of [['Review',editor],['Approved',reviewer],['Published',reviewer]]) {
        assert.equal((await call('/v2/editor/transition',{id,revision:1,state},token)).status,200);
      }
    }
    const catalog = (await call('/v1/content')).body;
    assert.deepEqual(catalog.questionSets.map(set=>set.id),['one','two']);
    assert.match(catalog.catalogVersion,/^[0-9a-f]{64}$/);
    assert.equal((await call('/v1/content?known='+catalog.catalogVersion)).body.notModified,true);
    assert.equal((await call('/v1/content?offset=1')).body.questionSets.length,1);
    assert.equal((await call('/v1/content?offset=-1')).status,422);
  } finally {
    await new Promise(resolve=>server.close(resolve));
    await rm(folder,{recursive:true,force:true});
  }
});
