import {day,hour,minute,stamp,selectedZone,providers,sources,phases,current,phasesOf} from './model.js'
import {finished,pending,ieeeOutcome} from './tracking.js'
const icons={
  add:'M12 5v14M5 12h14',close:'m6 6 12 12M6 18 18 6',back:'m14 6-6 6 6 6',
  more:'M5 12h.1M12 12h.1M19 12h.1',down:'m6 9 6 6 6-6',up:'m6 15 6-6 6 6',
  refresh:'M20 5v5h-5m5 0a8 8 0 1 0 0 5',
  clock:'M12 3a9 9 0 1 0 .01 0M12 7v5l4 2',
  conf:'M4 8h16M7 3v4m10-4v4M5 5h14a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2M7 12h2m3 0h2m-7 4h2',
  papers:'M13 3H6a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V10zM13 3v7h7M8 13h8M8 17h6',
  subs:'M5 5h14a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V7a2 2 0 0 1 2-2M3 10h18M7 15h4',
  reset:'M5 3h14M5 21h14M7 3v5l5 4 5-4V3M7 21v-5l5-4 5 4v5',
  user:'M5 20v-1a6 6 0 0 1 6-6h2a6 6 0 0 1 6 6v1M12 3a4 4 0 1 0 .01 0',
  settings:'M4 6h4m4 0h8M4 12h10m4 0h2M4 18h2m4 0h10M10 4a2 2 0 1 0 .01 0M16 10a2 2 0 1 0 .01 0M8 16a2 2 0 1 0 .01 0',
  edit:'M14 5l5 5M4 20l4-1L20 7a2 2 0 0 0 0-3l-1-1a2 2 0 0 0-3 0L4 15z',
  check:'m5 12 5 5 9-10'
}
export const esc=x=>String(x??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]))
export const icon=k=>`<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="${k==='more'?3.5:1.7}" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="${icons[k]}"/></svg>`
export const btn=(action,label,cls='',id='',glyph='',disabled=false)=>`<button type="button" class="${cls}" data-act="${action}" data-id="${esc(id)}" ${disabled?'disabled':''} ${glyph?'title="'+esc(label)+'" aria-label="'+esc(label)+'"':''}>${glyph?icon(glyph):''}${cls.split(' ').includes('icon')?'':esc(label)}</button>`
export const ib=(action,label,glyph,id='',disabled=false)=>btn(action,label,'icon',id,glyph,disabled)
export const logo=k=>`<img alt="" class="brand" src="icons/${sources[k][1]}.png">`
export const meta=t=>`<div class="meta">${esc(t)}</div>`
const note=t=>`<div class="note">${esc(t)}</div>`
const badge=(t,late=false)=>`<span class="badge ${late?'late':''}">${esc(t)}</span>`
const stat=(a,b,cls='')=>`<div class="stat ${cls}"><span>${esc(a)}</span><b>${esc(b)}</b></div>`
const fold=(id,t,body)=>`<details data-key="${esc(id)}"><summary><span>${esc(t)}</span></summary>${body}</details>`
const empty=(iconName,title,desc,label,op,id='')=>`<div class="empty"><div class="symbol">${icon(iconName)}</div><h2>${esc(title)}</h2><p>${esc(desc)}</p>${btn(op,label,'primary',id,op==='login'?'':'add')}</div>`
export const errors={storage:'本地数据未能读写，请检查当前 Windows 用户及磁盘空间。',login:'请重新登录并打开作者主页。',verify:'请在官网完成验证。',
 account:'账号或稿件列表不匹配，旧记录已保留。切换账号请先断开原账号。',partial:'只读取到部分内容，请到官网确认。',
 format:'数据格式不正确，已保留原有记录。',timeout:'等待官网超时，请稍后再试。',network:'暂时无法连接，请稍后再试。',
 paused:'电脑处于锁屏或休眠状态。',busy:'正在同步，请稍候。',limit:'官网暂时限制访问，请稍后重试。',cancel:'已取消。'}
export const message=e=>errors[e]||errors.network
export const tabNames={conf:'会议',papers:'投稿进度',subs:'订阅',reset:'额度重置'}
export const cycles={monthly:'每月',quarter:'每季',annual:'每年',custom:'自定义',once:'一次性'}
export const until=(t,n)=>{
  const v=t-n
  return v<=0?'已到期':v>day?'剩 '+Math.ceil(v/day)+' 天':v>hour?'剩 '+Math.ceil(v/hour)+' 小时':'剩 '+Math.ceil(v/minute)+' 分钟'
}
const translate=text=>({submitted:'已投稿','under review':'审稿中',accepted:'已录用',reject:'已拒稿',rejected:'已拒稿',
  withdrawn:'已撤稿','major revision':'大修','minor revision':'小修','with editor':'编辑处理中'})[text.toLowerCase()]||text

