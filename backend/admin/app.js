'use strict';
const node=id=>document.getElementById(id);
function make(tag,text){
  const element=document.createElement(tag);
  if(text)element.textContent=text;
  return element;
}
async function api(path,body){
  const response=await fetch('/v2/editor/'+path,{
    method:body?'POST':'GET',
    headers:{Authorization:'Bearer '+node('token').value,'Content-Type':'application/json'},
    body:body?JSON.stringify(body):undefined
  });
  const result=await response.json();
  if(!response.ok)throw new Error(result.error||'The request could not be completed');
  return result;
}
function actions(article,options){
  const bar=make('nav');
  for(const [label,work] of options){
    const button=make('button',label);
    button.type='button';button.onclick=()=>perform(async()=>{button.disabled=true;try{await work();}finally{button.disabled=false;}});
    bar.append(button);
  }
  article.append(bar);
}
function render(kind,rows){
  const status=node('result');
  status.replaceChildren();
  node('result-title').textContent={entries:'Content revisions',tickets:'Support tickets',audit:'Publication history'}[kind];
  node('hint').textContent=rows.length?'Select a record to work on.':'No records found.';
  for(const row of [...rows].reverse()){
    const article=make('article');
    if(kind==='entries'){
      article.append(make('strong',row.title),make('p',[row.family,'revision '+row.revision,row.state].join(' · ')));
      const body=make('details');body.append(make('summary','Preview JSON'),make('pre',JSON.stringify(row.content,null,2)));
      article.append(body);
      const options={Draft:['Review'],Review:['Approved','Draft'],Approved:['Published'],Published:['Archived']}[row.state]||[];
      actions(article,options.map(state=>[state,async()=>{
        await api('transition',{id:row.id,revision:row.revision,state});await show(kind);
      }]));
    }else if(kind==='tickets'){
      article.append(make('strong',row.category+' · '+row.status),make('p',row.message),make('p',row.id));
      actions(article,['In review','Resolved'].map(status=>[status,async()=>{await api('ticket',{id:row.id,status});await show(kind);}]));
    }else{
      article.append(make('strong',row.id+' · Revision '+row.revision),make('p',row.before+' → '+row.after+' · '+row.role),make('p',row.at));
    }
    status.append(article);
  }
}
async function show(kind){
  const data=await api(kind);
  render(kind,data.entries||data.tickets||data.events||[]);
}
async function perform(work){
  node('status').textContent='Working…';
  try{await work();node('status').textContent='';}
  catch(error){node('status').textContent=error.message;}
}
node('draft').addEventListener('submit',event=>{
  event.preventDefault();
  const data=Object.fromEntries(new FormData(event.target));
  void perform(async()=>{
    await api('entries',{...data,content:JSON.parse(data.content)});
    event.target.reset();await show('entries');
  });
});
document.querySelectorAll('[data-action]').forEach(button=>button.onclick=()=>perform(()=>show(button.dataset.action)));
