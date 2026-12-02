import http from 'node:http';
import { createHash, randomBytes, timingSafeEqual } from 'node:crypto';
import { mkdir, readFile, rename, writeFile } from 'node:fs/promises';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createPlayVerifier } from './play.mjs';

const datePattern=/^\d{4}-\d\d-\d\d$/;
const idPattern=/^[a-zA-Z0-9_-]{1,100}$/;
const validId=id=>typeof id==='string'&&idPattern.test(id)&&!['__proto__','constructor','prototype'].includes(id);
const validDate=date=>typeof date==='string'&&datePattern.test(date)&&Number.isFinite(Date.parse(date))&&new Date(date).toISOString().startsWith(date+'T');
const skus=new Set(['vardi_all_access_99','vardi_pro_lifetime',
  ...['army','iaf','navy','afcat','icg','capf_ac','ssc_cpo','ssc_gd','crpf','delhi','up','mahapolice'].map(id=>'vardi_force_'+id)]);
const digest=value=>createHash('sha256').update(value).digest();
const subjects = new Set(['mathematics','science','general_knowledge','reasoning',
  'polity','english','computer','defence','marathi','hindi','regional_gk','other']);
const locales = ['en','hi','mr'];
const trackIds = new Set([...skus].filter(id=>id.startsWith('vardi_force_'))
  .map(id=>id.slice('vardi_force_'.length)));
const canonicalId = value => typeof value==='string' && /^[a-z][a-z0-9_]{0,79}$/.test(value);
const fingerprint = value => value.normalize('NFKC').toLowerCase().replace(/[\s.,!?;:।]+/g,' ').trim();

