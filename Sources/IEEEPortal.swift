import Foundation
import WebKit

// Read manuscripts only on the author's dashboard. Sign-in detection checks for
// visible controls, never their values, cookies, tokens or hidden application state.
enum IEEEPortal {
  static let dashboard = URL(string: "https://publishingportal.ieee.org/app/dashboard")!
  static let login = URL(string: "https://publishingportal.ieee.org/app/login")!
  static func allows(_ url: URL?) -> Bool {
    guard let url, url.scheme == "https", url.user == nil, url.password == nil, url.port == nil || url.port == 443,
          let host = url.host else { return false }
    return ["publishingportal.ieee.org", "services10.ieee.org", "www.ieee.org", "ieee.org",
            "usermanagement.chronoshub.tech", "account.ieee.org"].contains(host)
  }
  static func isDashboard(_ url: URL?) -> Bool {
    allows(url) && url?.host == dashboard.host && url?.path == dashboard.path
  }

  // A trip through the identity provider is normal even with a valid session.
  // Wait for redirects, then require the same visible prompt on a settled page.
  enum Prompt: String {
    case signIn, verify
    var issue: OpenReviewIssue { self == .verify ? .verify : .signIn }
  }

  struct PromptCheck {
    private var last: Prompt?
    private var count = 0
    mutating func observe(_ prompt: Prompt?) -> OpenReviewIssue? {
      count = prompt == last ? count + 1 : 1
      last = prompt
      return count >= 6 ? prompt?.issue : nil
    }
  }

