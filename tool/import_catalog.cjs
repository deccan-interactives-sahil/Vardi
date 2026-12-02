// Reproducible conversion of VARDI 1.0.15 content. No legacy JavaScript ships with the mobile app.
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const legacy = process.argv[2];
if (!legacy) throw Error('Pass the VARDI 1.0.15 vardi directory');
const window = {};
const overrides = JSON.parse(fs.readFileSync(path.join(__dirname,'recruitment_overrides.json'),'utf8'));
for (const module of ['practice-bank','data','recruitment','prep-notices','prep-language','track-art']) {
  vm.runInNewContext(fs.readFileSync(path.join(legacy,'www/js',module+'.js'),'utf8'), {window});
}
const variants = (track, post) => {
  const rows = [];
  for (const sex of ['M','F']) {
    for (const ageBand of track.id==='delhi'?[20,35,45]:[20]) {
      for (const option of ({up:['constable','si'],crpf:['','technical','services','pioneer'],ssc_gd:['','ladakh']}[track.id] || [''])) {
        const state = {examId:track.id,branchId:post.id,P:{g:sex,age:ageBand,upPost:track.id==='up'?option:undefined,
          crpfTrade:track.id==='crpf'?option:undefined,ladakhPET:option==='ladakh'}};
        const rule=window.Recruitment.resolve(state);
        const source=window.PrepNotices.entry(state,rule.post);
        rows.push({sex,ageBand,option,kind:rule.kind,note:rule.note,referenceOnly:rule.referenceOnly,
          source:{...source, stages:source.ids.map(id=>({id,title:window.PrepNotices.stages[id][0],detail:window.PrepNotices.stages[id][1]}))},
          events:[...rule.training,...rule.checks].map(event=>({
            id:event.id,title:event.label,type:event.t,unit:event.t==='jump'?'ft':event.t==='throw'?'m':['sprint','run'].includes(event.t)?'s':event.t==='check'?'check':'reps',
            metres:event.km?event.km*1000:event.t==='sprint'?event.metres:undefined,
            cutoff:rule.referenceOnly?null:event.qual,conditioning:event.qual??window.Recruitment.trainingGoal(event),
            fullMarks:rule.kind==='mixed'&&post.id==='gd'?event.top:null,timed:event.limit,
            marks:rule.kind==='mixed'&&post.id==='gd'&&event.id==='run'?(sex==='F'?[[450,60],[480,48]]:[[330,60],[345,48],[360,36],[375,24]]):
              rule.kind==='mixed'&&post.id==='gd'&&event.id==='pullup'?Array.from({length:5},(_,i)=>[(sex==='F'?5:10)-i,[40,33,27,21,16][i]]):undefined,
            manualMax:track.id==='mahapolice'?event.id==='run'?20:15:undefined,weight:event.weight
          }))});
      }
    }
  }
  return rows;
};
const tracks = window.EXAMS.map(track=>({id:track.id,title:track.name,group:track.grp,code:track.code,
  image:'assets/tracks/'+track.id+'.webp',
  posts:(track.branches||[{...track,id:''}]).map(post=>({id:post.id,title:post.name,options:post.sub||[],
    age:post.age||track.age,education:post.edu||track.edu,height:post.minH||track.minH,variants:variants(track,post)}))}));
for (const track of tracks) {
  for (const post of track.posts) {
    for (const row of post.variants) {
      const update = overrides[[track.id,post.id,row.option,row.sex].join('/')] ??
        overrides[[track.id,row.option,row.sex].join('/')];
      if (!update) continue;
      row.eligibility = update.eligibility;
      if (update.source) Object.assign(row.source, update.source);
    }
  }
}
const questionMap = new Map();
for (let day=0;day<60;day++) {
  const date=new Date(Date.UTC(2026,0,day+1)).toISOString().slice(0,10);
  for (const item of window.PracticeBank.build(date)) {
    if (item.id.includes('-bank-') && !questionMap.has(item.id)) questionMap.set(item.id,item);
  }
}
const samples=window.SEED_POOL.map((q,i)=>({...q,id:'sample-'+i,expHi:window.PrepLanguage.explanation(q,true)}));
const output=path.join(__dirname,'../assets/catalog');
const save=(name,body)=>fs.writeFileSync(path.join(output,name+'.json'),JSON.stringify(body)+(name==='recruitment'?'\n':''));
save('recruitment',{schema:1,edition:'2026-11-30',tracks,education:window.EDU_RANKS,
  documents:window.DOC_LIST, medical:window.MED_CHECKLIST});
save('questions',{schema:1,license:'VARDI original practice bank',bank:[...questionMap.values()],samples,
  marking:Object.fromEntries(tracks.map(track=>[track.id,window.PracticeBank.marking(track.id,window.PracticeBank.packFor(track.id))])),
  packs:Object.fromEntries(tracks.map(track=>[track.id,window.PracticeBank.packFor(track.id)]))});
for (const t of tracks) fs.copyFileSync(path.join(legacy,'www/assets/tracks',t.id+'-phone.webp'),path.join(output,'..',t.image.replace('assets/','')));
fs.copyFileSync(path.join(legacy,'www/assets/vardi-mark.svg'),path.join(output,'../branding/mark.svg'));
fs.copyFileSync(path.join(legacy,'www/icon-512.png'),path.join(output,'../branding/icon.png'));
const art=fs.readFileSync(path.join(legacy,'www/js/track-art.js'),'utf8');
fs.writeFileSync(path.join(__dirname,'../docs/PHOTO_CREDITS.txt'),art.split('\n').filter(line=>line.includes('source:')||line.includes('credit:')||line.includes('license:')).join('\n')+'\n');
console.log(tracks.length+' tracks, '+questionMap.size+' authored practice questions and '+samples.length+' sample questions');