function problem(status,message){return Object.assign(new Error(message),{status});}
function text(value,limit,required=false){
  if(typeof value!=='string'||value.length>limit||(required&&!value.trim()))throw problem(422,'Invalid text field');
  return value.trim();
}
function practice(input){
  if(!input||!validId(input.id)||!validDate(input.date)||
    !Array.isArray(input.questions)||!input.questions.length||input.questions.length>120)throw problem(422,'Invalid question set');
  const seen = new Set(), prompts = new Set();
  if (input.metadataVersion != null && ![1,2].includes(input.metadataVersion)) throw problem(422,'Unsupported metadata version');
  const strict = input.metadataVersion === 2;
  const questions = input.questions.map(q => {
    if (!q || !validId(q.id) || seen.has(q.id) || !['army','afcat','police'].includes(q.pack) ||
        !Array.isArray(q.opts) || q.opts.length !== 4 || !Number.isInteger(q.ans) || q.ans < 0 || q.ans > 3) {
      throw problem(422,'Invalid question');
    }
    const prompt = text(q.q,1400,true), key = fingerprint(prompt);
    if (prompts.has(key)) throw problem(422,'Duplicate question prompt');
    prompts.add(key);
    seen.add(q.id);
    function choices(opts) {
      if (!Array.isArray(opts) || opts.length !== 4) throw problem(422,'Four answer options are required');
      const values = opts.map(v => text(v,450,true));
      if (new Set(values.map(fingerprint)).size !== 4) throw problem(422,'Answer options must be distinct');
      return values;
    }
    const language = q.language ?? 'en', difficulty = q.difficulty ?? 'mixed';
    const translations = {};
    if (!locales.includes(language)) throw problem(422,'Unsupported question language');
    if (!['easy','standard','hard','mixed'].includes(difficulty)) throw problem(422,'Invalid difficulty');
    const tags = {};
    if (strict || q.subjectId !== undefined) {
      if (!subjects.has(q.subjectId)) throw problem(422,'Unknown subject ID');
      tags.subjectId = q.subjectId;
    }
    for (const field of ['topicId','subtopicId']) {
      if (strict || q[field] !== undefined) {
        if (!canonicalId(q[field])) throw problem(422,'Invalid topic identifier');
        tags[field] = q[field];
      }
    }
    if (strict || q.tracks !== undefined) {
      if (!Array.isArray(q.tracks) || !q.tracks.length || q.tracks.some(id => !trackIds.has(id))) {
        throw problem(422,'Unknown recruitment track');
      }
      tags.tracks = [...new Set(q.tracks)];
    }
    if (q.translations !== undefined) {
      if (!q.translations || typeof q.translations !== 'object' || Array.isArray(q.translations)) {
        throw problem(422,'Invalid translations');
      }
      for (const [loc, copy] of Object.entries(q.translations)) {
        if (!locales.includes(loc) || !copy || typeof copy !== 'object') throw problem(422,'Unsupported translation');
        translations[loc] = {q:text(copy.q,1400,true),opts:choices(copy.opts),exp:text(copy.exp,1600,true)};
      }
    }
    if (strict) {
      if (locales.some(loc => loc !== language && !translations[loc])) throw problem(422,'Missing question translations');
      if (!Number.isInteger(q.revision) || q.revision < 1 || !validDate(q.publishedOn)) {
        throw problem(422,'Missing question revision or publication date');
      }
      tags.revision = q.revision;
      tags.publishedOn = q.publishedOn;
      tags.source = text(q.source,700,true);
    }
    return {id:q.id,pack:q.pack,language,difficulty,...tags,
      ...(q.topic!==undefined ? {topic:text(q.topic,100,true)} : {}),
      ...(Object.keys(translations).length ? {translations} : {}),
      subj:text(q.subj,100,true),q:prompt,opts:choices(q.opts),ans:q.ans,exp:text(q.exp,1600,true),
      expHi:text(q.expHi||'',1600),expMr:text(q.expMr||'',1600)};
  });
  const duration = Number(input.durationMinutes);
  if (input.patternId != null && !['ssc_gd_2026','afcat_02_2026'].includes(input.patternId)) throw problem(422,'Unsupported exam pattern');
  if (input.patternId === 'ssc_gd_2026') {
    const counts = new Map();
    for (const q of questions) {
      const key = ['english','hindi'].includes(q.subjectId) ? 'language' : q.subjectId;
      counts.set(key,(counts.get(key)||0)+1);
    }
    if (duration !== 60 || questions.length !== 80 ||
        !['reasoning','general_knowledge','mathematics','language'].every(key=>counts.get(key)===20) ||
        new Set(questions.filter(q=>['english','hindi'].includes(q.subjectId)).map(q=>q.subjectId)).size !== 1 ||
        questions.some(q=>!q.tracks?.includes('ssc_gd'))) {
      throw problem(422,'Paper does not match the verified SSC GD 2026 pattern');
    }
  }
  if (input.patternId === 'afcat_02_2026') {
    const required = ['general_knowledge','english','mathematics','reasoning','defence'];
    const found = new Set(questions.map(q=>q.subjectId));
    if (duration !== 120 || questions.length !== 100 || found.size !== required.length ||
        !required.every(subject=>found.has(subject)) ||
        questions.some(q=>!q.tracks?.includes('afcat') || (q.language!=='en' && !q.translations?.en))) {
      throw problem(422,'Paper does not match the verified AFCAT 02/2026 pattern');
    }
  }
  return {id:input.id,date:input.date,title:text(input.title,130,true),questions,
    ...(strict ? {metadataVersion:2} : {}),
    ...(input.patternId ? {patternId:input.patternId} : {}),
    ...(Number.isInteger(duration)&&duration>=1&&duration<=180 ? {durationMinutes:duration} : {})};
}

async function json(req, limit=640000) {
  if(!/^application\/json\b/.test(req.headers['content-type']||''))throw problem(415,'Use application/json');
  const chunks=[];let size=0;
  for await(const chunk of req){
    size+=chunk.length;
    if(size>limit)throw problem(413,'Request too large');
    chunks.push(chunk);
  }
  try{return JSON.parse(Buffer.concat(chunks).toString('utf8'));}catch{throw problem(400,'Invalid JSON');}
}

