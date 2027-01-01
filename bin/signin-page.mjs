// Claude sign-in: a page on this Mini where its owner renews the Claude login from their phone, without a session.
// Turned on with ~/system/bin/signin-page, which also says who the owner is. Tailscale puts it on the owner's own network and tells it who is asking.
// The owner approves on Claude's own page and brings the code back. Nothing here opens or presses anything on claude.ai: Anthropic's
// terms don't allow that by script. Don't automate it. The work is done by renew-login.sh. No token passes through here; the code works once.
import http from 'node:http'; import path from 'node:path'; import { spawn } from 'node:child_process';
const LINK = /https:\/\/(?:claude\.ai|claude\.com|platform\.claude\.com)\/[\w/.-]*oauth\/authorize\?[^\s"'<>]+/, HALF_HOUR = 30 * 60e3;
const HEAD = { 'cache-control': 'no-store', 'x-content-type-options': 'nosniff', 'referrer-policy': 'no-referrer', 'content-security-policy': "default-src 'none'; script-src 'self'; style-src 'self'; connect-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'" };

const HTML = `<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1,viewport-fit=cover"><title>Claude Sign-in</title><link rel="stylesheet" href="/signin/app.css"></head>
<body><main><h1>Claude Sign-in</h1><div id="card" aria-live="polite"><div class="spin" role="status" aria-label="Loading"></div></div></main><script src="/signin/app.js" type="module"></script></body></html>`;
const CSS = `:root{--cream:#F3E4CD;--light:#FFF8EC;--navy:#01426A;--rust:#BD472A;--line:#DCC9A6;color-scheme:light;-webkit-text-size-adjust:100%}
*{box-sizing:border-box}html{background:var(--cream)}body{margin:0;min-height:100dvh;background:var(--cream);color:var(--navy);font:500 17px/1.4 system-ui,sans-serif}
main{width:min(100%,460px);margin:auto;padding:calc(max(28px,16dvh) + env(safe-area-inset-top)) 22px calc(28px + env(safe-area-inset-bottom))}h1{margin:0 0 18px;font:800 32px/1.1 system-ui,sans-serif;letter-spacing:-.02em}
#card{background:var(--light);border-radius:22px;padding:24px 22px;min-height:172px;display:flex;flex-direction:column;justify-content:center;gap:14px}#card>*{animation:in .25s both}@keyframes in{from{opacity:0;transform:translateY(6px)}}
p{margin:0}.until b{display:block;font-size:min(20px,5.1vw);line-height:1.4;white-space:nowrap}#card>div:empty:not(.spin){display:none}.error{color:var(--rust);font-weight:700}
.btn{display:flex;align-items:center;justify-content:center;width:100%;height:52px;border:0;border-radius:26px;background:var(--navy);color:var(--cream);font:700 17px system-ui,sans-serif;text-decoration:none;cursor:pointer;touch-action:manipulation;-webkit-tap-highlight-color:transparent;transition:background-color .2s,transform .2s}
.btn.second{background:none;box-shadow:inset 0 0 0 2px var(--navy);color:var(--navy)}.btn:active{transform:scale(.98)}.btn:disabled{opacity:.55}.btn:focus-visible{outline:3px solid var(--rust);outline-offset:2px}@media(hover:hover){.btn:hover:not(:disabled){background:var(--rust);color:var(--light);box-shadow:none}}
.field{position:relative}.field input{width:100%;height:60px;padding:22px 16px 6px;border:1px solid var(--line);border-radius:14px;background:#fff;color:var(--navy);font:500 17px system-ui,sans-serif;outline:0}.field input:focus{border-color:#a99368}
.field label{position:absolute;left:17px;top:19px;pointer-events:none;opacity:.7;transform-origin:0 0;transition:transform .15s}.field input:focus+label,.field input:not(:placeholder-shown)+label{transform:translateY(-11px) scale(.76)}
.spin{align-self:center;width:28px;height:28px;border-radius:50%;border:3px solid var(--line);border-top-color:var(--navy);animation:spin .8s linear infinite!important}.btn .spin{width:22px;height:22px;border-color:#ffffff55;border-top-color:currentColor}@keyframes spin{to{transform:rotate(1turn)}}
@media(prefers-reduced-motion:reduce){#card>*{animation:none}}
small{display:block;font-size:15px;font-weight:700;opacity:.75}h2{margin:2px 0 6px;font-size:22px;line-height:1.25}.quiet{align-self:center;padding:8px 12px;color:var(--navy);font-weight:700;font-size:15px;text-decoration:underline;text-underline-offset:3px;touch-action:manipulation}`;
const JS = `const card = document.getElementById('card');
const el = (tag, props = {}, ...kids) => { const e = Object.assign(document.createElement(tag), props); e.append(...kids); return e; };
const show = (...kids) => card.replaceChildren(...kids);
async function ask(at, body) {
  try { const r = await fetch('/signin/api/' + at, { ...(body && { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify(body) }), signal: AbortSignal.timeout(75000) }); return { ok: r.ok, ...await r.json() }; }
  catch { return { ok: false, error: "Can't reach your Mini. Try again." }; }
}
const button = (text, work, cls = '') => { const b = el('button', { className: 'btn ' + cls, type: 'button', textContent: text }); b.onclick = async () => { b.disabled = true; b.replaceChildren(el('span', { className: 'spin', role: 'status', ariaLabel: 'Working' })); await work(); if (b.isConnected) { b.disabled = false; b.textContent = text; } }; return b; };
const day = (s) => { const d = new Date(String(s)); return isNaN(d) ? s : d.toLocaleDateString('en-US', { weekday: 'long', month: 'long', day: 'numeric' }) + ' at ' + d.toLocaleTimeString('en-US', { hour: 'numeric', minute: '2-digit' }); };
const until = (label, s) => el('p', { className: 'until' }, label, el('b', { textContent: s ? day(s) : 'Unknown' }));
const wrong = (text) => el('p', { className: 'error', textContent: text });

function first(s, error) { show(...(error ? [wrong(error)] : []), until('Signed in until', s.until), button('Renew', async () => { const r = await ask('start', {}); r.ok ? code(r.link) : first(s, r.error); })); }
const opened = { get: (link) => { try { return sessionStorage.opened === link; } catch { return false; } }, set: (link) => { try { sessionStorage.opened = link; } catch {} } };      // iPhones can load the page again when he comes back
const toClaude = (link, cls, text) => { const a = el('a', { className: cls, href: link, target: '_blank', rel: 'noopener noreferrer', textContent: text }); a.onclick = () => { opened.set(link); setTimeout(() => paste(link), 600); }; return a; };
const step = (n, title, text) => el('div', {}, el('small', { textContent: 'Step ' + n + ' of 2' }), el('h2', { textContent: title }), el('p', { textContent: text }));
const code = (link) => opened.get(link) ? paste(link) : show(step(1, 'Approve in Claude', 'Claude opens and asks you to approve. Then it shows you a code. Copy it and come back here.'), toClaude(link, 'btn', 'Open Claude'));
function paste(link) {
  if (document.getElementById('code')) return;
  const input = el('input', { id: 'code', placeholder: ' ', autocomplete: 'off', autocapitalize: 'off', spellcheck: false, enterKeyHint: 'done' }); input.setAttribute('autocorrect', 'off');
  const note = el('div'), send = button('Finish', async () => {
    note.replaceChildren(); const r = await ask('code', { code: input.value.trim() });
    if (r.done) return show(until('Renewed. Signed in until', r.until)); if (r.again) return first(await ask('status'), r.error); note.replaceChildren(wrong(r.error));
  });
  input.onkeydown = (e) => { if (e.key === 'Enter' && !send.disabled) send.click(); };
  show(step(2, 'Paste the code', 'The one Claude showed you after you approved.'), el('div', { className: 'field' }, input, el('label', { htmlFor: 'code', textContent: 'Code' })), note, send, toClaude(link, 'quiet', 'Open Claude again'));
}
async function open() { const s = await ask('status'); if (!s.ok) return show(wrong(s.error), button('Try again', open)); s.link ? code(s.link) : first(s); }
open();`;
const FILES = { '/': [HTML, 'text/html; charset=utf-8'], '/app.js': [JS, 'text/javascript; charset=utf-8'], '/app.css': [CSS, 'text/css; charset=utf-8'] };

export function signin({ owner, home, script }) {
  let link = null, busy = null; const host = new URL(home).host;
  // the script leaves a login waiting in the background that holds on to its error channel, so only its words are read, and only until it ends
  const run = (args, limit = 60000) => new Promise((ok) => { const p = spawn('/bin/bash', [script, ...args], { stdio: ['ignore', 'pipe', 'ignore'] }); let out = ''; const t = setTimeout(() => p.kill(), limit); p.stdout.on('data', (d) => { out += d; }); p.on('error', () => { clearTimeout(t); ok({ code: 1, out }); }); p.on('exit', (code) => setTimeout(() => { clearTimeout(t); ok({ code, out }); }, 50)); });
  const waiting = () => { if (link && link.until < Date.now()) link = null; return link?.url || null; };
  const status = async () => { const until = (await run(['status'], 15000)).out.match(/login expires: +(.+)/)?.[1]?.trim(); return { until: until && until !== 'unreadable' ? until : null, link: waiting() }; };
  const one = (work) => busy ? { code: 409, body: { error: 'One moment, still working on the last one.' } } : (busy = work().finally(() => { busy = null; }));
  const start = async () => { link = null; const url = (await run(['start'])).out.match(LINK)?.[0]; if (!url) return { code: 502, body: { error: "Claude didn't give a link. Try again." } }; link = { url, until: Date.now() + HALF_HOUR }; return { code: 200, body: { link: url } }; };
  const finish = async (code) => { if (!waiting()) return { code: 410, body: { error: 'That link ran out. Start again.', again: true } }; const r = await run(['code', code]); link = null; if (/different Claude account/.test(r.out)) return { code: 403, body: { error: 'That is a different Claude account, so your Mini signed out again. Open Mighty Workflow there to sign in.', again: true } }; return /✓ Renewed/.test(r.out) ? { code: 200, body: { done: true, ...await status() } } : { code: 422, body: { error: "That code didn't work. Your old sign-in still counts. Start again.", again: true } }; };
  return http.createServer(async (req, res) => {
    const send = (code, body, type = 'application/json') => { res.writeHead(code, { ...HEAD, 'content-type': type }); res.end(type === 'application/json' ? JSON.stringify(body) : body); };
    try {
      if (req.headers['tailscale-user-login'] !== owner || req.headers.host !== host) return send(403, 'This is private.', 'text/plain');
      const at = req.url.split('?')[0].replace(/^\/signin(?=\/|$)/, '') || '/';      // Tailscale takes /signin off, but don't count on it
      if (at.startsWith('/api/') && !['same-origin', undefined].includes(req.headers['sec-fetch-site'])) return send(403, { error: 'Not allowed.' });      // only this page itself asks
      if (req.method === 'GET') { if (at === '/api/status') return send(200, await status()); const f = FILES[at]; return f ? send(200, ...f) : send(404, 'Nothing here', 'text/plain'); }
      if (req.method !== 'POST' || req.headers.origin !== new URL(home).origin || req.headers['content-type'] !== 'application/json') return send(403, { error: 'Not allowed.' });
      let raw = ''; for await (const d of req) { raw += d; if (raw.length > 4000) return send(413, { error: 'Too long.' }); }
      if (at === '/api/start') { const r = await one(start); return send(r.code, r.body); }
      if (at === '/api/code') { const code = String(JSON.parse(raw).code || '').trim(); if (!/^[\w.~#+/=-]{10,1000}$/.test(code)) return send(422, { error: "That isn't the whole code. Copy it again." }); const r = await one(() => finish(code)); return send(r.code, r.body); }
      send(404, { error: 'Nothing here.' });
    } catch { if (!res.headersSent) send(500, { error: 'Something went wrong. Try again.' }); }
  });
}
const { SIGNIN_OWNER: owner, SIGNIN_HOME: home, SIGNIN_SCRIPT: script, SIGNIN_PORT: port } = process.env;
if (process.argv[1] === import.meta.filename) { if (!owner || !home || !script) { console.error('Start it with signin-page on'); process.exit(78); } signin({ owner, home, script }).listen(+port, '127.0.0.1'); }
