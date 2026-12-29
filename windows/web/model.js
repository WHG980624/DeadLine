export const day=86400000, hour=3600000, minute=60000
export const providers={
  openreview:['OpenReview','OpenReview','Tasks'],
  ieee:['IEEE','IEEE','My Manuscripts'],
  elsevier:['Elsevier','Elsevier','查询结果'],
  cmt:['Microsoft CMT','CMT','My Conferences'],
  springer:['Springer Nature','Springer','Your research → Submitted'],
  taylor:['Taylor & Francis','T&F','Author Dashboard'],
  wiley:['Wiley','Wiley','My dashboard']
}
export const sources={
  codex:['Codex','ChatGPT','codex-resets.com'],
  agy:['Antigravity','Antigravity','agyreset.com'],
  claude:['Claude','Claude','claude-resets.com']
}
export const phases={abstract:'摘要注册',paper:'全文截稿',supplement:'补充材料',rebuttal:'作者回复',decision:'结果公布'}
export const phasesOf=conf=>Object.keys(phases).filter(k=>conf.dates[k]).sort((a,b)=>conf.dates[a]-conf.dates[b])
export const current=(conf,now=Date.now())=>phasesOf(conf).find(k=>conf.dates[k]>now)
export const clean=(str,n=160)=>typeof str==='string'?str.trim().replace(/\s+/g,' ').slice(0,n):''
export const validTime=t=>Number.isSafeInteger(t)&&t>0&&t<1e13
export const localZone=()=>Intl.DateTimeFormat().resolvedOptions().timeZone
export const selectedZone=s=>s.zone==='local'?localZone():'Asia/Shanghai'
const formatters=new Map()
export function stamp(ms,zone=localZone()){
  if(!validTime(ms))return ''
  if(!formatters.has(zone)) formatters.set(zone,new Intl.DateTimeFormat('sv-SE',{timeZone:zone,
    year:'numeric',month:'2-digit',day:'2-digit',hour:'2-digit',minute:'2-digit',second:'2-digit',hourCycle:'h23'}))
  return formatters.get(zone).format(ms).replace(' ','T')
}
function zero(s){
  const x=s.trim().replace(' ','T')
  if(!/^\d{4}-\d\d-\d\dT\d\d:\d\d(:\d\d)?$/.test(x)) return 0
  const ms=Date.parse(x+'Z')
  return validTime(ms)&&new Date(ms).toISOString().startsWith(x)?ms:0
}
export function wall(value,zone){
  if(!value||typeof value!=='string'||!zone) return 0
  const t=zero(value)
  if(!t)return 0
  if(/^(aoe|anywhere on earth)$/i.test(zone))return t+12*hour
  const utc=zone.match(/^UTC(?:([+-])(\d{1,2})(?::([0-5]\d))?)?$/i)
  if(utc) {
    const offset=(+utc[2]||0)*60+(+utc[3]||0)
    if(offset>14*60)return 0
    return t-(utc[1]==='-'?-1:1)*offset*minute
  }
  if(zone==='PT')zone='America/Los_Angeles'
  try{
    let ms=t
    for(let i=0;i<4;i++){
      const adjustment=t-zero(stamp(ms,zone))
      if(adjustment===0) return ms
      ms+=adjustment
    }
  }catch{}
  return 0 // Never normalize an invalid calendar date or spring-forward gap.
}
export function renew(sub,now){
  if(!['monthly','annual','quarter','custom'].includes(sub.cycle))return 0
  const start=zero(stamp(sub.due,sub.zone))
  for(let i=1;i<=5000;i++){
    const date=new Date(start)
    if(sub.cycle==='custom')date.setUTCDate(date.getUTCDate()+i*sub.every)
    else{
      date.setUTCDate(1)
      date.setUTCMonth(date.getUTCMonth()+i*({monthly:1,annual:12,quarter:3}[sub.cycle]))
      const last=new Date(Date.UTC(date.getUTCFullYear(),date.getUTCMonth()+1,0)).getUTCDate()
      date.setUTCDate(Math.min(sub.anchor,last))
    }
    const value=wall(date.toISOString().slice(0,16),sub.zone)
    if(!value)return 0
    if(value>now)return value
  }
  return 0
}