export async function service({dataPath,editorToken,reviewerToken,origins=[],verifyPlay,requestLimit=60}){
  if(!dataPath)throw new Error('A persistent data file is required');
  const file=resolve(dataPath);
  await mkdir(dirname(file),{mode:0o700,recursive:true});
  let store;
  try{store=JSON.parse(await readFile(file,'utf8'));}
  catch(error){if(error.code!=='ENOENT')throw error;store={sets:[],tickets:[],catalog:[],audit:[]};}
  store.catalog ||= [];
  store.audit ||= [];
  const reviewer=typeof reviewerToken==='string'&&reviewerToken.length>=32?digest(reviewerToken):null;
  const token=typeof editorToken==='string'&&editorToken.length>=32?digest(editorToken):null;
  let pending=Promise.resolve();
  function change(fn){
    const request=pending.catch(()=>{}).then(async()=>{
      const next=structuredClone(store);
      const result=fn(next);
      await writeFile(file+'.next',JSON.stringify(next),{encoding:'utf8',mode:0o600});
      await rename(file+'.next',file);
      store=next;
      return result;
    });
    pending=request;
    return request;
  }
  const hits=new Map();
  const cleanup=setInterval(()=>hits.clear(),60000);cleanup.unref();
  const admin=await readFile(new URL('./admin/index.html',import.meta.url),'utf8');
  const server=http.createServer(async(req,res)=>{
    const url=new URL(req.url,'http://localhost'), path=url.pathname;
    const origin=req.headers.origin;
    const headers={'Cache-Control':'no-store','X-Content-Type-Options':'nosniff','Referrer-Policy':'no-referrer'};
    if(origins.includes(origin)){
      headers['Access-Control-Allow-Origin']=origin;headers['Vary']='Origin';
      headers['Access-Control-Allow-Headers']='Content-Type, Authorization';
      headers['Access-Control-Allow-Methods']='GET, POST, OPTIONS';
    }
    function send(status,value){
      res.writeHead(status,{...headers,'Content-Type':'application/json; charset=utf-8'});
      res.end(JSON.stringify(value));
    }
    try{
      if(origin&&!origins.includes(origin)&&origin!==('http://'+req.headers.host)&&origin!==('https://'+req.headers.host))throw problem(403,'Origin not allowed');
      if(req.method==='OPTIONS'){res.writeHead(204,headers).end();return;}
      const ip=req.socket.remoteAddress;
      if(hits.size>=5000&&!hits.has(ip))throw problem(429,'Please retry later');
      const count=(hits.get(ip)||0)+1;hits.set(ip,count);
      if(count>requestLimit)throw problem(429,'Please retry later');
      if(req.method==='GET'&&path==='/editor'){
        res.writeHead(200,{...headers,'Content-Type':'text/html; charset=utf-8',
          'Content-Security-Policy':"default-src 'none'; script-src 'self'; style-src 'self'; connect-src 'self'; frame-ancestors 'none'"});
        res.end(admin);return;
      }
      if(req.method==='GET'&&path==='/editor.js'){
        res.writeHead(200,{...headers,'Content-Type':'text/javascript; charset=utf-8'});
        res.end(await readFile(new URL('./admin/app.js',import.meta.url),'utf8'));return;
      }
      if(req.method==='GET'&&path==='/editor.css'){
        res.writeHead(200,{...headers,'Content-Type':'text/css; charset=utf-8'});
        res.end(await readFile(new URL('./admin/style.css',import.meta.url),'utf8'));return;
      }
      if(req.method==='GET'&&path==='/v2/catalog'){
        const family=url.searchParams.get('family');
        const instant=new Date().toISOString();
        const content=store.catalog.filter(item=>item.state==='Published'&&
          (!family||item.family===family)&&(!item.publishAt||item.publishAt<=instant));
        const latest=new Map();
        for(const row of content){if((latest.get(row.id)?.revision||0)<row.revision)latest.set(row.id,row);}
        send(200,{version:2,entries:[...latest.values()].slice(-180)});return;
      }
      if(path.startsWith('/v2/editor/')){
        const supplied=req.headers.authorization?.match(/^Bearer (.{32,200})$/)?.[1];
        const hash=supplied?digest(supplied):null;
        const role=hash&&reviewer&&timingSafeEqual(reviewer,hash)?'Reviewer':
          hash&&token&&timingSafeEqual(token,hash)?'Editor':null;
        if(!role)throw problem(401,'Editorial credentials required');
        if(req.method==='GET'&&path==='/v2/editor/entries'){send(200,{entries:store.catalog.slice(-180)});return;}
        if(req.method==='GET'&&path==='/v2/editor/audit'&&role==='Reviewer'){send(200,{events:store.audit.slice(-180)});return;}
        if(req.method==='GET'&&path==='/v2/editor/tickets'){send(200,{tickets:store.tickets.slice(-180)});return;}
        if(req.method==='POST'&&path==='/v2/editor/ticket'){
          const {id,status}=await json(req,4000);
          if(!['Received','In review','Resolved'].includes(status))throw problem(422,'Invalid ticket status');
          await change(next=>{const ticket=next.tickets.find(item=>item.id===id);
            if(!ticket)throw problem(404,'Ticket not found');
            ticket.status=status;});
          send(200,{id,status});return;
        }
        if(req.method==='POST'&&path==='/v2/editor/entries'){
          const payload=await json(req);
          const {id,family}=payload;
          if(!validId(id)||!['question_set','exam_pattern','notice','physical_rule','current_affairs','exercise','announcement','eligibility_rule','translation'].includes(family))
            throw problem(422,'Invalid record ID or content type');
          const source=text(payload.source||'',700);
          if(source){
            const link=URL.canParse(source)?new URL(source):null;
            if(link?.protocol!=='https:'||link.username||link.password)throw problem(422,'Source URL must use HTTPS');
          }
          const content=payload.content;
          if(!content||typeof content!=='object'||Array.isArray(content))throw problem(422,'Provide structured JSON content');
          const title=text(payload.title,180,true);
          const date=payload.publishAt?new Date(payload.publishAt):null;
          if(date&&!Number.isFinite(date.getTime()))throw problem(422,'Invalid publication date');
          let safe=content;
          if(family==='question_set')safe=practice({...content,id,title});
          if(['notice','current_affairs'].includes(family)){
            if(!source)throw problem(422,'An original source link is required');
            const body=text(content.body,24000,true);
            const events=content.events??[];
            if(!Array.isArray(events)||events.length>25)throw problem(422,'Invalid recruitment dates');
            safe={body,events:events.map(event=>{
              if(!event||!validDate(event.date))throw problem(422,'Use a valid recruitment date');
              return {date:event.date,title:text(event.title,180,true)};
            })};
          }
          const item=await change(next=>{
            if(next.catalog.length>=5000)throw problem(409,'Content limit reached');
            const previous=next.catalog.filter(item=>item.id===id);
            if(previous.some(item=>item.family!==family))throw problem(409,'Use a distinct ID for each content type');
            const revision=Math.max(0,...previous.map(item=>item.revision))+1;
            const item={id,revision,title,family,source,content:safe,publishAt:date?.toISOString()||null,
              state:'Draft',author:role,at:new Date().toISOString()};
            next.catalog.push(item);return item;
          });
          send(201,item);return;
        }
        if(req.method==='POST'&&path==='/v2/editor/transition'){
          const {id,revision,state}=await json(req,4000);
          const row=await change(next=>{
            const item=next.catalog.find(item=>item.id===id&&item.revision===revision);
            if(!item)throw problem(404,'Content revision not found');
            const before=item.state;
            const allowed=before==='Draft'&&state==='Review'&&role===item.author||
              role==='Reviewer'&&role!==item.author&&(
                before==='Review'&&['Approved','Draft'].includes(state)||before==='Approved'&&state==='Published')||
              role==='Reviewer'&&before==='Published'&&state==='Archived';
            if(!allowed)throw problem(403,'This role cannot move that editorial state');
            item.state=state;
            next.audit.push({id,revision,before,after:state,role,at:new Date().toISOString()});
            return item;
          });
          send(200,row);return;
        }
        throw problem(404,'Editorial action not found');
      }
      if(req.method==='GET'&&path==='/v1/content'){
        const today = new Intl.DateTimeFormat('en-CA',{timeZone:'Asia/Kolkata',year:'numeric',month:'2-digit',day:'2-digit'}).format(new Date());
        const latest = new Map();
        for (const {workflow,...set} of store.sets) {
          if (workflow === 'Published' && set.date <= today) latest.set(set.id,set);
        }
        const instant = new Date().toISOString();
        for (const row of store.catalog.filter(r=>r.family==='question_set' && r.state==='Published' &&
            (!r.publishAt || r.publishAt<=instant)).sort((a,b)=>a.revision-b.revision)) {
          if (row.content.date <= today) {
            latest.set(row.id,{...row.content, revision:row.revision, source:row.source});
          }
        }
        const sets = [...latest.values()].sort((a,b)=>b.date.localeCompare(a.date)||a.id.localeCompare(b.id)).slice(0,30);
        const catalogVersion = digest(JSON.stringify([today,sets])).toString('hex');
        if (url.searchParams.get('known') === catalogVersion) {
          send(200,{version:1,catalogVersion,notModified:true,questionSets:[]});return;
        }
        const rawOffset = url.searchParams.get('offset') ?? '0';
        if (!/^(?:[0-9]|[12][0-9]|30)$/.test(rawOffset)) throw problem(422,'Invalid catalog offset');
        let index = Number(rawOffset), size = 0;
        const questionSets = [];
        while (index < sets.length) {
          const set = sets[index];
          const item = {...set,status:set.date===today?'Published':'Archived'};
          size += Buffer.byteLength(JSON.stringify(item))+1;
          if (size > 1500000) break;
          questionSets.push(item);
          index++;
        }
        send(200,{version:1,catalogVersion,questionSets,...(index<sets.length ? {nextOffset:index} : {})});return;
      }
      if(req.method==='GET'&&path==='/v1/capabilities'){
        const playVerification = typeof verifyPlay === 'function' &&
          (typeof verifyPlay.ready !== 'function' || await verifyPlay.ready() === true);
        send(200,{version:1,playVerification});return;
      }
      if(req.method==='POST'&&path==='/v1/verify-play'){
        const {product,purchaseToken}=await json(req,18000);
        if(!skus.has(product)||typeof purchaseToken!=='string'||!/^[A-Za-z0-9._~-]{10,4096}$/.test(purchaseToken))throw problem(422,'Invalid Play receipt');
        if(!verifyPlay)throw problem(503,'Play verification has not been configured');
        send(200,{product,purchased:!!await verifyPlay(product,purchaseToken)});return;
      }
      if(req.method==='POST'&&path==='/v1/support'){
        const input=await json(req,8000);
        const ticket={id:randomBytes(18).toString('hex'),category:text(input.category,60,true),
          message:text(input.message,2500,true),status:'Received',at:new Date().toISOString()};
        await change(next=>{if(next.tickets.length>=10000)throw problem(503,'Support inbox is full');next.tickets.push(ticket);});
        send(201,{id:ticket.id,status:ticket.status});return;
      }
      if(req.method==='GET'&&/^\/v1\/support\/[a-f0-9]{36}$/.test(path)){
        const ticket=store.tickets.find(item=>item.id===path.split('/').at(-1));
        if(!ticket)throw problem(404,'Ticket not found');
        send(200,{id:ticket.id,status:ticket.status});return;
      }
      throw problem(404,'Route not found');
    } catch(error) {
      if(!res.headersSent)send(error.status||503,{error:error.status?error.message:'Service temporarily unavailable'});
    }
  });
  server.on('close',()=>clearInterval(cleanup));
  return server;
}

