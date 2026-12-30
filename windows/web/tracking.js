import {hour,day,minute,clean,validTime,providers,sources,phases,selectedZone,stamp} from './model.js'
const parse=t=>typeof t==='string'&&validTime(Date.parse(t))?Date.parse(t):0
const gone=/^(?:accept(?:ed)?|reject(?:ed)?|desk reject(?:ed)?|declined|withdrawn|published|replaced|in production|已录用|已拒稿|已撤稿)(?:$|[\s(])/i
// Only a final author decision counts. "Reviewer accepted" and requests for
// revisions or final files must stay in the working list.
export function ieeeOutcome(status){
  const text=status.trim().toLowerCase().replace(/\s+/g,' ')
    .replace(/^(?:manuscript|article|paper|submission) (?:has been |is )?|^decision:\s*/,'')
  if(['published','published online','已发表'].includes(text))return '已发表'
  if(['in production','出版中'].includes(text))return '出版中'
  if(['录用','已录用','已接收','已接受'].includes(text)||
     /^accept(?:ed)?(?: (?:for publication|as is|for early access)|(?:\s*[-–—,:]\s*| \()(?:in production|final files (?:submitted|received)|early access|final|oral|poster|spotlight)\)?)?\.?$/.test(text))return '已录用'
  return ''
}
export function finished(row,key){
  if(key==='ieee'){
    if(ieeeOutcome(row.status))return !row.notice||!!row.manualAfterAcceptance
    if(/^accept/i.test(row.status))return false
  }
  return gone.test(row.status)
}
export function pending(row,now,key){
  const accepted=key==='ieee'&&ieeeOutcome(row.status)
  const override=row.manual>now&&(!accepted||row.manualAfterAcceptance)
  const tasks=override?[{label:accepted?'终稿':'回复',due:row.manual}]:row.tasks
  return tasks.filter(t=>t.due>now).sort((a,b)=>a.due-b.due)
}
export const dueForCheck=(acc,now)=>!!acc?.connected&&!acc.paused&&now-acc.lastAttempt>=day
function assert(ok){if(!ok)throw Error('partial')}
function precise(t){
  if(!/\d{1,2}:\d\d/.test(t)||!/(?:Z|UTC|GMT|[+-]\d\d:?\d\d)$/i.test(t))return 0
  return parse(t)
}
function rowFor(key,raw){
  const number=clean(String(raw.number??raw.code??''),100), title=clean(raw.title,1000),
    publication=clean(raw.publication||raw.journal,200),status=clean(raw.status,160)
  const id=key==='openreview'?clean(raw.id):key==='cmt'?publication+'/'+number:number
  assert(id&&title&&publication&&status)
  const entries=[],tasks=[]
  for(const e of raw.entries||[]) {
    if(!e.id||!e.kind)continue
    entries.push({id:clean(e.id),at:validTime(e.at)?e.at:0,kind:clean(e.kind,30),detail:clean(e.detail,80)})
  }
  for(const task of raw.tasks||[])if(validTime(task.due))tasks.push({label:clean(task.label,30),due:task.due})
  const notice=clean(raw.due,95)
  if(precise(notice))tasks.push({label:key==='ieee'&&ieeeOutcome(status)?'终稿':'回复',due:precise(notice)})
  const submitted=raw.submittedAt<1e11?raw.submittedAt*1000:raw.submittedAt
  const stats=['reviewsInvited','reviewsAccepted','reviewsCompleted'].map((k,i)=>raw[k]==null?'':
    ['邀请','接受邀请','完成'][i]+' '+clean(String(raw[k]),12)).filter(Boolean).join(' · ')
  return {id,title,publication,status,number,entries,tasks,stats,notice:precise(notice)?'':notice,
    received:clean(raw.received||raw.submittedOn,60),submitted:validTime(submitted)?submitted:0}
}
// Never delete a previous paper on an empty, incomplete or redirected response.
export function mergePapers(key,previous,snapshot,now){
  const {pages}=snapshot
  assert(Array.isArray(pages)&&pages.length)
  const profile=key==='openreview'?clean(pages[0].profile):''
  if(key==='openreview'&&!/^~.+/.test(profile))throw Error('login')
  if(previous.profile&&profile!==previous.profile)throw Error('account')
  // Match IEEE revisions by their base code. Keep the full code for display.
  const rowID=row=>key==='ieee'?(row.number||row.id).toUpperCase().replace(/\.R\d+$/,''):row.id
  const revision=row=>key==='ieee'?Number((row.number||row.id).match(/\.R(\d+)$/i)?.[1]||0):0
  const old=new Map()
  for(const row of previous.rows||[]){
    const id=rowID(row)
    if(!old.has(id)||revision(row)>revision(old.get(id)))old.set(id,row)
  }
  const fresh=new Map()
  let partial=!!snapshot.partial
  for(const p of pages){
    partial=partial||!!p.partial||!!p.incomplete
    const rows=key==='ieee'?p.cards:key==='elsevier'?[p.paper]:key==='openreview'?p.rows:
      key==='cmt'?p.rows||(['empty','emptyAuthor'].includes(p.kind)?[]:null):p
    assert(Array.isArray(rows))
    if(key==='ieee'&&!rows.length&&!p.empty)throw Error('partial')
    for(const raw of rows){
      const row=rowFor(key,raw),id=rowID(row),prior=fresh.get(id)
      if(prior&&revision(prior)>revision(row))continue
      if(prior&&revision(prior)===revision(row))assert(prior.title===row.title)
      fresh.set(id,row)
    }
  }
  if(!fresh.size&&(old.size||partial))throw Error('partial')
  if(!profile&&key!=='elsevier'&&old.size&&fresh.size&&![...fresh.keys()].some(id=>old.has(id)))throw Error('account')
  const alerts=[], rows=[]
  for(const [id,row] of fresh){
    const before=old.get(id)
    old.delete(id)
    if(before&&revision(before)>revision(row)){rows.push(before);partial=true;continue}
    const changed=before&&before.status!==row.status
    const reviews=before&&row.entries.some(e=>e.kind!=='作者回复'&&!before.entries.some(o=>o.id===e.id&&o.at===e.at&&o.detail===e.detail))
    const deadlines=before&&row.tasks.some(t=>!before.tasks.some(o=>o.label===t.label&&o.due===t.due))
    const counts=before&&row.stats&&row.stats!==before.stats
    row.history=before?.history?.slice()||[]
    if(!before||changed||counts)row.history.unshift({at:now,status:row.status,stats:row.stats})
    row.history=row.history.slice(0,80)
    row.manual=before?.manual||0
    if(key==='ieee'&&before?.manualAfterAcceptance&&ieeeOutcome(row.status))row.manualAfterAcceptance=true
    if(before&&partial&&!row.tasks.length&&!(key==='ieee'&&ieeeOutcome(row.status)))row.tasks=before.tasks
    if(before&&key==='openreview'&&before.entries.some(old=>!row.entries.some(e=>e.id===old.id))){
      partial=true
      row.entries=[...row.entries,...before.entries.filter(old=>!row.entries.some(e=>e.id===old.id))].sort((a,b)=>a.at-b.at)
    }
    if(previous.connected&&(changed||reviews||deadlines||counts||!before&&key!=='elsevier'))
      alerts.push(reviews?'评审或消息有更新':deadlines?'回复期限有更新':!before?'有新投稿':'投稿状态有变化')
    rows.push(row)
  }
  if(old.size&&key!=='elsevier')partial=true
  rows.push(...old.values())
  return {account:{profile,connected:true,paused:false,lastAttempt:now,partial,rows,error:''},alerts}
}
const idOf=r=>clean(String(r?.signalId||r?.id||''),120)
function completed(key,r,now){
  if(!r||!idOf(r))return
  if(key==='claude'&&(r.kind!=='reset'||r.verification!=='curated'||r.resetType&&r.resetType!=='banked'))return
  if(key==='agy'&&(r.kind!=='reset_completed'||!['global','banked','global_and_banked'].includes(r.resetType)))return
  if(key==='codex'&&!['regular','banked'].includes(r.reset_type))return
  const at=parse(r.announced_at||r.completedAt||r.effectiveAt||r.announcedAt||r.date)
  if(!at||at>now)return
  return {id:idOf(r),at,credit:(r.reset_type||r.resetType)==='banked',
    audience:clean(typeof r.scope==='string'?r.scope:r.scope?.modelScope==='gemini'?'Gemini':'',120),
    until:parse(r.usableUntil)}
}
export function readQuota(key,raw,history,old,now){
  const d=raw.data
  let latest=[],records=[],schedule,forecast,fresh=true
  if(key==='codex'){
    assert(d&&Object.hasOwn(d,'latest_reset')&&Object.hasOwn(d,'scheduled_reset')&&(!raw.meta||raw.meta.api_version==='v1'))
    latest=[d.latest_reset]; records=history?.data||[]
    if(d.scheduled_reset?.status==='scheduled')schedule=d.scheduled_reset
    const watch=d.active_watch
    if(['elevated','strong'].includes(watch?.level)&&parse(watch.expires_at)>now&&parse(watch.observed_at)<=now)
      forecast={until:parse(watch.expires_at),label:clean(watch.forecast_window,80)}
  }else if(key==='agy'){
    assert(raw.ok&&d&&Object.hasOwn(d,'latestGlobal')&&Object.hasOwn(d,'nextScheduled'))
    const age=now-parse(d.currentTime)
    fresh=age>=-2*minute&&age<hour
    latest=[d.latestGlobal,d.latestBanked]
    records=history?.data?.items||[]
    if(d.nextScheduled?.kind==='reset_scheduled')schedule=d.nextScheduled
  }else{
    records=raw.providers?.claude?.events
    fresh=raw.meta?.detector?.status==='fresh'
  }
  assert(Array.isArray(records))
  const map=new Map((old?.records||[]).map(e=>[e.id,e]))
  for(const r of [...records,...latest]){
    const event=completed(key,r,now)
    if(event)map.set(event.id,event)
    else if(r&&latest.includes(r))throw Error('format')
  }
  if(key==='claude')assert(records.some(r=>completed(key,r,now)))
  let next=null
  if(schedule&&!map.has(idOf(schedule))&&!latest.some(r=>r?.relatedRecordIds?.includes(schedule.id))){
    const at=parse(schedule.scheduled_for||schedule.effectiveAt||schedule.scheduleWindow?.endAt)
    const announced=parse(schedule.announced_at||schedule.announcedAt)
    if(announced&&announced<=now&&(at?at>now:now-announced<day)){
      const exact=key==='agy'&&schedule.schedulePrecision==='datetime'&&schedule.scheduleBasis==='explicit'&&
        schedule.scheduleTimingSource==='explicit'&&!schedule.scheduleConstraint&&!schedule.scheduleWindow
      next={at,announced,id:idOf(schedule),exact,credit:(schedule.resetType||schedule.reset_type)==='banked',
        estimated:schedule.scheduleBasis==='inferred'}
    }
  }
  return {next,forecast,fresh,checked:now,attempt:now,records:[...map.values()].sort((a,b)=>b.at-a.at).slice(0,40)}
}
export function quotaChanges(before,after,now){
  if(!before?.checked||!after.fresh)return []
  const recent=after.records.find(e=>e.at>before.checked&&now-e.at<day&&!before.records.some(r=>r.id===e.id))
  const result=[]
  if(recent)result.push(recent.credit?'有新的重置券。':'已发布新的重置公告。')
  const n=after.next
  if(n&&!n.estimated&&!n.credit&&(n.id!==before.next?.id||n.at!==before.next.at))result.push('额外重置预告有更新。')
  return result
}
export function reminders(s,now){
  if(!s.enabled)return []
  const list=[],zone=selectedZone(s)
  function add(section,id,title,due,windows){
    const delta=due-now
    if(!validTime(due)||delta<=0)return
    const w=windows.find(n=>delta<=n)
    if(!w)return
    const key=[section,id,due,w].join('|')
    if(s.sent[key])return
    const unit=delta>day?day:delta>hour?hour:minute
    const left=Math.ceil(delta/unit)+(unit===day?' 天':unit===hour?' 小时':' 分钟')
    list.push({key,section,title,body:stamp(due,zone).slice(5,16).replace('T',' ')+' · 剩余 '+left,due})
  }
  for(const x of s.conf)if(!x.muted)for(const k of ['abstract','paper','supplement','rebuttal']){
    add('conf',x.id+'-'+k,x.title+' · '+phases[k],x.dates[k],k==='supplement'?[day]:[day,7*day,...s.early?[30*day]:[]])
  }
  for(const x of s.subs)if(!x.muted)add('subs',x.id,x.name+' · 即将到期',x.due,[...s.last15?[15*minute]:[],hour,day])
  for(const id of s.pinned)for(const row of s.accounts[id]?.rows||[]){
    if(finished(row,id)&&!row.manual&&!row.tasks.length)continue
    for(const t of pending(row,now,id))add('papers',id+'-'+row.id+'-'+t.label,providers[id][0]+' · '+t.label+'截止',t.due,[hour,day,7*day])
  }
  for(const id of s.tracked){
    add('reset',id+'-routine',sources[id][0]+' · 自然重置',s.routines[id],[30*minute])
    const q=s.quotas[id]
    if(q?.fresh&&!q.error&&now-q.checked<20*minute&&q.next?.exact&&!q.next.credit&&!q.next.estimated)
      add('reset',id+'-extra',sources[id][0]+' · 额外重置',q.next.at,[30*minute])
  }
  return list.sort((a,b)=>a.due-b.due)
}
