// From DeadLine’s macOS author dashboard reader.
(advanceFrom => {
  if (location.origin !== 'https://publishingportal.ieee.org' ||
      !/^\/app\/dashboard\/?$/.test(location.pathname)) return null;
  const visible = e => e && e.getClientRects().length > 0 &&
    getComputedStyle(e).visibility !== 'hidden' && !e.closest('[hidden],[aria-hidden=true]');
  const clean = s => (s || '').replace(/\s+/g, ' ').trim();
  const label = e => clean(e?.innerText);
  const all = (e, q) => [...e.querySelectorAll(q)].filter(visible);
  const root = document.querySelector('main,[role=main]') || document.body;
  const sectionLabels = 'h1,h2,h3,h4,h5,[role=heading],[role=tab]';
  const author = /^(?:my\s+)?(?:manuscripts|submissions|articles|author(?: activity| dashboard| submissions)?)\b/i;
  const assignments = /^(?:my\s+)?(?:reviewer|editor(?:ial)? tasks|review assignments|review invitations|peer review tasks)\b/i;
  const heading = all(root,sectionLabels).find(e=>author.test(label(e)) && e.getAttribute('aria-selected') !== 'false');
  const headingText = label(root);
  if (!heading && !/\bmy (manuscripts|submissions)\b/i.test(headingText)) return null;
  if (all(root,'[aria-busy=true],[role=progressbar],mat-spinner').length) return null;
  const results = new Map();
  let incomplete = false;
  function authorContext(el) {
    if (el.closest('[role=tabpanel][hidden]')) return false;
    const panel = el.closest('section,[role=tabpanel],[role=region]');
    if (panel && assignments.test(label(panel.querySelector(sectionLabels)))) return false;
    let active = !!heading;
    for (const h of all(root, sectionLabels)) {
      if (!(h.compareDocumentPosition(el) & Node.DOCUMENT_POSITION_FOLLOWING)) continue;
      if (h.getAttribute('aria-selected') === 'false') continue;
      if (assignments.test(label(h))) active = false;
      if (author.test(label(h))) active = true;
    }
    return active || (!heading && !/reviewer|review assignments/i.test(headingText));
  }
  const linesOf = el => (el.innerText||'').split(/\n|\t/).map(clean).filter(Boolean);
  const idLabel = /^(?:manuscript|submission|article|paper)\s*(?:id|number|no\.?|#)\s*:?\s*/i;
  const codePattern = /^[A-Z][A-Z0-9]*(?:-[A-Z0-9]+)*-\d[\w.-]*(?:\.R\d+)?$/i;
  const field = (lines,pattern) => {
    const i = lines.findIndex(s=>pattern.test(s));
    if (i<0) return '';
    return clean(lines[i].replace(pattern,'')) || lines[i+1] || '';
  };
  function card(element) {
    const lines = linesOf(element);
    if (lines.length<3 || lines.length>90) return null;
    const explicit = field(lines,idLabel);
    const code = explicit || lines.find(x=>codePattern.test(x) && /\d{2}/.test(x));
    if (!code || !/^[a-z0-9][\w./-]{1,89}$/i.test(code)) return null;
    const dateLabel = /^(created|received|submitted on|date submitted|last modified|submitted date|submission date)\s*:?$/i;
    const headings = all(element,'h1,h2,h3,h4,h5,[role=heading]').map(label);
    const standard = /^(?:submitted(?: for review)?|under (?:peer )?review|in (?:peer )?review|peer review|with editor|awaiting .+|decision (?:pending|in process|made)|in revision|revisions? (?:requested|required)|(?:major|minor) revision.*|(?:manuscript |article |paper |submission )?accept(?:ed)?(?:\b.*)?|reject.*|published|withdrawn|declined|in production|final files|returned to author)$/i;
    const status = field(lines,/^(?:(?:current|submission|paper|article|manuscript) )?status\s*(?::\s*|$)/i)
      || lines.find(x=>standard.test(x)) || headings.find(x=>x!==code && !author.test(x) && !/^IEEE\b/i.test(x));
    if (!status || status.length>96 || /^(?:draft|not submitted|awaiting submission|start submission)$/i.test(status)) return null;
    const idx = lines.indexOf(code);
    const end = lines.findIndex(x=>dateLabel.test(x));
    const journal = field(lines,/^(?:publication|journal|venue)(?: name| title)?\s*(?::\s*|$)/i) ||
       lines.find(x=>/^(?:IEEE\b|IEEE\/|Transactions on |Journal of |Proceedings of the IEEE)/i.test(x) && x!==code) ||
       (end>idx+2 && idx>=0 ? lines[end-1] : '');
    const group = idx>=0 && end>idx ? lines.slice(idx+1,end).filter(x=>x!==journal && x!==status) : [];
    const title = field(lines,/^(?:(?:manuscript|article|paper|submission) )?title\s*(?::\s*|$)/i) ||
       group.join(' ') || headings.find(x=>x!==status && x!==journal && x!==code && !author.test(x)) ||
       lines.find(x=>x.length>=8 && x!==status && x!==journal && !x.includes(code) && !/^(?:view |last |submitted|received|created|submission status|manuscript id|due )/i.test(x));
    if (!title || title===journal || title===status || title.length>1500) return null;
    const received = field(lines,/^(?:received|submitted on|date submitted|submission date|submitted date)\s*(?::\s*|$)/i).split(/\s+by\s+/i)[0];
    const due = field(lines,/^(?:(?:revision|response|resubmission|final files)\s+)?(?:due by|due date|deadline|due on|due)\s*(?:[:\-]\s*|\s+|$)/i);
    return {code,title,journal,status,received,due};
  }
  const actions = all(root,'a,button,[role=link],[role=button]').filter(e=>/^view submission$/i.test(label(e)));
  const rows = all(root,'article,li,tr,[role=listitem],[class*="card" i]').filter(e=>linesOf(e).some(x=>idLabel.test(x)));
  const candidates = [...actions,...rows];
  for (const e of candidates) {
    if (!authorContext(e)) continue;
    let el = actions.includes(e) ? e.parentElement : e;
    let found=false;
    for (let i=0;i<13 && el && el!==root;i++,el=el.parentElement) {
      const controls = actions.filter(a=>el.contains(a));
      if (controls.length>1 || linesOf(el).filter(x=>idLabel.test(x)).length>1) break;
      const item=card(el);
      if (!item) continue;
      results.set(item.code,item);
      found=true;
      break;
    }
    if (!found && actions.includes(e)) incomplete=true;
  }
  const empty = /(?:no (?:submitted )?(?:manuscripts|submissions|articles)(?: to display| found| yet)?\b|haven.t submitted any (?:manuscripts|articles))/i.test(headingText);
  // Only use unambiguous, read-only paging controls. Never advance a form.
  const more = all(root,'button,[role=button],a').filter(e=>{
    const name = clean(e.getAttribute('aria-label')||e.title||label(e));
    if (e.closest('form,dialog,[role=dialog]') || e.disabled || e.getAttribute('aria-disabled')==='true' ||
        !authorContext(e)) return false;
    if (e.tagName==='A') {
      const dest=new URL(e.href,location.href);
      if (dest.origin!==location.origin || dest.pathname!==location.pathname) return false;
    }
    return /^(?:go to )?next page$/i.test(name) ||
      /^(?:load|show) more(?: manuscripts| articles| submissions)$/i.test(name) ||
      (/^(?:next|load more|show more)$/i.test(name) && !!e.closest('nav,[class*=pagin i],[class*=pager i]'));
  });
  if (!results.size && !empty) return null;
  const cards=[...results.values()];
  if (typeof advanceFrom !== 'undefined') {
    if (more.length!==1 || JSON.stringify(cards.map(c=>c.code))!==JSON.stringify(advanceFrom)) return false;
    more[0].click();
    return true;
  }
  return JSON.stringify({cards,empty,incomplete:incomplete || more.length>1,next:more.length===1});
  })
