// Runs on the official Tasks page. The only return value is a reduced author snapshot.
// Authentication stays inside the site's WebView2 profile.
(async () => {
  if (location.origin !== 'https://openreview.net' || !/^\/tasks\/?$/.test(location.pathname)) return 'login'
  const field=(obj,key)=>String(obj?.[key]?.value ?? obj?.[key] ?? '').trim()
  const tail=x=>x.split('/').at(-1).toLowerCase().replace(/[^a-z]/g,'')
  const instant=t=>Number.isSafeInteger(t)&&t>1e11&&t<1e13?t:0
  async function request(endpoint, params={}) {
    const url = new URL('https://api2.openreview.net/'+endpoint)
    for (const [key,val] of Object.entries(params)) url.searchParams.set(key,val)
    const session=endpoint==='refreshToken'
    const resp=await fetch(url,{
      method:session?'POST':'GET',credentials:'include',redirect:'error',cache:'no-store',
      signal:AbortSignal.timeout(30000),
      headers:session?{'Accept':'application/json','Content-Type':'application/json; charset=UTF-8',
        'X-Source':'DeadLine','X-Url':'https://openreview.net/'}:{Accept:'application/json'}
    })
    if(!resp.ok) throw (resp.status===401||session&&resp.status===400?'login':
      resp.status===403?'verify':resp.status===429?'limit':'network')
    return resp.json()
  }
  async function pages(key,params,limit) {
    const items=[], seen=new Set()
    while(items.length<5000) {
      const result=await request(key,{...params,limit,offset:items.length})
      if(!Array.isArray(result[key])) throw 'partial'
      for(const entry of result[key]){
        if(!entry.id||seen.has(entry.id)) throw 'partial'
        items.push(entry); seen.add(entry.id)
      }
      if(Number.isInteger(result.count)?items.length>=result.count:result[key].length<limit) return items
      if(!result[key].length) break
    }
    throw 'partial'
  }
  function paper(n,profile){
    const invitation=n.invitations?.find(t=>/submission|^(paper|abstract|manuscript)$/.test(tail(t)))
    const c=n.content,title=field(c,'title')
    if(!invitation||!title||n.ddate||n.replyto||n.forum&&n.forum!==n.id) return
    if(Array.isArray(c.authorids?.value)&&!c.authorids.value.includes(profile)) return
    const domain=n.domain||invitation.split('/-/')[0]
    const venue=field(c,'venue').replace(/^submitted to\s*/i,'')
    const publication=(!venue||/^(under review|submitted$)/i.test(venue))?
      [domain.split('.')[0].split('/')[0],domain.split('/').find(x=>/^\d{4}$/.test(x))].filter(Boolean).join(' '):venue
    const entries=[],seen=new Set()
    for(const r of n.details?.replies||[]){
      if(!r.id||r.ddate||seen.has(r.id)||r.forum&&r.forum!==n.id) continue
      const tags=(r.invitations||[]).map(tail)
      const matches=re=>tags.some(t=>re.test(t))
      let kind='', detail=''
      if(matches(/decision|^acceptance$/)){kind='决定';detail=field(r.content,'decision').slice(0,76)}
      else if(matches(/^withdraw/)) kind='撤稿'
      else if(matches(/metareview/)) kind='综合评审'
      else if(matches(/rebuttal|authorresponse/)) kind='作者回复'
      else if(matches(/comment|discussion|response|reply/)) kind=r.signatures?.some(s=>s===profile||/\/Authors$/.test(s))?'作者回复':'新消息'
      else if(matches(/^(review|officialreview|paperreview|reviewerreport|officialpaperreview)$/)){
        kind='评审'
        const score=['rating','overall_assessment','overall_recommendation','recommendation','overall_score','score']
          .map(k=>field(r.content,k)).find(Boolean)
        detail=score?.match(/^[+-]?[\d.]+/)?.[0]?.slice(0,8)||score?.slice(0,24)||''
      }
      if(kind) {entries.push({id:r.id,kind,detail,at:instant(r.mdate)||instant(r.cdate)||instant(r.tcdate)});seen.add(r.id)}
    }
    entries.sort((a,b)=>a.at-b.at||a.id.localeCompare(b.id))
    const id=field(c,'venueid'),status=field(c,'status')
    const withdrawn=entries.some(e=>e.kind==='撤稿')||/withdrawn/i.test(id+invitation)
    const decision=entries.findLast(e=>e.kind==='决定')?.detail||field(c,'decision')||(/rejected/i.test(id)?'Reject':'')
    return {id:n.id,number:n.number,domain,title:title.slice(0,500),publication:publication.slice(0,140),entries,
      status:withdrawn?'Withdrawn':decision||status||(/under.?review/i.test(id+venue)?'Under Review':'Submitted'),
      submittedAt:instant(n.cdate)||instant(n.tcdate),tasks:[]}
  }
  try {
    const {user}=await request('refreshToken')
    const profile=user?.profile?.id||user?.profileId||user?.id
    if(typeof profile!=='string'||!profile.startsWith('~')||profile.length<2) return 'login'
    const notes=await pages('notes',{'content.authorids':profile,sort:'cdate:desc',details:'replies'},20)
    const rows=notes.map(n=>paper(n,profile)).filter(Boolean)
    let partial=false
    if(rows.length) try {
      const tasks=await pages('invitations',{invitee:true,duedate:true,type:'note',details:'replytoNote,repliedNotes,repliedEdits'},100)
      for(const t of tasks) {
        const name=tail(t.id),due=instant(t.duedate),d=t.details||{},edit=t.edit?.note||{}
        if(t.ddate||due<=Date.now()||/reviewer|reviewrevision|acknowledg/.test(name)||
          d.repliedNotes?.length||d.repliedEdits?.length) continue
        const label=/rebuttal|authorresponse|authorfeedback/.test(name)?'作者回复':
          /cameraready|finalversion/.test(name)?'终稿':/revision|resubmission/.test(name)?'修回':''
        if(!label) continue
        const forum=[d.replytoNote?.forum,d.replytoNote?.id,edit.forum,edit.replyto,edit.id,t.replyForum]
          .find(x=>typeof x==='string'&&x)
        const matches=rows.filter(r=>forum?r.id===forum:t.domain&&r.domain===t.domain&&Number.isInteger(r.number)&&
          t.id.startsWith(t.domain+'/') && t.id.split('/').some(x=>new RegExp('^(Submission|Paper)'+r.number+'$','i').test(x)))
        if(matches.length!==1) continue
        const row=matches[0]
        if(label==='修回'&&!/resubmission|major|minor/.test(name)&&!row.entries.some(e=>['评审','决定'].includes(e.kind)))continue
        if(!row.tasks.some(x=>x.label===label&&x.due===due))row.tasks.push({label,due})
      }
    } catch(e) {
      if(['login','verify','limit'].includes(e)) throw e
      partial=true
    }
    return JSON.stringify({profile,rows,partial})
  } catch(e) {return ['login','verify','limit','partial'].includes(e)?e:'network'}
})()
