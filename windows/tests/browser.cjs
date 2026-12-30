// Optional Chromium smoke suite. All addresses are intercepted and all papers are invented.
const {chromium}=require(process.env.PW||'playwright')
const assert=require('node:assert/strict')
const path=require('node:path'),fs=require('node:fs')
const root=path.resolve(__dirname,'..')
const read=key=>fs.readFileSync(path.join(root,key),'utf8')
const version=read('DeadLine.csproj').match(/<Version>([^<]+)/)[1]
const out=process.env.PREVIEW_DIR
const time=Date.now(),day=86400000,iso=n=>new Date(time+n*day).toISOString()
const feeds={
  conf:{conferences:[{title:'DemoConf',description:'Demonstration',rank:{ccf:'A'},sub:'AI',confs:[{year:2027,timezone:'AoE',timeline:[{deadline:iso(11).slice(0,10)+' 23:59:59'}]}]}]},
  codex:{data:{latest_reset:{id:'c',announced_at:iso(-2),reset_type:'regular'},scheduled_reset:{id:'s',announced_at:iso(-.2),status:'scheduled',scheduled_for:iso(1)}}},
  codexHistory:{data:[]},agy:{ok:true,data:{currentTime:iso(0),latestGlobal:{id:'g',kind:'reset_completed',resetType:'global',completedAt:iso(-.1)},nextScheduled:null}},
  agyHistory:{data:{items:[]}},claude:{meta:{detector:{status:'fresh'}},providers:{claude:{events:[{kind:'reset',id:'f',verification:'curated',date:iso(-3)}]}}}
}
const or={profile:'~Demo_Author1',partial:true,rows:[{id:'a',title:'Robust Scene Mapping in Low Light',publication:'Vision Conference 2027',number:7,status:'Under Review',
  submittedAt:time-20*day,entries:[{id:'one',at:time-day,kind:'评审',detail:'7'},{id:'two',at:time-2*day,kind:'评审',detail:'6'}],tasks:[{label:'作者回复',due:time+4*day}]},
  {id:'b',title:'Learning Shape from Multiple Views',publication:'Imaging Workshop 2026',status:'Accepted',submittedAt:time-80*day}]}