export function catalog(payload){
  const rows=[]
  if(!Array.isArray(payload?.conferences))throw Error('format')
  for(const c of payload.conferences)for(const ed of c.confs||[]){
    if(!c.title||!ed.year)continue
    const events=ed.timeline?.length?ed.timeline:[{}]
    events.forEach((e,i)=>{
      const dates={}, extra=clean(e.comment,300)
      for(const [k,source] of Object.entries({abstract:'abstract_deadline',paper:'deadline',rebuttal:'rebuttal_deadline',decision:'decision_deadline'})){
        const v=wall(e[source],ed.timezone)
        if(v)dates[k]=v
      }
      const title=clean(c.title)+' '+ed.year,track=extra||(events.length>1?'第 '+(i+1)+' 轮':'')
      const ref=[c.conference_key||c.title,ed.id||ed.year,ed.year,track].join('|')
      rows.push({ref,title,desc:clean(c.description),area:clean(c.sub,20),rank:clean(c.rank?.ccf,8),track,dates,zone:clean(ed.timezone)})
    })
  }
  if(!rows.length)throw Error('format')
  return rows
}
export function updateConf(conf,feed){
  if(!conf.ref)return conf
  const found=feed.filter(c=>c.ref===conf.ref)
  if(found.length!==1)return conf
  const dates={...conf.dates}
  for(const [key,value] of Object.entries(found[0].dates)){
    if(!conf.edited?.includes(key))dates[key]=value
  }
  return {...conf,dates}
}
export const empty=()=>({
  version:1,zone:'local',enabled:true,early:true,last15:false,conf:[],subs:[],pinned:[],tracked:[],
  accounts:{},quotas:{},routines:{},sent:{},catalog:[],lastCatalog:0
})
export function backup(s){
  const {version,zone,enabled,early,last15,conf,subs,pinned,tracked,routines}=s
  return {app:'DeadLine-Windows',version,zone,enabled,early,last15,conf,subs,pinned,tracked,routines}
}
function check(ok){if(!ok)throw Error('format')}
const str=(x,n)=>typeof x==='string'&&x.length<=n
export function restore(data){
  const out=empty()
  check(data?.app==='DeadLine-Windows'&&data.version===1&&['local','beijing'].includes(data.zone))
  out.zone=data.zone
  for(const k of ['early','enabled','last15']){check(typeof data[k]==='boolean');out[k]=data[k]}
  for(const [key,map] of [['pinned',providers],['tracked',sources]]){
    const list=data[key]
    check(Array.isArray(list)&&list.every(id=>Object.hasOwn(map,id))&&new Set(list).size===list.length)
    out[key]=list
  }
  const ids=new Set()
  for(const key of ['conf','subs']){
    check(Array.isArray(data[key])&&data[key].length<=2000)
    for(const item of data[key]){
      check(str(item?.id,64)&&/^[a-zA-Z0-9-]+$/.test(item.id)&&!ids.has(item.id)&&typeof item.muted==='boolean')
      ids.add(item.id)
      const base={id:item.id,muted:item.muted}
      if(key==='conf'){
        const {title,ref,track,edited,dates}=item
        check(str(title,200)&&title.trim()&&str(ref,650)&&str(track,300)&&dates&&typeof dates==='object'&&
          Array.isArray(edited)&&edited.every(k=>Object.hasOwn(phases,k)))
        check(Object.entries(dates).every(([k,v])=>Object.hasOwn(phases,k)&&validTime(v)))
        out.conf.push({...base,title,ref,track,dates,edited})
      }else{
        const {name,plan,cost,due,zone,cycle,every,anchor}=item
        check(str(name,100)&&name.trim()&&str(plan,100)&&str(cost,80)&&validTime(due)&&str(zone,80)&&
          ['monthly','annual','quarter','custom','once'].includes(cycle)&&
          Number.isInteger(every)&&every>0&&every<=3650&&Number.isInteger(anchor)&&anchor>=1&&anchor<=31)
        try{stamp(due,zone)}catch{throw Error('format')}
        out.subs.push({...base,name,plan,cost,due,zone,cycle,every,anchor})
      }
    }
  }
  for(const id of out.tracked)if(data.routines?.[id]){
    check(validTime(data.routines[id]));out.routines[id]=data.routines[id]
  }
  return out
}
export function loadState(text){
  if(text==null)return empty()
  const data=JSON.parse(text)
  const valid=restore(backup(data))
  check(Array.isArray(data.catalog)&&data.accounts&&data.sent&&data.quotas)
  return {...data,...backup(valid)}
}
