import {day,hour,minute,providers,sources,phases,stamp,wall,selectedZone,renew,current,clean,catalog,updateConf,backup,restore,loadState} from './model.js'
import {readQuota,quotaChanges,mergePapers,dueForCheck,reminders,ieeeOutcome} from './tracking.js'
import {display,esc,btn,ib,icon,logo,meta,message,cycles} from './ui.js'

const $=id=>document.getElementById(id)
const dialog=$('dialog'), native=window.chrome?.webview, callbacks=new Map()
const view={tab:'conf',last:'conf',selected:null,startup:false,busy:new Set()}
let seq=0,s,smoke=false,toastTimer,checking=false,reminding=false,formHandler,ready=false,writeFailed=false
const now=()=>Date.now(),zone=()=>selectedZone(s)
const inputTime=t=>stamp(t,zone()).slice(0,16)
function rpc(op,data=null){
  return new Promise((resolve,reject)=>{
    const id=++seq
    callbacks.set(id,{resolve,reject})
    native.postMessage({id,op,data})
  })
}
native?.addEventListener('message',({data:m})=>{
  if(m.id!=null){
    const cb=callbacks.get(m.id)
    if(!cb)return
    callbacks.delete(m.id)
    if(m.error)cb.reject(Error(m.error));else cb.resolve(m.value)
  }else if(ready&&m.type==='tick')void tick()
  else if(ready&&m.type==='open'&&!dialog.open)navigate(m.section)
})
function toast(text){
  if(dialog.open){$('formError').textContent=text;return}
  clearTimeout(toastTimer)
  $('toast').textContent=text;$('toast').hidden=false
  toastTimer=setTimeout(()=>$('toast').hidden=true,3300)
}
let rendered={}
function draw(reset=false){
  if(!s)return
  if(!s.pinned.includes(view.selected))view.selected=s.pinned[0]||null
  const main=$('main'),scroll=reset?0:main.scrollTop
  const details=new Set(reset?[]:[...main.querySelectorAll('details[open]')].map(d=>d.dataset.key))
  const focus=document.activeElement?.dataset
  const html=display(s,view,now())
  if(rendered.top!==html.top||reset)$('top').innerHTML=html.top
  if(rendered.main!==html.main||reset)main.innerHTML=html.main
  rendered=html
  $('foot').innerHTML=html.foot
  if(writeFailed)$('foot').firstElementChild.textContent='保存失败，当前修改可能丢失。'
  for(const d of main.querySelectorAll('details'))if(details.has(d.dataset.key))d.open=true
  main.scrollTop=scroll
  if(!dialog.open&&!reset&&focus?.act&&!document.activeElement?.dataset.act) {
    const match=[...document.querySelectorAll('button')].find(b=>b.dataset.act===focus.act&&b.dataset.id===focus.id)
    match?.focus({preventScroll:true})
  }
}
function navigate(tab){
  if(tab==='settings'&&view.tab!=='settings')view.last=view.tab
  view.tab=tab;draw(true)
}
async function save(){
  try{await rpc('save',s);writeFailed=false}
  catch{writeFailed=true;draw();throw Error('storage')}
}
async function commit(){
  await save()
  dialog.close();draw()
  if(!smoke)void tick()
}
async function notify(section,title,body){
  if(!s.enabled)return false
  try{return await rpc('notify',{section,title:title.slice(0,60),body:body.slice(0,180)})}catch{return false}
}
async function checkAlerts(){
  if(reminding||smoke)return
  reminding=true
  try{
    const queue=reminders(s,now())
    if(!queue.length)return
    const batch=queue.filter(x=>x.section===queue[0].section), x=batch[0]
    const shown=await notify(x.section,batch.length===1?x.title:'有 '+batch.length+' 项提醒',batch.length===1?x.body:x.title+' 等，请打开 DeadLine 查看。')
    if(shown){
      for(const r of batch)s.sent[r.key]=r.due
      for(const [k,t] of Object.entries(s.sent))if(t<now()-day*30)delete s.sent[k]
      await save()
    }
  }finally{reminding=false}
}
async function feed(id){
  const d=await rpc('feed',id)
  if(Number.isFinite(d?.retry))throw Object.assign(Error('limit'),{retry:d.retry})
  return d
}
async function loadCatalog(manual=false){
  if(view.busy.has('conf')||s.catalogRetry>now())return
  view.busy.add('conf');draw()
  try{
    s.lastCatalog=now()
    const rows=catalog(await feed('conf')),changes=[]
    s.catalog=rows
    s.conf=s.conf.map(c=>{
      const next=updateConf(c,rows)
      if(!c.muted&&Object.keys(next.dates).some(k=>next.dates[k]!==c.dates[k]&&next.dates[k]>now()))changes.push(c.title)
      return next
    })
    s.catalogError='';s.catalogRetry=0
    if(changes.length)await notify('conf','会议时间有更新',changes.join('、')+' · 请核对新的截止日期。')
    if(manual&&!dialog.open)toast('已更新会议数据')
  }catch(e){
    s.catalogError=e.message;s.catalogRetry=e.retry||0
    if(manual&&!dialog.open)toast(message(e.message))
  }finally{
    view.busy.delete('conf');draw()
    if($('results')&&dialog.open)searchCatalog()
    await save()
  }
}
async function syncQuota(id,manual){
  const old=s.quotas[id]||{}
  if(view.busy.has(id)||!s.tracked.includes(id))return
  if(old.retry>now()){if(manual)toast(message('limit'));return}
  view.busy.add(id)
  try{
    const raw=await feed(id)
    const history=id==='claude'?null:await feed(id+'History').catch(()=>null)
    if(!s.tracked.includes(id))return
    const q=readQuota(id,raw,history,old,now())
    s.quotas[id]=q
    const changes=quotaChanges(old,q,now())
    if(changes.length)await notify('reset',sources[id][0],changes.join(' '))
  }catch(e){
    if(s.tracked.includes(id))s.quotas[id]={...old,attempt:now(),error:e.message,retry:e.retry||0}
  }finally{view.busy.delete(id)}
}
async function syncAll(manual=false){
  const ids=s.tracked.filter(id=>manual||!s.quotas[id]?.attempt||now()-s.quotas[id].attempt>=15*minute)
  if(!ids.length||view.busy.has('reset'))return
  view.busy.add('reset')
  const pending=ids.map(id=>syncQuota(id,manual))
  draw()
  try{await Promise.all(pending);await save()}
  finally{view.busy.delete('reset');draw()}
}
async function portal(id,mode,manual=true){
  if(view.busy.has(id)||!s.pinned.includes(id))return
  view.busy.add(id);draw()
  const acc=s.accounts[id]||{rows:[]}
  try{
    if(mode==='refresh'){acc.lastAttempt=now();await save()}
    const incoming=await rpc('portal',{mode,provider:id})
    if(mode==='clear'){
      delete s.accounts[id]
      for(const key of Object.keys(s.sent))if(key.startsWith('papers|'+id+'-'))delete s.sent[key]
      toast('已清除该平台在本机的登录和投稿记录')
    }
    else{
      const result=mergePapers(id,acc,incoming,now())
      s.accounts[id]=result.account
      if(result.alerts.length)await notify('papers',providers[id][0]+' · '+result.alerts[0],'请到官网或邮箱查看详情。')
      if(manual&&!dialog.open)toast('已读取 '+result.account.rows.length+' 篇投稿')
    }
  }catch(e){
    if(e.message!=='cancel'){
      if(acc.connected&&mode!=='clear'){
        acc.error=e.message
        acc.paused=['login','verify','account'].includes(acc.error)
        acc.lastAttempt=now()
      }
      if(manual)toast(message(e.message))
    }
  }finally{view.busy.delete(id);draw();await save()}
}
async function tick(){
  if(!ready||smoke)return
  try{
    if(!dialog.open)draw()
    if(s.conf.some(x=>x.ref)&&now()-s.lastCatalog>=(s.catalogError?hour:day))void loadCatalog().catch(report)
    void syncAll().catch(report)
    await checkAlerts()
    if(checking)return
    checking=true
    try{
      for(const id of [...s.pinned]){
        if(dueForCheck(s.accounts[id],now()))await portal(id,'refresh',false)
      }
    }finally{checking=false}
  }catch(e){report(e)}
}

