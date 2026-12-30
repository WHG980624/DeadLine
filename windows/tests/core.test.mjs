import test from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import vm from 'node:vm'
import {day,hour,minute,wall,stamp,renew,empty,backup,restore,loadState,catalog,updateConf} from '../web/model.js'
import {mergePapers,dueForCheck,reminders,readQuota,quotaChanges,pending} from '../web/tracking.js'
import {display} from '../web/ui.js'
const now=Date.UTC(2026,11,29,7),iso=t=>new Date(t).toISOString()
const view={tab:'papers',selected:'openreview',busy:new Set()}
test('initially no personal items, accounts or selected data sources',()=>{
 const s=loadState(null)
 for(const k of ['conf','subs','pinned','tracked']) assert.deepEqual(s[k],[])
 assert.deepEqual(reminders(s,now),[])
 assert.deepEqual(restore(backup(s)),s)
})
test('AoE, UTC offsets and Beijing roll over on the correct civil day',()=>{
 const x=wall('2026-12-31 23:59:59','AoE')
 assert.equal(stamp(x,'Asia/Shanghai'),'2027-01-01T19:59:59')
 assert.equal(x,wall('2026-12-31 23:59:59','UTC-12'))
 assert.equal(wall('2026-12-29T12:30','UTC+5:30'),now)
})
test('reject invalid dates, unknown zones and missing local hours',()=>{
 assert.equal(wall('2025-02-29 15:00','UTC'),0)
 assert.equal(wall('2026-03-08 02:30','PT'),0)
 assert.equal(wall('2026-05-01 10:00','missing'),0)
 assert.equal(wall('TBD','UTC'),0)
})
test('monthly and leap-year renewals preserve the original day and clock',()=>{
 const x={due:Date.UTC(2026,0,31,12,24),cycle:'monthly',zone:'UTC',anchor:31}
 x.due=renew(x,x.due);assert.equal(x.due,Date.UTC(2026,1,28,12,24))
 assert.equal(renew(x,x.due),Date.UTC(2026,2,31,12,24))
 assert.equal(renew({...x,cycle:'annual',anchor:29},Date.UTC(2027,6,1)),Date.UTC(2028,1,29,12,24))
})
test('cycle does not advance before confirmation or repeat when overdue',()=>{
 const s=empty();s.subs=[{due:now-1,name:'X',id:'once'}]
 assert.deepEqual(reminders(s,now),[]);assert.equal(s.subs[0].due,now-1)
})
test('one nearest alert, separate windows and opt-in 15 minutes',()=>{
 const s=empty();s.subs=[{due:now+day,name:'X',id:'a'}]
 const [a]=reminders(s,now);s.sent[a.key]=a.due
 assert.equal(reminders(s,now).length,0)
 const [b]=reminders(s,now+day-hour);s.sent[b.key]=b.due
 assert.equal(reminders(s,now+day-10*minute).length,0)
 s.last15=true;assert.equal(reminders(s,now+day-10*minute).length,1)
 s.enabled=false;assert.equal(reminders(s,now).length,0)
})
test('conference per-stage alerts and mute',()=>{
 const s=empty();s.conf=[{id:'a',title:'ABC',dates:{abstract:now+2*day,paper:now+20*day,supplement:now+2*day}}]
 assert.equal(reminders(s,now).length,2)
 s.early=false;assert.equal(reminders(s,now).length,1)
 s.conf[0].muted=true;assert.deepEqual(reminders(s,now),[])
})
test('matching tracks only, manual overrides and unknown dates survive feed changes',()=>{
 const rows=catalog({conferences:[{title:'X',confs:[{year:2027,timezone:'UTC',timeline:[{comment:'Late',deadline:'2027-01-02 08:00:00'},{comment:'Early',deadline:'TBD'}]}]}]})
 const c={...rows[0],dates:{paper:now,abstract:now-5}}
 assert.equal(updateConf(c,rows).dates.paper,Date.UTC(2027,0,2,8))
 assert.equal(updateConf(c,rows).dates.abstract,now-5)
 assert.equal(updateConf({...c,edited:['paper']},rows).dates.paper,now)
 assert.equal(updateConf(c,[rows[1]]),c)
})
test('backups exclude paper data, local cache, reminder keys and web sessions',()=>{
 const s=empty();s.accounts.ieee={profile:'private'};s.sent.private=32;s.pinned=['ieee'];s.tracked=['agy'];s.routines.agy=now
 assert.ok(!JSON.stringify(backup(s)).includes('private'))
 assert.equal(restore(backup(s)).routines.agy,now)
 assert.throws(()=>restore({...backup(s),tracked:['__proto__']}))
 assert.throws(()=>restore({...backup(s),conf:[{}]}))
 assert.throws(()=>loadState('{"v":0}'))
})
test('daily schedule counts the last attempt, respects paused logins',()=>{
 const a={connected:true,lastAttempt:now-day}
 assert.equal(dueForCheck(a,now-1),false);assert.equal(dueForCheck(a,now),true)
 a.paused=true;assert.equal(dueForCheck(a,now),false)
})
const or=(status='Submitted',entries=[],partial=false)=>({pages:[{rows:[{id:'x',title:'Safe <img src=x>',status,publication:'ABC',entries}],profile:'~Demo1',partial}]})
test('silent initial import, only notify about subsequent changes',()=>{
 const a=mergePapers('openreview',{},or(),now)
 assert.equal(a.alerts.length,0)
 const b=mergePapers('openreview',a.account,or('Under Review'),now+day)
 assert.equal(b.alerts.length,1);assert.equal(b.account.rows[0].history.length,2)
 assert.equal(mergePapers('openreview',b.account,or('Under Review'),now+day).alerts.length,0)
 const review={kind:'评审',id:'a',at:now,detail:'6'}
 assert.equal(mergePapers('openreview',b.account,or('Under Review',[review]),now+day).alerts.length,1)
})
test('manual deadlines survive daily updates and unpinning suppresses reminders',()=>{
 const s=empty(),a=mergePapers('openreview',{},or(),now)
 a.account.rows[0].manual=now+day
 s.accounts.openreview=mergePapers('openreview',a.account,or(),now).account
 assert.equal(pending(s.accounts.openreview.rows[0],now).length,1)
 assert.deepEqual(reminders(s,now),[]);s.pinned.push('openreview')
 assert.equal(reminders(s,now).length,1)
})
test('no silent switch, empty snapshot does not wipe papers',()=>{
 const a=mergePapers('openreview',{},or(),now).account
 assert.throws(()=>mergePapers('openreview',a,{pages:[{profile:'~Other',rows:[]}]},now),/account/)
 assert.throws(()=>mergePapers('openreview',a,{pages:[{profile:'~Demo1',rows:[]}]},now),/partial/)
 assert.equal(a.rows.length,1)
})
test('date-only IEEE text is not a precise deadline',()=>{
 const c={code:'XYZ-01',journal:'Journal',title:'Paper',status:'Major Revision',due:'Jan 2, 2027'}
 const paper=x=>mergePapers('ieee',{},{pages:[{cards:[x]}]},now).account.rows[0]
 assert.equal(paper(c).tasks.length,0);assert.equal(paper(c).notice,c.due)
 assert.equal(paper({...c,due:iso(now+day)}).tasks[0].due,now+day)
})
const ieeeCard=(status,code='TIP-2027-241',extra={})=>({status,code,title:'Research article',journal:'IEEE TIP',...extra})
const ieee=(prev,...cards)=>mergePapers('ieee',prev,{pages:[{cards}]},now)
function ieeeView(account){
 const s=empty();s.pinned=['ieee'];s.accounts.ieee=account
 return {html:display(s,{...view,selected:'ieee'},now).main,alerts:reminders(s,now)}
}
test('IEEE acceptance archives despite an old revision deadline and keeps one decision notification',()=>{
 const original=ieee({},ieeeCard('Major Revision')).account
 original.rows[0].manual=now+day
 const accepted=ieee(original,ieeeCard('Manuscript Accepted'))
 const view=ieeeView(accepted.account)
 assert.match(view.html,/历史记录[\s\S]*已录用/);assert.equal(view.alerts.length,0)
 assert.equal(accepted.alerts.length,1);assert.equal(accepted.account.rows[0].history.length,2)
 assert.equal(ieee(accepted.account,ieeeCard('Manuscript Accepted')).alerts.length,0)
 assert.match(ieeeView(JSON.parse(JSON.stringify(accepted.account))).html,/历史记录/)
})
test('latest IEEE revision is matched to the old record without confusing another paper',()=>{
 const a=ieee({},ieeeCard('Under Review')).account
 const result=ieee(a,ieeeCard('Accepted for Publication','TIP-2027-241.R2'),ieeeCard('Major Revision','TIP-2027-241.R1'))
 assert.equal(result.account.rows.length,1)
 assert.equal(result.account.rows[0].history.length,2)
 assert.match(ieeeView(result.account).html,/历史记录[\s\S]*TIP-2027-241.R2/)
 assert.throws(()=>ieee(a,ieeeCard('Accepted','TIP-2027-242.R1')),/account/)
})
test('IEEE keeps author actions visible and distinguishes reviewer acceptance',()=>{
 for(const status of ['Reviewer Accepted','Accepted (Final Files)','Accept with minor revisions','Decision Made','Under Review']){
  assert.doesNotMatch(ieeeView(ieee({},ieeeCard(status)).account).html,/历史记录/,status)
 }
 const item=ieee({},ieeeCard('Accepted')).account
 item.rows[0].manual=now+day;item.rows[0].manualAfterAcceptance=true
 const manual=ieeeView(ieee(item,ieeeCard('Accepted')).account)
 assert.doesNotMatch(manual.html,/历史记录/);assert.equal(manual.alerts.length,1)
 for(const due of [iso(now+day),'30 January 2027']){
   const official=ieeeView(ieee({},ieeeCard('Accepted',undefined,{due})).account)
   assert.doesNotMatch(official.html,/历史记录/)
 }
})
test('warning appears below records with no synchronization labels or raw HTML',()=>{
 const s=empty();s.pinned=['openreview'];s.accounts.openreview=mergePapers('openreview',{},or('Submitted',[],true),now).account
 const {main}=display(s,view,now)
 assert.ok(main.indexOf('未能核实')>main.indexOf('进度记录'))
 assert.doesNotMatch(main,/上次同步|每天检查|<img src=x>/)
})
test('Codex announcements can be flattened, an estimate is never a completed reset',()=>{
 const result=readQuota('codex',{data:{latest_reset:null,scheduled_reset:{id:'new',announced_at:iso(now-1),status:'scheduled',scheduled_for:iso(now+minute)}}},null,null,now)
 assert.equal(result.next.exact,false);assert.equal(result.records.length,0)
 const s=empty();s.tracked=['codex'];s.quotas.codex=result
 assert.equal(reminders(s,now).length,0)
})
test('history, credit, future and stale detectors',()=>{
 const events=[{id:'A',kind:'reset',verification:'curated',date:iso(now-1),resetType:'banked'}]
 events.push({...events[0],id:'B',date:iso(now+1)},{...events[0],id:'C',verification:'pending'})
 const q=readQuota('claude',{providers:{claude:{events}},meta:{detector:{status:'stale'}}},null,null,now)
 assert.equal(q.records.length,1);assert.equal(q.records[0].credit,true)
 assert.deepEqual(quotaChanges({checked:now-4,records:[]},q,now),[])
})
test('Antigravity exact times require fresh confirmation',()=>{
 const data={currentTime:iso(now),latestGlobal:null,nextScheduled:{id:'due',kind:'reset_scheduled',scheduleBasis:'explicit',schedulePrecision:'datetime',scheduleTimingSource:'explicit',effectiveAt:iso(now+minute),announcedAt:iso(now-1)}}
 const q=readQuota('agy',{ok:true,data},{data:{items:[]}},null,now)
 const s=empty();s.tracked=['agy'];s.quotas.agy=q
 assert.equal(reminders(s,now).length,1)
 q.error='network';assert.equal(reminders(s,now).length,0)
})
test('OpenReview API emulator only returns own submissions and unanswered author tasks',async()=>{
 const script=readFileSync(new URL('../readers/OpenReview.js',import.meta.url),'utf8')
 const note={id:'abc',invitations:['Example/2027/-/Submission'],number:1,content:{title:{value:'Demo'},authorids:{value:['~Demo1']}},details:{replies:[
   {id:'reply',invitations:['Example/-/Official_Review'],content:{rating:{value:'7: Good'},review:{value:'private text'}}}]}}
 const task={duedate:Date.now()+day,details:{replytoNote:{forum:'abc'}}}
 const payload={refreshToken:{user:{profile:{id:'~Demo1'},token:'private token'}},notes:{notes:[note,{...note,id:'reply',replyto:'abc'}]},invitations:{invitations:[
   {...task,id:'X/-/Author_Response'},{...task,id:'X/-/Reviewer_Response'},{...task,id:'X/-/Camera_Ready',details:{...task.details,repliedNotes:[{}]}}]}}
 const result=await vm.runInNewContext(script,{URL,AbortSignal,location:{origin:'https://openreview.net',pathname:'/tasks'},fetch:async(u,o)=>{
   assert.equal(u.origin,'https://api2.openreview.net');assert.equal(o.credentials,'include')
   return {ok:true,json:()=>payload[u.pathname.slice(1)]}
 }})
 assert.doesNotMatch(result,/private/);const {rows}=JSON.parse(result)
 assert.equal(rows.length,1);assert.equal(rows[0].entries[0].detail,'7');assert.equal(rows[0].tasks.length,1)
})
test('an expired local override does not suppress the next official deadline',()=>{
 const next={label:'修回',due:now+day}
 assert.deepEqual(pending({manual:now-1,tasks:[next]},now),[next])
})

test('Windows ships the same product version as macOS',t=>{
 const version=readFileSync(new URL('../DeadLine.csproj',import.meta.url),'utf8').match(/<Version>([^<]+)/)[1]
 assert.match(version,/^\d+\.\d+\.\d+$/)
 let plist
 try{plist=readFileSync(new URL('../../Info.plist',import.meta.url),'utf8')}
 catch(err){
   if(err.code!=='ENOENT')throw err
   return t.skip('Standalone Windows source archive')
 }
 assert.equal(version,plist.match(/<key>CFBundleShortVersionString<\/key>\s*<string>([^<]+)/)[1])
})