function updateRow({status,tag}={},version){
  const text=({checking:'正在检查…',current:'已是最新版本',failed:'检查失败',installing:'正在下载并校验…',
    installFailed:'更新失败',available:'发现新版本 '+tag,manual:'发现新版本 '+tag})[status]||'DeadLine v'+version
  let actions
  if(status==='available')actions=btn('checkUpdate','重新检查','plain small')+btn('installUpdate','更新并重启','primary small')
  else if(status==='manual')actions=btn('checkUpdate','重新检查','plain small')+btn('openRelease','查看发布页','plain small')
  else if(status==='installFailed')actions=btn('openRelease','发布页','plain small')+btn('checkUpdate','重试','plain small')
  else actions=btn('checkUpdate','检查更新','plain small','','',status==='checking'||status==='installing')
  return '<div class="bar"><span role="status">'+esc(text)+'</span><div class="tools">'+actions+'</div></div>'
}
export function display(state,view,now){
  const {tab,selected,busy,startup}=view,z=selectedZone(state)
  const date=t=>stamp(t,z).slice(0,10),short=t=>date(t).slice(5).replace('-',' 月 ')+' 日'
  const fmt=t=>stamp(t,z).slice(date(t).slice(0,4)===date(now).slice(0,4)?5:0,16).replace('T',' ').replaceAll('-','.')
  const counts={conf:state.conf.length,subs:state.subs.length,reset:0,
    papers:state.pinned.reduce((a,id)=>a+(state.accounts[id]?.rows.length||0),0)}
  const nav=`<nav>${Object.entries(tabNames).map(([k,t])=>`<button data-act="tab" data-id="${k}" aria-current="${k===tab}">${t}${counts[k]?'<span>'+counts[k]+'</span>':''}</button>`).join('')}</nav>`
  const add=btn('add','添加'+({papers:'投稿平台',reset:'额度平台'}[tab]||tabNames[tab]),'icon plus','','add')
  const refresh=(id,act='refresh')=>ib(act,busy.has(id)?'正在同步':'刷新','refresh',id,busy.has(id))
  let top='',main=''
  if(tab==='settings'){
    top=`<div class="row">${ib('back','返回','back')}<h1>设置</h1></div>`
    const toggle=(k,t,v)=>`<label class="bar"><span>${t}</span><input type="checkbox" data-pref="${k}" ${v?'checked':''}></label>`
    main=`<div class="settings"><div class="card">
      ${updateRow(view.update,view.version)}
      <label class="bar">显示时区<select class="grow" data-pref="zone"><option value="local" ${state.zone==='local'?'selected':''}>系统时间</option><option value="beijing" ${state.zone==='beijing'?'selected':''}>北京时间</option></select></label>
      ${toggle('startup','登录 Windows 时启动',startup)}${toggle('enabled','开启提醒',state.enabled)}
      ${toggle('early','会议提前 30 天提醒',state.early)}${toggle('last15','订阅到期前 15 分钟再提醒',state.last15)}
      <div class="bar">通知测试${btn('test','发送测试提醒','plain small')}</div></div>
      <div class="card"><div class="bar">自然重置提醒${btn('routineList','管理','plain small')}</div>
      <div class="bar">本地备份<div class="tools">${btn('export','导出','plain small')}${btn('import','导入','plain small')}</div></div>
      ${note('备份包括会议、订阅、平台选择和自然重置提醒。账号、稿件与登录信息仅保留在本机。')}</div>
      ${note('关闭窗口后，DeadLine 会留在系统托盘。退出程序后暂停提醒。')}
      <div class="bar">${meta('DeadLine  ·  Windows '+view.version)}${btn('quit','退出应用','small danger')}</div></div>`
  }else if(tab==='conf'){
    top=`<h1>会议截止</h1><div class="tools">${state.conf.some(c=>c.ref)?refresh('conf'):''}${add}</div>`
    const active=[],past=[]
    const nearest=c=>c.dates[current(c,now)]||Infinity
    for(const c of [...state.conf].sort((a,b)=>nearest(a)-nearest(b))){
      const phase=current(c,now),list=phasesOf(c)
      const ended=!phase&&!!c.dates.paper
      const summary=phase?until(c.dates[phase],now):ended?'已结束':'待公布'
      const info=[c.track,c.muted?'提醒已关闭':''].filter(Boolean).join(' · ')
      const head=`<div class="bar"><div class="grow"><h2>${esc(c.title)}</h2>${info?meta(info):''}</div>
        ${badge(summary,phase&&c.dates[phase]-now<=day)}${ib('conf','编辑会议','edit',c.id)}</div>`
      const lines=list.map(k=>stat(phases[k],fmt(c.dates[k]),k===phase?'active':c.dates[k]<=now?'past':'')).join('')
      ;(ended?past:active).push(`<article class="card">${head}${lines?'<div class="divider">'+lines+'</div>':''}</article>`)
    }
    main=active.join('')+(past.length?fold('past','已结束  '+past.length,past.join('')):'')
    if(!main)main=empty('conf','添加第一场会议','搜索会议、选择投稿轮次，或手动填写截止时间。','添加会议','add')
    if(state.catalogError&&state.conf.some(c=>c.ref))main+=note('会议数据暂时无法更新，原有时间已保留。')
  }else if(tab==='subs'){
    top=`<h1>订阅与续费</h1>${add}`
    main=[...state.subs].sort((a,b)=>a.due-b.due).map(x=>{
      const late=x.due<=now
      const desc=[x.plan,x.cost,x.cycle==='custom'?'每 '+x.every+' 天':cycles[x.cycle],x.muted?'已静音':''].filter(Boolean).join(' · ')
      return `<article class="card"><div class="bar"><div class="grow"><h2>${esc(x.name)}</h2>${meta(desc)}</div>
        ${badge(until(x.due,now),x.due-now<day)}${ib('sub','编辑订阅','edit',x.id)}</div>
        <div class="divider">${stat('到期时间',fmt(x.due))}</div>
        ${late&&x.cycle!=='once'?'<div class="gap">'+btn('renew','确认已续费','ghost small',x.id,'check')+'</div>':''}</article>`
    }).join('')||empty('subs','记录下一次续费','添加订阅的费用和到期时刻，在续费前收到提醒。','添加订阅','add')
  }else if(tab==='reset'){
    top=`<h1>额度重置</h1><div class="tools">${state.tracked.length?refresh('reset'):''}${add}</div>`
    const today=id=>state.quotas[id]?.records?.find(r=>!r.credit&&date(r.at)===date(now))?.at||0
    main=[...state.tracked].sort((a,b)=>today(b)-today(a)).map(id=>{
      const q=state.quotas[id]||{},rows=q.records||[],first=rows[0],done=today(id),n=q.next
      const creditLabel=first?.until&&first.until<=now?'重置券已过期':'重置券'
      const hint=first?.credit?'最新公告':id==='agy'?'额度重置 · Gemini':'额外重置'
      const forecast=q.forecast?.until>now
      let headline='未发布',desc='下次重置'
      if(!q.checked){headline=busy.has(id)?'读取中…':'暂无数据';desc=''}
      else if(done){headline='已重置';desc='今天 '+stamp(done,z).slice(11,16)}
      else if(n&&(!n.at||n.at>now)){headline=n.at?(n.exact?fmt(n.at):short(n.at)):'时间待定';desc=n.credit?'重置券预告':n.exact?'预计重置':'预计日期'}
      else if(forecast){headline='社区预测';desc=q.forecast.label}
      else if(first?.credit){headline=fmt(first.at);desc=creditLabel}
      const history=rows.slice(1).map(e=>stat(e.credit?'重置券':'已重置',fmt(e.at))).join('')
      const routine=state.routines[id]
      return `<article class="card"><div class="bar"><div class="row brandRow grow">${logo(id)}<div class="grow"><h2>${sources[id][0]}</h2>${meta(hint)}</div></div>
        <div class="when"><div class="emph ${done?'accent':''}">${esc(headline)}</div><small>${esc(desc)}</small></div>
        ${ib('routine','自然重置提醒','clock',id)}</div>
        ${q.error||q.checked&&!q.fresh?'<p class="note warn">'+(q.checked?(q.error?message(q.error):'公告来源暂未更新。')+' 显示已有记录。':message(q.error))+'</p>':''}
        ${first?'<div class="divider">'+stat(first.credit?'最新公告':'上次重置',fmt(first.at))+
        (first.audience?stat('适用范围',first.audience):'')+'</div>':''}
        ${routine>now?stat('自然重置',fmt(routine),'active'):''}
        ${history?fold('quota-'+id,'更早记录  '+(rows.length-1),history+note('来源 · '+sources[id][2])):''}</article>`
    }).join('')||empty('reset','选择关注的额度平台','添加 Codex、Antigravity 或 Claude，查看重置公告和历史记录。','添加平台','add')
  }
  else if(tab==='papers'){
    const ids=state.pinned,id=selected
    const visible=ids.slice(0,3)
    if(id&&!visible.includes(id))visible[2]=id
    const label=key=>`<button data-act="platform" data-id="${key}" aria-current="${id===key}"><span class="cut">${providers[key][1]}</span></button>`
    top=`<div class="tabs">${visible.map(label).join('')}${ids.length>3?ib('all','全部平台','down'):''}</div>${add}`
    if(!id)main=empty('papers','选择投稿平台','添加常用的平台，登录官网后查看稿件、评审和回复期限。','添加平台','add')
    else{
      const [name,,dest]=providers[id],acc=state.accounts[id]||{},on=acc.connected,b=busy.has(id)
      const account=acc.profile?.slice(1).replaceAll('_',' ')||''
      main=`<div class="provider bar"><div class="row grow"><div class="avatar">${icon('user')}</div><div class="grow">
        <h3>${name}</h3>${b?meta('正在读取官网…'):account?meta(account):''}</div></div>
        <div class="tools">${on&&!acc.paused?refresh(id):''}${ib('account','管理平台','more',id)}</div></div>`
      const connect=id==='elsevier'?'查询稿件':'登录官网'
      if(!on){
        const hint=id==='elsevier'?'在官网填写稿号和通讯作者姓名，打开查询结果后点击「同步投稿」。':
          '在官网登录，等 '+dest+' 加载完成后点击「同步投稿」。'
        main+=empty('papers',b?'等待官网登录':connect,hint,b?'登录窗口已打开':connect,'login',id)
      }else{
        if(acc.paused)main+=`<div class="bar card"><div class="grow sub">${message(acc.error)}</div>${btn('login','重新登录','plain',id)}</div>`
        const active=[],past=[]
        const priority=row=>pending(row,now,id)[0]?.due||Infinity
        for(const row of [...acc.rows].sort((a,b)=>priority(a)-priority(b)||b.submitted-a.submitted)){
          const reviews=row.entries.filter(e=>e.kind==='评审'),scores=reviews.map(e=>e.detail).filter(Boolean)
          const info=id==='openreview'?(reviews.length?'评审 '+reviews.length+' 份'+(scores.length?' · '+scores.join(' / '):''):'暂无可见评审'):row.stats||row.number
          const events=[...row.history.map(h=>({at:h.at,label:[translate(h.status),h.stats].filter(Boolean).join(' · ')})),
            ...row.entries.map(e=>({at:e.at,label:[e.kind,e.detail].filter(Boolean).join(' · ')}))]
          events.sort((x,y)=>y.at-x.at)
          const timeline=events.map(e=>`<div class="event">${esc(e.label)}${e.at?meta(fmt(e.at)):''}</div>`).join('')
          const outcome=id==='ieee'&&ieeeOutcome(row.status)
          const tasks=pending(row,now,id)
          const manual=row.manual>now&&(!outcome||row.manualAfterAcceptance)
          const dates=tasks.map(t=>stat((manual?'手动 · ':'')+t.label+'截止',fmt(t.due)+' · '+until(t.due,now),'active')).join('')
          const datesExtra=row.notice?note('官网期限 · '+row.notice):''
          const card=`<article class="card paper"><div class="bar"><div class="pub grow">${esc(row.publication)}</div>${badge(outcome||translate(row.status))}</div>
            <h3>${esc(row.title)}</h3>${stat(info,row.submitted?fmt(row.submitted).split(' ')[0]+' 投稿':row.received)}
            ${dates||datesExtra?'<div class="divider">'+dates+datesExtra+'</div>':''}
            ${fold('paper-'+id+row.id,'进度记录',`<div class="timeline">${timeline}</div>
            ${row.manual&&row.manual<=now?meta('手动期限已过 · '+fmt(row.manual)):''}
            ${btn('deadline',((outcome?manual:row.manual)?'修改':'设置')+(outcome?'终稿期限':'回复期限'),'small plain',row.id,'clock')}`)}</article>`
          ;(finished(row,id)&&!tasks.length?past:active).push(card)
        }
        main+=active.join('')+(past.length?fold('history-'+id,'历史记录  '+past.length,past.join('')):'')
        if(!acc.rows.length)main+=note('当前账号暂无可见投稿。')
        if(id==='elsevier')main+=btn('login','再查一篇','small plain gap',id,'add')
        if(acc.error&&!acc.paused)main+=note(message(acc.error)+' 已保留上次的记录。')
        if(acc.partial)main+=note('部分记录或期限未能核实，请到官网确认。')
      }
    }
  }
  const dayname=new Intl.DateTimeFormat('zh-CN',{weekday:'short',timeZone:z}).format(now)
  const line=`<div><div class="row"><strong>DeadLine</strong><small>${short(now)} ${dayname}</small></div>
    <div class="meta"><span class="dot ${state.enabled?'':'off'}"></span>提醒已${state.enabled?'开启':'关闭'} · ${state.zone==='local'?'系统时间':'北京时间'}</div></div>`
  return {top:(tab==='settings'?'':nav)+'<div class="topline">'+top+'</div>',main,
    foot:line+(tab==='settings'?btn('back','完成','small plain'):ib('settings','设置','settings'))}
}