function modal(title,body,handler){
  formHandler=handler
  $('toast').hidden=true
  dialog.innerHTML=`<div class="dialog"><div class="bar modalHeader"><h2 id="modalTitle">${esc(title)}</h2>${ib('close','关闭','close')}</div>
    <div class="modalBody">${handler?'<form id="editForm">'+body+'</form>':body}<div role="alert" id="formError"></div></div></div>`
  if(!dialog.open)dialog.showModal()
  dialog.querySelector('[autofocus]')?.focus()
}
function field(name,title,value='',type='text',attrs=''){
  return `<label class="field">${esc(title)}<input name="${name}" type="${type}" value="${esc(value)}" ${attrs}></label>`
}
const options=(opts,value)=>Object.entries(opts).map(([k,v])=>`<option value="${esc(k)}" ${value===k?'selected':''}>${esc(v)}</option>`).join('')
const select=(name,title,opts,value)=>`<label class="field">${title}<select name="${name}">${options(opts,value)}</select></label>`
const actions=(remove='',title='保存')=>`<div class="actions">${remove}${btn('close','取消')}<button class="primary" type="submit">${title}</button></div>`
const mute=x=>`<label class="check"><input name="muted" type="checkbox" ${x?.muted?'checked':''}>关闭这项提醒</label>`
function confirmAction(title,text,label,action,danger=false){
  modal(title,`<p class="sub">${esc(text)}</p><div class="actions">${btn('close','取消')}<button type="submit" class="${danger?'danger ghost':'primary'}">${esc(label)}</button></div>`,action)
}
function entry(group,id){
  const item=s[group].find(x=>x.id===id)
  if(!item)throw Error('format')
  return item
}
const paper=(id,key=view.selected)=>s.accounts[key].rows.find(x=>x.id===id)
function inputDate(str){
  if(!str)return 0
  const t=wall(str,zone())
  if(!t)throw Error('date')
  return t
}
function confForm(id='',source=null){
  const before=id?entry('conf',id):source
  const times=before?.dates||{}
  const desc=before?.track?meta(before.track):''
  const fields=Object.entries(phases).map(([key,label])=>field(key,label,inputTime(times[key]),'datetime-local')).join('')
  const del=id?btn('deleteConf','删除','danger',id):''
  modal(id?'编辑会议':source?'确认会议':'手动添加会议',
    desc+field('title','会议名称',before?.title||'','text','required maxlength="200" autofocus')+
    '<p class="note">时间按'+esc(zone())+' 显示，未确定的阶段可以留空。</p>'+fields+mute(before)+actions(del),async data=>{
      const title=clean(data.get('title'),200),dates={},edited=new Set(before?.edited||[])
      if(!title)throw Error('required')
      for(const k of Object.keys(phases)){
        const value=data.get(k)
        const changed=value!==inputTime(times[k])
        const t=changed?inputDate(value):times[k]
        if(changed)edited.add(k)
        if(t)dates[k]=t
      }
      if(!Object.keys(dates).length&&!before?.ref)throw Error('required')
      const item={id:id||crypto.randomUUID(),title,dates,track:before?.track||'',ref:before?.ref||'',edited:[...edited],muted:data.has('muted')}
      if(!id&&item.ref&&s.conf.some(c=>c.ref===item.ref))throw Error('duplicate')
      if(id)s.conf[s.conf.indexOf(entry('conf',id))]=item
      else s.conf.push(item)
      await commit()
    })
}
function chooseConf(){
  const values=key=>Object.fromEntries([...new Set(s.catalog.map(x=>x[key]).filter(Boolean))].sort().map(k=>[k,k]))
  modal('添加会议',`<div class="bar">${btn('manual','手动添加','small plain','','edit')}${btn('load','更新列表','small','','refresh')}</div>
    ${field('query','搜索会议','','search','id="query" placeholder="名称、简称或年份" autofocus')}
    <div class="two"><select id="rank" aria-label="CCF 等级">${options({'':'全部等级',...values('rank')})}</select>
    <select id="area" aria-label="方向">${options({'':'全部方向',...values('area')})}</select></div>
    <div class="list" id="results"></div>${meta('会议数据来自 CCFDDL · 截稿时间以官网为准') }`)
  searchCatalog()
  if(!s.catalog.length||now()-s.lastCatalog>=day){
    void loadCatalog().catch(report);searchCatalog()
  }
}
function searchCatalog(){
  if(!$('results'))return
  const q=$('query').value.toLowerCase().trim(),rank=$('rank').value,area=$('area').value
  for(const k of ['rank','area']){
    if($(k).options.length===1&&s.catalog.length){
      const opts=[...new Set(s.catalog.map(x=>x[k]).filter(Boolean))].sort()
      for(const v of opts)$(k).add(new Option(v,v))
    }
  }
  const list=s.catalog.map((row,i)=>({row,i})).filter(({row:r})=>(r.title+' '+r.desc+' '+r.track).toLowerCase().includes(q)&&
    (!rank||r.rank===rank)&&(!area||r.area===area))
  const next=r=>r.dates[current(r)]||Infinity
  list.sort((a,b)=>next(a.row)-next(b.row))
  $('results').innerHTML=(s.catalogError?'<p class="note warn">无法更新会议列表，可先手动添加。</p>':'')+
    (list.map(({row:r,i})=>{
      const phase=current(r),timing=phase?phases[phase]+' '+inputTime(r.dates[phase]).replace('T',' '):r.dates.paper?'已结束':'日期待定'
      const added=s.conf.some(c=>c.ref===r.ref)
      return `<button data-act="choose" data-id="${i}" ${added?'disabled':''}><div class="grow"><h3>${esc(r.title)} ${r.rank?' · '+esc(r.rank):''}</h3>
        ${r.track?meta(r.track):''}${meta(timing)}</div>${icon(added?'check':'add')}</button>`
    }).join('')||meta(view.busy.has('conf')?'正在读取会议列表…':'没有匹配的会议'))
}