const ieee='<h1>My Manuscripts</h1><section><article><h3>Under Review</h3><span>XYZ-2027-0321</span><p>Robust Scene Mapping in Low Light</p><p>IEEE Transactions on Image Processing</p><div>Created</div><div>Nov 5, 2026</div><div>Received</div><div>Nov 12, 2026</div><a>View Submission</a></article></section><section><h2>Review Assignments</h2><article><h3>Under Review</h3><span>PR-2027-1111</span><p>Private reviewer</p><p>IEEE Test</p><div>Created</div><div>Oct 2, 2026</div><a>View Submission</a></article></section>'
const table='<h1>My submissions</h1><table><tr><th>Title</th><th>Journal</th><th>Manuscript ID</th><th>Status</th></tr><tr><td>Image reconstruction</td><td>Research Letters</td><td>IM-27</td><td>With Editor</td></tr><tr hidden><td>Private reviewer</td><td>Test</td><td>H-9</td><td>Submitted</td></tr></table>'
const fixtures={
 ieee:['IEEE','https://publishingportal.ieee.org/app/dashboard',ieee],
 cmt:['CMT','https://cmt3.research.microsoft.com/Demo2027/','<h2>Author Console</h2><table><tr><th>Paper ID</th><th>Title</th><th>Status</th></tr><tr><td>42</td><td>Image reconstruction</td><td>Submitted</td></tr></table>'],
 wiley:['Publishers','https://authors.wiley.com/dashboard',table],
 taylor:['Publishers','https://rp.tandfonline.com/dashboard/',table],
 springer:['Springer','https://link.springernature.com/home/','<h1>Your research</h1><button role="tab" aria-selected="true" aria-controls="submitted">Submitted (1)</button><div id="submitted"><article data-submission-id="SN-1" data-journal="Test Journal" data-status="With Editor"><h3>Image reconstruction</h3></article></div>'],
 elsevier:['Elsevier','https://webapps.elsevier.cn/st-wechat/manuscript-status?id=test','<h2 data-cy="details-manuscript-title">Image reconstruction</h2><p data-cy="details-manuscriptnumber">Manuscript Number: PR-1</p><p data-cy="details-journalname">期刊：Example Journal</p><p data-cy="details-manuscript-status">当前进度：Under Review</p>']
}
async function run(browser){
 const results={openreview:or}
 for(const [id,[name,url,html]] of Object.entries(fixtures)){
  const p=await browser.newPage()
  await p.route('**/*',route=>route.fulfill({contentType:'text/html',body:'<html><body><main>'+html+'</main></body></html>'}))
  await p.goto(url)
  const script=read('readers/'+name+'.js')
  const text=await p.evaluate('(\n'+script+'\n)'+(id==='ieee'?'()':''))
  assert.ok(text,id);assert.doesNotMatch(text,/Private reviewer/)
  results[id]=JSON.parse(text);await p.close()
 }
 console.log('PASS 6 author-view readers on isolated fixtures')
 const p=await browser.newPage({viewport:{width:406,height:566},deviceScaleFactor:2,timezoneId:'Asia/Shanghai',locale:'zh-CN'})
 p.setDefaultTimeout(4200)
 const errors=[],alerts=[],calls=[]
 let state=null,broken=false,updateStatus='available',installTag=null
 p.on('pageerror',e=>errors.push(e.message))
 p.on('console',m=>{if(m.type()==='error')errors.push(m.text())})
 await p.route('**/*',route=>{
   const u=new URL(route.request().url())
   if(u.host!=='app.deadline.test'||u.pathname==='/favicon.ico')return route.fulfill({status:204})
   return route.fulfill({path:path.join(root,'web',u.pathname)})
 })
 await p.exposeFunction('callNative',async ({op,data,id})=>{
  calls.push(op);let value
  if(op==='init')value={state,smoke:false,startup:false,version}
  if(op==='save')state=JSON.stringify(data)
  if(op==='portal'){
   if(broken)return {id,error:'network'}
   value={pages:[results[data.provider]],partial:false}
  }
  if(op==='feed'){
    if(broken)return {id,error:'network'}
    const file=process.env.FEED_DIR&&path.join(process.env.FEED_DIR,data+'.json')
    value=file&&data!=='conf'?JSON.parse(fs.readFileSync(file)):feeds[data]
  }
  if(op==='startup')value=data
  if(op==='checkUpdate')value={status:updateStatus,tag:'v1.2.3'}
  if(op==='installUpdate'){installTag=data;value=false}
  if(op==='notify'){alerts.push(data);value=true}
  return {id,value}
 })
 await p.addInitScript(()=>{
   window.chrome=window.chrome||{}
   window.chrome.webview={postMessage:async message=>window.toShell({data:await window.callNative(message)}),
     addEventListener:(name,fn)=>window.toShell=fn}
 })
 const act=(op,id='')=>p.locator('[data-act="'+op+'"]'+(id?'[data-id="'+id+'"]':'')).first().click()
 const save=()=>p.locator('dialog[open] [type=submit]').click()
 const body=()=>p.locator('main').innerText()
 const verify=async t=>{await p.locator('main').getByText(t,{exact:false}).first().waitFor()}
 const capture=async name=>{
   await p.evaluate(()=>{document.getElementById('toast').hidden=true;document.activeElement?.blur()})
   await p.mouse.move(1,1);await p.waitForTimeout(180)
   assert.ok(await p.evaluate(()=>document.querySelector('main').scrollWidth<=document.querySelector('main').clientWidth),name+' overflow')
   if(out)await p.screenshot({path:path.join(out,name+'.png')})
 }
 try{
  await p.goto('https://app.deadline.test/index.html');await verify('添加第一场会议')
  assert.ok(!calls.includes('feed'));await act('add');await act('choose','0');await save()
  await verify('DemoConf');await capture('meeting')
  await act('tab','subs');await act('add');await p.fill('[name=name]','Example Cloud')
  await p.fill('[name=cost]','¥ 39');await save();await verify('Example Cloud')
  await act('tab','papers');await act('add');await capture('picker')
  for(const id of Object.keys(results)){
    if(id!=='openreview')await act('add')
    await act('pin',id);await act('login',id)
    await p.locator('main .paper').first().waitFor()
    assert.doesNotMatch(await body(),/上次同步|每天检查|Private reviewer/)
    console.log('PASS add and read',id)
    if(id==='ieee'){
      await capture('papers')
      results.ieee.cards[0].status='Accepted for Publication'
      await act('refresh','ieee')
      const history=p.locator('details[data-key="history-ieee"]')
      await history.locator('summary').first().click()
      await history.getByText('已录用',{exact:true}).waitFor()
      await history.getByText('进度记录').click()
      await history.getByText('Accepted for Publication',{exact:false}).waitFor()
      console.log('PASS IEEE accepted manuscript in history with original decision')
    }
  }
  await act('all');await p.locator('dialog [data-act=platform][data-id=openreview]').click()
  await capture('all-platforms')
  await p.locator('main .paper summary').first().click();await act('deadline','a')
  await p.locator('dialog summary').click();await act('calculate');await save()
  await verify('手动');await act('refresh','openreview');await verify('手动')
  broken=true;await act('refresh','openreview');await verify('保留上次');await verify('Robust')
  broken=false;await act('refresh','openreview')
  await act('add');await act('remove','openreview')
  await act('add');await act('pin','openreview');await verify('手动')
  await act('tab','reset')
  for(const id of ['codex','agy','claude']){
   await act('add');await act('pin',id)
   await p.waitForFunction(id=>document.querySelectorAll('main .card .divider').length===id,[null,'codex','agy','claude'].indexOf(id))
  }
  await capture('resets')
  await act('routine','codex');await p.fill('dialog input[name=due]',iso(2).slice(0,16));await save();await verify('自然重置')
  broken=true;await act('refresh','reset');await verify('显示已有记录')
  broken=false;await act('refresh','reset');await act('settings');await verify('Windows '+version);await act('test')
  assert.ok(!calls.includes('checkUpdate'))
  await act('checkUpdate');await verify('更新并重启');assert.ok(!calls.includes('installUpdate'))
  await act('installUpdate');await verify('更新并重启')
  assert.equal(installTag,'v1.2.3')
  updateStatus='current'
  await act('back');await p.reload();await verify('DemoConf');await act('tab','reset');await verify('自然重置')
  await act('tab','papers');await act('all');await p.locator('dialog [data-act=platform][data-id=openreview]').click();await verify('手动')
  await p.setViewportSize({width:355,height:440});await p.emulateMedia({colorScheme:'dark'});await capture('narrow')
  await act('settings');await capture('settings')
  assert.equal(calls.filter(x=>x==='checkUpdate').length,1)
  await act('checkUpdate');await verify('已是最新版本')
  console.log('PASS no automatic update, manual check, available, cancel and current')
  await act('back');await p.keyboard.press('Escape')
  await p.waitForTimeout(80)
  assert.ok(calls.includes('hide'));assert.ok(alerts.some(x=>x.title.includes('通知测试')))
  assert.deepEqual(errors,[])
  console.log('PASS UI interaction, manual deadlines, failed refresh, 7 providers, 3 feeds, restart, dark, narrow, notification and hide')
 }catch(e){console.error('content',await body(),'form',await p.locator('dialog').innerText(),errors);throw e}
}
;(async()=>{
 const browser=await chromium.launch({headless:true,executablePath:process.env.CHROME||undefined})
 try{await run(browser)}finally{await browser.close()}
})().catch(e=>{console.error(e);process.exitCode=1})