if(process.argv[1]&&resolve(process.argv[1])===fileURLToPath(import.meta.url)){
  const {VARDI_STORAGE,VARDI_EDITOR_TOKEN,VARDI_REVIEWER_TOKEN,VARDI_ALLOWED_ORIGINS,VARDI_GOOGLE_CREDENTIAL_FILE,PORT}=process.env;
  const environment = process.env.VARDI_ENV || 'development';
  if (!['development','staging','production'].includes(environment)) throw new Error('Unsupported VARDI_ENV');
  const checkout = process.env.VARDI_ENABLE_PLAY_CHECKOUT === 'true';
  if (checkout && !VARDI_GOOGLE_CREDENTIAL_FILE) throw new Error('Publisher credential file required for checkout');
  const server=await service({dataPath:VARDI_STORAGE,editorToken:VARDI_EDITOR_TOKEN,reviewerToken:VARDI_REVIEWER_TOKEN,
    origins:(VARDI_ALLOWED_ORIGINS||'').split(',').filter(Boolean),
    verifyPlay:checkout ? createPlayVerifier(VARDI_GOOGLE_CREDENTIAL_FILE) : undefined });
  server.listen(Number(PORT)||8787,'127.0.0.1',()=>process.stdout.write('Vardi service listening on localhost\n'));
}