function subForm(id){
  const x=id?entry('subs',id):null
  const due=x?.due||now()+day*30
  modal(id?'编辑订阅':'添加订阅',
    field('name','订阅名称',x?.name||'','text','required maxlength="100" autofocus placeholder="例如 云存储"')+
    '<div class="two">'+field('plan','套餐',x?.plan||'','text','maxlength="100"')+
    field('cost','费用（含币种）',x?.cost||'','text','maxlength="80" placeholder="¥ 30"')+'</div>'+
    field('due','到期时间 · '+zone(),inputTime(due),'datetime-local','required')+
    select('cycle','续费周期',cycles,x?.cycle||'monthly')+
    '<div id="interval" '+(x?.cycle==='custom'?'':'hidden')+'>'+field('every','每隔几天',x?.every||30,'number','min="1" max="3650" step="1"')+'</div>'+
    mute(x)+actions(id?btn('deleteSub','删除','danger',id):''),async d=>{
    const time=inputDate(d.get('due')),name=clean(d.get('name'),100),cycle=d.get('cycle')
    const every=cycle==='custom'?Number(d.get('every')):30
    if(!name||!time||every<1||every>3650||!Number.isInteger(every))throw Error('required')
    const keep=x&&x.due===time&&x.cycle===cycle
    const item={id:id||crypto.randomUUID(),name,plan:clean(d.get('plan'),100),cost:clean(d.get('cost'),80),
      due:time,zone:keep?x.zone:zone(),cycle,every,anchor:keep?x.anchor:+d.get('due').slice(8,10),muted:d.has('muted')}
    if(id)s.subs[s.subs.indexOf(x)]=item
    else s.subs.push(item)
    await commit()
  })
}
function deadlineForm(id){
  const key=view.selected,row=paper(id,key)
  const accepted=key==='ieee'&&ieeeOutcome(row.status)
  const previous=!accepted||row.manualAfterAcceptance?row.manual:0
  modal(accepted?'终稿期限':'回复期限',`<h3>${esc(row.publication)}</h3>${meta(row.title)}
    ${field('due','截止时间 · '+zone(),inputTime(previous),'datetime-local','required autofocus')}
    <details class="gap"><summary>按邮件给出的天数计算</summary>
      ${field('from','起算时间',inputTime(now()),'datetime-local')}${field('days','天数',30,'number','min="1" max="3650" step="1"')}
      ${btn('calculate','填入截止时间','small plain gap')}</details>
    <p class="note">手动设置后，此稿件按手动期限提醒。请核对邮件中的时区和截止时刻。</p>
    ${actions(previous?btn('clearDue','清除','danger',id):'')}`,async d=>{
      const due=inputDate(d.get('due'))
      if(due<=now())throw Error('future')
      const item=paper(id,key)
      item.manual=due
      if(key==='ieee')item.manualAfterAcceptance=!!ieeeOutcome(item.status)
      await commit()
    })
}
function routine(id){
  if(!id){
    modal('自然重置提醒',s.tracked.length?'<div class="list">'+s.tracked.map(k=>
      `<button data-act="routine" data-id="${k}">${logo(k)}<div class="grow">${sources[k][0]}${meta(s.routines[k]>now()?inputTime(s.routines[k]).replace('T',' '):'未设置')}</div>${icon('edit')}</button>`
    ).join('')+'</div>':meta('请先在额度重置中添加平台。'))
    return
  }
  modal(sources[id][0]+' · 自然重置',field('due','重置时间 · '+zone(),inputTime(s.routines[id]),'datetime-local','required autofocus')+
    '<div class="note">提前 30 分钟提醒一次。可在下次额度周期开始后重新设置。</div>'+
    actions(s.routines[id]?btn('clearRoutine','清除','danger',id):''),async d=>{
      const due=inputDate(d.get('due'))
      if(due<=now())throw Error('future')
      s.routines[id]=due;await commit()
    })
}
function picker(group){
  const isPaper=group==='pinned',map=isPaper?providers:sources,ids=s[group]
  const rows=[...ids,...Object.keys(map).filter(k=>!ids.includes(k))].map(id=>{
    const i=ids.indexOf(id),yes=i!==-1
    const desc=isPaper?(['openreview','ieee'].includes(id)?map[id][2]:'试用 · '+map[id][2]):map[id][2]
    const glyph=isPaper?'<div class="avatar">'+icon('papers')+'</div>':logo(id)
    return `<div class="item">${glyph}<div class="grow"><h3>${map[id][0]}</h3>${meta(desc)}</div>
      <div class="tools">${yes&&i>0?ib('move','上移','up',id):''}${yes?
        btn('remove','移除','small',id,'',view.busy.has(id)):btn('pin','添加','small plain',id,'add')}</div></div>`
  })
  modal(isPaper?'管理投稿平台':'管理额度平台','<div class="list">'+rows.join('')+'</div>'+
    meta(isPaper?'移除后暂停检查，保留本机登录和投稿记录。':'移除平台会一并取消它的自然重置提醒。'))
}
function manage(id){
  const acc=s.accounts[id],busy=view.busy.has(id)
  modal(providers[id][0],`<div class="list">${btn('login',id==='elsevier'?'打开稿件查询':'打开官网登录', 'plain',id,'user',busy)}
    ${btn('remove','从常用平台移除','',id,'',busy)}
    ${btn('disconnect','断开连接并清除本机记录','danger',id,'',busy)}</div>
    ${acc?.profile?meta('当前账号 · '+acc.profile):''}`)
}
function pickGroup(){return view.tab==='papers'?'pinned':'tracked'}
async function action(op,id=''){
  const key=pickGroup()
  switch(op){
    case 'close':dialog.close();break
    case 'tab':case 'platform':
      if(dialog.open)dialog.close()
      if(op==='tab')navigate(id)
      else{view.selected=id;draw(true)}
      break
    case 'back':navigate(view.last);break
    case 'settings':navigate('settings');break
    case 'add':
      if(view.tab==='conf')chooseConf()
      else if(view.tab==='subs')subForm('')
      else picker(key)
      break
    case 'manual':confForm();break
    case 'conf':confForm(id);break
    case 'choose':confForm('',s.catalog[Number(id)]);break
    case 'load':await loadCatalog(true);break
    case 'sub':subForm(id);break
    case 'deleteSub':case 'deleteConf':{
      const group=op==='deleteSub'?'subs':'conf',row=entry(group,id)
      confirmAction('确认删除','将删除「'+(row.name||row.title)+'」以及相关提醒。','删除',async()=>{
        s[group]=s[group].filter(x=>x.id!==id);await commit()
      },true)
      break
    }
    case 'renew':{
      const x=entry('subs',id),next=renew(x,now())
      if(!next)throw Error('date')
      confirmAction('确认续费',x.name+' 的下次到期时间为 '+inputTime(next).replace('T',' ')+'。','已续费',async()=>{
        x.due=next;await commit()
      });break
    }
    case 'all':modal('切换投稿平台','<div class="list">'+s.pinned.map(k=>btn('platform',providers[k][0],view.selected===k?'plain':'',k)).join('')+'</div>');break
    case 'pin':
      if(!s[key].includes(id))s[key].push(id)
      if(key==='pinned')view.selected=id
      else if(s.quotas[id])s.quotas[id].attempt=0
      await commit();break
    case 'move':{
      const i=s[key].indexOf(id)
      if(i>0){s[key].splice(i,1);s[key].splice(i-1,0,id);await save();draw();picker(key)}
      break
    }
    case 'remove':{
      const remove=async()=>{
        s[key]=s[key].filter(x=>x!==id)
        if(key==='tracked')delete s.routines[id]
        await commit()
      }
      if(key==='tracked'&&s.routines[id]>now())confirmAction('移除平台','同时取消 '+sources[id][0]+' 的自然重置提醒。','移除',remove,true)
      else await remove()
      break
    }
    case 'account':manage(id);break
    case 'login':
      if(dialog.open)dialog.close()
      await portal(id,'login');break
    case 'disconnect':
      confirmAction('断开 '+providers[id][0],'将删除该平台在本机的登录资料、稿件和手动期限。官网记录不受影响。','清除并断开',async()=>{
        dialog.close();await portal(id,'clear')
      },true);break
    case 'deadline':deadlineForm(id);break
    case 'clearDue':paper(id).manual=0;delete paper(id).manualAfterAcceptance;await commit();break
    case 'calculate':{
      const fields=$('editForm').elements,days=Number(fields.days.value)
      if(!fields.from.value||!Number.isInteger(days)||days<1||days>3650)throw Error('required')
      const t=Date.parse(fields.from.value+'Z')
      fields.due.value=new Date(t+days*day).toISOString().slice(0,16)
      inputDate(fields.due.value);break
    }
    case 'routineList':routine();break
    case 'routine':routine(id);break
    case 'clearRoutine':delete s.routines[id];await commit();break
    case 'refresh':
      if(id==='conf')await loadCatalog(true)
      else if(id==='reset')await syncAll(true)
      else await portal(id,'refresh')
      break
    case 'checkUpdate':
      if(['checking','installing'].includes(view.update?.status))break
      view.update={status:'checking'};draw()
      try{view.update=await rpc('checkUpdate')}
      catch{view.update={status:'failed'}}
      draw()
      break
    case 'installUpdate':{
      const update=view.update
      if(update?.status!=='available')break
      view.update={status:'installing',tag:update.tag};draw()
      try{
        if(!await rpc('installUpdate',update.tag))view.update=update
      }catch{view.update={status:'installFailed'}}
      draw()
      break
    }
    case 'openRelease':await rpc('openRelease');break
    case 'test':
      if(await rpc('notify',{section:'settings',title:'DeadLine · 通知测试',body:'可以收到会议、投稿、订阅和额度提醒。'}))toast('已发送，请查看 Windows 通知')
      break
    case 'export':if(await rpc('export',backup(s)))toast('备份已保存');break
    case 'import':{
      if(view.busy.size)throw Error('busy')
      const text=await rpc('import')
      if(!text)break
      let imported
      try{imported=restore(JSON.parse(text))}catch{throw Error('format')}
      confirmAction('导入备份','替换本机会议、订阅、平台选择及自然重置提醒。已有投稿记录和登录状态会保留。','确认导入',async()=>{
        if(view.busy.size)throw Error('busy')
        const changed={...s,...backup(imported)}
        await rpc('save',changed)
        s=changed;dialog.close();draw();void tick()
      });break
    }
    case 'quit':native.postMessage({id:++seq,op:'quit',data:null});break
  }
}
function report(e){
  const words={date:'日期无效，请检查时区和日期。',future:'请选择未来的时间。',duplicate:'这场会议已添加。',required:'请补充名称、日期或其他必填项。'}
  toast(words[e.message]||message(e.message))
}
document.addEventListener('click',e=>{
  const b=e.target.closest('[data-act]')
  if(b&&!b.disabled)void action(b.dataset.act,b.dataset.id).catch(report)
})
dialog.addEventListener('submit',async e=>{
  e.preventDefault()
  const b=e.submitter
  if(b)b.disabled=true
  try{await formHandler(new FormData(e.target))}
  catch(error){report(error)}
  finally{if(b)b.disabled=false}
})
document.addEventListener('input',e=>{
  if(e.target.id==='query')searchCatalog()
  if(e.target.name==='cycle')$('interval').hidden=e.target.value!=='custom'
})
document.addEventListener('change',async e=>{
  if(['rank','area'].includes(e.target.id))searchCatalog()
  const k=e.target.dataset.pref
  if(!k)return
  try{
    if(k==='startup'){
      const want=e.target.checked
      view.startup=await rpc('startup',want)
      if(view.startup!==want)throw Error('storage')
    }else{
      s[k]=k==='zone'?e.target.value:e.target.checked
      await save()
    }
    draw()
  }catch(err){draw();report(err)}
})
document.addEventListener('keydown',e=>{
  if(e.key!=='Escape'||dialog.open)return
  if(view.tab==='settings')navigate(view.last)
  else void rpc('hide')
})
async function start(){
  try{
    const config=await rpc('init')
    view.version=config.version;view.startup=config.startup;smoke=config.smoke
    s=loadState(config.state)
    draw(true)
    if(smoke||config.state==null)await save()
    ready=true
    await rpc('ready',true)
  }catch{
    ready=false
    $('top').replaceChildren();$('foot').innerHTML=btn('quit','退出应用','danger')
    $('main').innerHTML='<div class="empty"><h2>无法载入本地资料</h2><p>请核对文件是否完整，并使用原 Windows 用户打开应用。已有数据不会被覆盖。</p></div>'
    if(native)void rpc('fail').catch(()=>{})
  }
}
void start()
