// Adapted from PaperDeck source/ElsevierPortal.js (153dd0d9).
// Copyright (c) 2026 elianafang. MIT, see licenses/paperdeck-MIT.txt.
(() => {
    const error = message => JSON.stringify({error:message});
    const clean = s => String(s || '').replace(/\s+/g,' ').trim();
    const visible = node => node?.getClientRects().length && !node.closest('[hidden],[aria-hidden=true]') &&
      getComputedStyle(node).visibility !== 'hidden' ? clean(node.innerText) : '';
    const china = location.origin === 'https://webapps.elsevier.cn';

    if (window !== window.top || !china || location.pathname !== "/st-wechat/manuscript-status") return '';
    if (/too many requests|访问过于频繁|请求过于频繁|操作频繁|查询次数已达|查询次数过多|查询过于频繁/i.test((document.body?.innerText || '').slice(0,500)))
        return error('Elsevier 暂时限流，请稍后再试');
    // A publisher challenge can cover a still-rendered paper. Do not import stale details.
    const prompt = /请(?:先)?完成.{0,8}验证|请拖动.{0,8}滑块|请输入验证码|(?:^|\n)\s*(?:安全验证|人机验证)\s*(?:$|\n)|verify (?:that )?you(?: are|'re) (?:a )?human|(?:^|\n)\s*security (?:check|verification)\s*(?:$|\n)|complete (?:the )?captcha|(?:^|\n)\s*i.m not a robot\s*(?:$|\n)/i;
    const challenge = 'iframe[src*="captcha" i],iframe[title*="captcha" i],iframe[title*="challenge" i],iframe[src*="challenges.cloudflare.com" i],.geetest_panel,.nc-container,[class*="captcha-panel" i],input[autocomplete="one-time-code"]';
    if (prompt.test((document.body?.innerText || '').slice(0,4000)) ||
        Array.from(document.querySelectorAll?.(challenge) || []).some(el => {
            if (el.closest('.grecaptcha-badge,[data-size="invisible"]')) return false;
            const rect=el.getBoundingClientRect(), style=getComputedStyle(el);
            return rect.width>90 && rect.height>18 && style.visibility!=='hidden' && style.opacity!=='0';
        })) return JSON.stringify({verification:true,error:'请在 Elsevier 官网完成验证后再读取投稿。'});
    {
        // Only the result page, never the query form or masked authors.
        const get = key => document.querySelector('[data-cy="details-'+key+'"]');
        const field = (key,label) => visible(get(key)).replace(label,'').trim();
        const title = visible(get('manuscript-title'));
        const number = field('manuscriptnumber',/^Manuscript\s+Number\s*[:：]?/i);
        const publication = field('journalname',/^期刊\s*[:：]?/);
        const status = field('manuscript-status',/^当前进度\s*[:：]?/);
        if (!title || !number || !publication || !status) {
            const reason = (document.body?.innerText || '').split('\n').find(line=>/暂无记录|未找到您的论文/.test(line));
            if (reason) return error(reason.trim());
            return '';
        }
        // Read the labelled values even when the page splits a label, colon,
        // and value across different nodes or omits a data-cy attribute.
        const body = (document.body?.innerText || '').replace(/\u00a0/g,' ');
        const labelled = (label, pattern) => {
            const re = new RegExp('(?:^|\\s)'+label+'\\s*[*＊]?\\s*[:：]?\\s*[*＊]?\\s*('+pattern+')(?=\\s|$|[*＊])','i');
            return body.match(re)?.[1] || '';
        };
        const count = (key,label) => {
            const cell = visible(get('amount-reviewers'+key));
            const n = cell.match(/\d+\s*[+＋]?/g)?.at(-1) || labelled(label,'\\d+(?:\\s*[+＋])?');
            return n ? n.replace(/\s/g,'').replace('＋','+') : null;
        };
        const calendar = (value) => {
            const parts=clean(value).match(/(\d{4})\s*[年./-]\s*(\d{1,2})\s*[月./-]\s*(\d{1,2})(?!\d)/);
            if (!parts) return null;
            const [,y,m,d]=parts;
            const day=[y,m.padStart(2,'0'),d.padStart(2,'0')].join('-');
            const time=Date.parse(day);
            return Number.isFinite(time) && new Date(time).toISOString().slice(0,10)===day ? day : null;
        };
        const dayPattern = '\\d{4}\\s*[年./-]\\s*\\d{1,2}\\s*[月./-]\\s*\\d{1,2}\\s*日?';
        const submittedOn=calendar(visible(get('history-submissiondate'))) || calendar(labelled('提交日期',dayPattern));
        const statusUpdatedOn=calendar(labelled('更新时间',dayPattern)) ||
            calendar(visible(get('manuscript-updatedate'))) || calendar(visible(get('lastupdatedate')));
        return JSON.stringify({paper:{title,number,publication,status,submittedOn,statusUpdatedOn,
            reviewsCompleted:count('Completed','评审完成'),reviewsAccepted:count('Accepted','接受评审邀请'),
            reviewsInvited:count('Invited','发出评审邀请')}});
    }
})()