  static let visiblePrompt = #"""
  if (window !== window.top || location.protocol !== 'https:' || document.readyState !== 'complete') return null;
  const visible = el => el.getClientRects().length > 0 &&
    !el.closest('[hidden],[aria-hidden=true],[inert]') &&
    el.checkVisibility({checkOpacity:true,checkVisibilityCSS:true});
  const has = q => [...document.querySelectorAll(q)].some(visible);
  if (has('main[aria-busy=true], [role=progressbar], mat-spinner')) return null;
  if (has('input[autocomplete~="one-time-code"],iframe[title*="challenge" i],input[name="otp" i]')) return 'verify';
  if (has('input[type=password]:enabled,input[autocomplete~="username"]:enabled')) return 'signIn';
  // The portal may present a single SSO button before redirecting to IEEE.
  if (location.hostname === 'publishingportal.ieee.org' && /^\/app\/login\/?$/.test(location.pathname) &&
      [...document.querySelectorAll('button:enabled, a[href], [role=button]')].some(el =>
        visible(el) && /^(?:sign in|log in|login)(?: (?:with|to|using) (?:your )?(?:an )?ieee(?: account)?)?$/i.test(el.innerText.trim())))
    return 'signIn';
  return null;
  """#

  // Match complete author decisions, never a reviewer accepting an invitation,
  // a conditional decision, or a request to upload final files.
  static func publicationOutcome(_ status: String) -> String? {
    let value = status.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
      .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
      .replacingOccurrences(of: #"^(?:manuscript|article|paper|submission) (?:has been |is )?|^decision:\s*"#,
                            with: "", options: .regularExpression)
    switch value {
    case "published", "published online", "已发表": return "Published"
    case "in production", "出版中": return "In Production"
    case "录用", "已录用", "已接收", "已接受": return "Accepted"
    default:
      let accepted = #"^accept(?:ed)?(?: (?:for publication|as is|for early access)|(?:\s*[-–—,:]\s*| \()(?:in production|final files (?:submitted|received)|early access|final|oral|poster|spotlight)\)?)?\.?$"#
      return value.range(of: accepted, options: .regularExpression) == nil ? nil : "Accepted"
    }
  }

  static func isFinal(_ value: String) -> Bool {
    let s = value.lowercased()
    return ["accepted", "rejected", "declined", "withdrawn", "published", "replaced", "in production"].contains(s)
      || s.hasPrefix("reject ") || s.hasPrefix("desk reject")
      || ["accept", "reject", "oral", "poster", "spotlight", "已录用", "已拒稿", "已撤稿"].contains(s)
      || s.range(of: #"^accept(ed)?\s*\((oral|poster|spotlight)\)$"#, options: .regularExpression) != nil
  }

  static func activity(_ status: String) -> ReviewActivity {
    let s = status.lowercased()
    if s.contains("revision") || s.contains("revise") || s.contains("return") || s.contains("resubmit") { return .revision }
    if s.contains("final file") || s.contains("camera ready") { return .finalCopy }
    if isFinal(status) || s == "decision made" { return .decision }
    return .journalStatus
  }

  static func label(_ status: String, lang: AppLanguage) -> String {
    guard lang.isChinese else { return status }
    switch status.lowercased() {
    case "under review", "in review", "in peer review", "under peer review", "peer review": return "审稿中"
    case "submitted", "submitted for review": return "已投稿"
    case "with editor": return "编辑处理中"
    case "decision pending", "decision in process", "awaiting decision": return "等待决定"
    case "decision made": return "已有决定"
    case "major revision", "major revisions required", "major revision required": return "大修"
    case "minor revision", "minor revisions required", "minor revision required": return "小修"
    case "revision requested", "revisions required", "in revision", "returned to author": return "待返修"
    case "accepted", "accept", "oral", "poster", "spotlight", "已录用": return "已录用"
    case "accepted (final files)", "final files": return "待交终稿"
    case "reject", "rejected", "declined", "desk rejected", "已拒稿": return "未录用"
    case "withdrawn": return "已撤稿"
    case "published": return "已发表"
    case "in production": return "出版中"
    case "required reviews completed", "reviews completed", "reviews complete": return "评审完成"
    case "reviewers invited", "reviewer invited": return "已邀请审稿人"
    case "editor assigned": return "已分配编辑"
    case "technical check", "initial checks": return "初审中"
    case "已投稿", "审稿中", "已撤稿": return status
    default: return status.lowercased().hasPrefix("accept") && isFinal(status) ? "已录用" : "状态更新"
    }
  }

  struct Card: Decodable, Equatable {
    var code: String
    var title: String
    var journal: String
    var status: String
    var received: String?
    var due: String?
    var revision: Int {
      guard let tail = code.uppercased().components(separatedBy: ".R").dropFirst().last else { return 0 }
      return Int(tail) ?? 0
    }
    var key: String {
      "ieee:" + code.uppercased().replacingOccurrences(of: #"\.R[0-9]+$"#, with: "", options: .regularExpression)
    }
  }
  struct Page: Decodable, Equatable {
    var cards: [Card]
    var empty: Bool
    var incomplete: Bool
    var next: Bool
  }

  // A calendar date alone is not an exact deadline. Keep that text visible
  // and let the author supply the missing time and time zone from the email.
  static func preciseDate(_ value: String) -> Date? {
    if let date = ISO8601DateFormatter().date(from: value) { return date }
    let f = DateFormatter()
    f.locale = Locale(identifier: "en_US_POSIX")
    f.isLenient = false
    for pattern in ["d MMMM yyyy HH:mm Z", "MMMM d, yyyy HH:mm Z", "d MMM yyyy HH:mm Z",
                    "MMM d, yyyy h:mm a Z", "yyyy-MM-dd HH:mm Z"] {
      f.dateFormat = pattern
      if let date = f.date(from: value) { return date }
    }
    return nil
  }

  static func papers(_ cards: [Card], at now: Date) throws -> [ReviewPaper] {
    var byID = [String: Card]()
    for c in cards {
      guard !c.code.isEmpty, c.code.count <= 90, !c.title.isEmpty, c.title.count <= 1500,
            !c.status.isEmpty, c.status.count <= 96 else { throw OpenReviewIssue.malformed }
      if let known = byID[c.key] {
        if known.revision > c.revision { continue }
        if known.revision == c.revision && known != c { throw OpenReviewIssue.malformed }
      }
      byID[c.key] = c
    }
    return byID.keys.sorted().compactMap { key in
      guard let c = byID[key] else { return nil }
      let stamp = Date(timeIntervalSince1970: floor(now.timeIntervalSince1970))
      var events: [ReviewEntry] = []
      if let received = c.received, !received.isEmpty {
        events.append(.init(id: key + "-submitted", kind: .submitted, date: preciseDate(received), detail: String(received.prefix(50))))
      }
      events.append(.init(id: UUID().uuidString, kind: .journalStatus, date: stamp, detail: c.status))
      var paper = ReviewPaper(id: key, venue: c.journal.isEmpty ? "IEEE" : String(c.journal.prefix(210)),
                              domain: "publishingportal.ieee.org", title: c.title,
                              entries: events, manuscriptID: c.code)
      if let text = c.due, !text.isEmpty {
        if let date = preciseDate(text) {
          let kind: ReviewActivity = activity(c.status) == .finalCopy || publicationOutcome(c.status) != nil ? .finalCopy : .revision
          paper.tasks = [ReplyDeadline(kind: kind, date: date, start: nil)]
        } else { paper.dueNotice = String(text.prefix(90)) }
      }
      return paper
    }
  }

  static func mergeHistory(_ incoming: inout ReviewPaper, previous: ReviewPaper) {
    guard let item = incoming.entries.last, item.kind == .journalStatus else { return }
    var entries = previous.entries
    if previous.manuscriptID != incoming.manuscriptID || previous.journalStatus != incoming.journalStatus {
      entries.append(item)
    }
    incoming.entries = entries
  }

  // Read visible text only from author cards. The current Publishing Portal uses
  // a "View Submission" action. Labelled rows are supported as well.
  static let readPage = #"""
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
  """#
}
