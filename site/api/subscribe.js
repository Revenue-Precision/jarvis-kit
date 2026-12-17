// POST /api/subscribe  {email, os, lang}
// The page's installer asks for an email before it shows the install line. This checks the address, keeps it as a
// contact in Resend, sends the thank-you email with the same line, and answers with the install lines.
// Settings (Vercel project environment): RESEND_API_KEY (required), RESEND_SEGMENT_ID, JARVIS_FROM, JARVIS_REPLY_TO.
const dns = require('node:dns').promises;

const REPO = 'https://github.com/Revenue-Precision/jarvis-kit';
const INSTALL = {
  mac: {name: 'Mac', cmd: 'git clone ' + REPO + ' && cd jarvis-kit && ./install-mac.sh',
    where: 'no Terminal', needs: 'macOS 13 ou posterior, Apple Silicon (M1 ou mais recente) e Homebrew',
    whereEn: 'in Terminal', needsEn: 'macOS 13 or later, Apple Silicon (M1 or newer) and Homebrew'},
  linux: {name: 'Linux', cmd: 'git clone ' + REPO + ' && cd jarvis-kit && ./install.sh',
    where: 'num terminal', needs: 'Omarchy (Arch com Hyprland)',
    whereEn: 'in a terminal', needsEn: 'Omarchy (Arch with Hyprland)'},
  win: {name: 'Windows', cmd: 'git clone -b windows ' + REPO + '; cd jarvis-kit; powershell -ExecutionPolicy Bypass -File .\\install-windows.ps1',
    where: 'no PowerShell', needs: 'Windows 10 (1809) ou Windows 11, com o Git para Windows',
    whereEn: 'in PowerShell', needsEn: 'Windows 10 (1809) or Windows 11, with Git for Windows'}
};
const FROM = process.env.JARVIS_FROM || 'Jarvis <jarvis@ai.revenueprecision.com>';
const SHAPE = /^[A-Za-z0-9._%+-]{1,64}@[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?)+$/;

// A domain that says it takes no mail (no MX and no address, or a "null MX") is not a valid address.
// A DNS hiccup is not the visitor's fault: when the lookup itself fails, the address passes.
async function takesMail(domain) {
  const gone = e => e && (e.code === 'ENOTFOUND' || e.code === 'ENODATA');
  const slow = new Promise(r => setTimeout(() => r('slow'), 2500));
  const look = (async () => {
    try {
      const mx = await dns.resolveMx(domain);
      return mx.some(m => m.exchange && m.exchange !== '.');
    } catch (e) {
      if (!gone(e)) return true;
      try { return (await dns.resolve4(domain)).length > 0; } catch (e2) { return !gone(e2); }
    }
  })();
  const r = await Promise.race([look, slow]);
  return r === 'slow' ? true : r;
}

async function resend(path, method, body) {
  const r = await fetch('https://api.resend.com' + path, {
    method: method,
    headers: {Authorization: 'Bearer ' + process.env.RESEND_API_KEY, 'Content-Type': 'application/json'},
    body: body ? JSON.stringify(body) : undefined
  });
  return {status: r.status, ok: r.ok};
}

const esc = s => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');

// The thank-you email, in the language the visitor was reading the page in.
const WORDS = {
  pt: {subject: 'A sua instalação do Jarvis', hello: 'Olá,',
    line: i => 'Obrigado por experimentar o Jarvis. Aqui fica a linha de instalação para ' + i.name + '. Corra-a ' + i.where + ':',
    needs: i => 'Precisa de: ' + i.needs + '. E de uma conta Claude com Claude Code (Pro, Max ou Team).',
    after: 'Depois de instalar, o primeiro ecrã ajuda a entrar no Claude e a ligar o primeiro agente, por exemplo o resumo da manhã.',
    repo: 'O guia de instalação completo está no repositório:',
    team: 'Equipa Jarvis', why: 'Recebeu este email porque pediu a instalação do Jarvis com este endereço. Se não foi o seu caso, pode ignorá-lo.'},
  en: {subject: 'Your Jarvis install', hello: 'Hello,',
    line: i => 'Thank you for trying Jarvis. Here is the install line for ' + i.name + '. Run it ' + i.whereEn + ':',
    needs: i => 'You need: ' + i.needsEn + '. And a Claude account with Claude Code (Pro, Max or Team).',
    after: 'After installing, the first screen helps you sign in to Claude and switch on your first agent, for example the morning brief.',
    repo: 'The full installation guide is in the repository:',
    team: 'The Jarvis team', why: 'You are getting this email because someone asked for the Jarvis install with this address. If that was not you, you can ignore it.'}
};
function thankYou(os, lang) {
  const i = INSTALL[os], w = WORDS[lang] || WORDS.pt;
  const repoUrl = REPO + (os === 'win' ? '/tree/windows' : '');
  const text = [w.hello, '', w.line(i), '', i.cmd, '', w.needs(i), '', w.repo + ' ' + repoUrl, '', w.after, '', w.team, 'Revenue Precision', '', w.why].join('\n');
  const p = 'margin:0 0 16px;font:16px/1.6 -apple-system,Segoe UI,Helvetica,Arial,sans-serif;color:#1c2421';
  const html = '<div style="max-width:560px;margin:0 auto;padding:24px">'
    + '<p style="' + p + '">' + w.hello + '</p>'
    + '<p style="' + p + '">' + w.line(i) + '</p>'
    + '<pre style="margin:0 0 16px;padding:14px 16px;background:#0b1512;color:#e2f0e9;border-radius:10px;font:13px/1.6 ui-monospace,Menlo,Consolas,monospace;white-space:pre-wrap;word-break:break-all">' + esc(i.cmd) + '</pre>'
    + '<p style="' + p + '">' + w.needs(i) + '</p>'
    + '<p style="' + p + '">' + w.repo + ' <a href="' + repoUrl + '">' + repoUrl.replace('https://', '') + '</a></p>'
    + '<p style="' + p + '">' + w.after + '</p>'
    + '<p style="' + p + '">' + w.team + '<br>Revenue Precision</p>'
    + '<p style="margin:24px 0 0;font:13px/1.5 -apple-system,Segoe UI,Helvetica,Arial,sans-serif;color:#6b7a74">' + w.why + '</p>'
    + '</div>';
  return {subject: w.subject, text: text, html: html};
}

module.exports = async function handler(req, res) {
  res.setHeader('Cache-Control', 'no-store');
  if (req.method !== 'POST') { res.setHeader('Allow', 'POST'); return res.status(405).json({ok: false, error: 'method'}); }
  // Only the page itself may ask: a form on another site can't use this to send mail.
  const origin = req.headers.origin, host = req.headers['x-forwarded-host'] || req.headers.host;
  if (origin) { let from = ''; try { from = new URL(origin).host; } catch (e) {} if (from !== host) return res.status(403).json({ok: false, error: 'origin'}); }

  let body = req.body;
  if (typeof body === 'string') { try { body = JSON.parse(body); } catch (e) { body = null; } }
  if (!body || typeof body !== 'object') return res.status(400).json({ok: false, error: 'invalid'});
  const email = String(body.email || '').trim().toLowerCase();
  const os = Object.prototype.hasOwnProperty.call(INSTALL, body.os) ? body.os : 'mac';
  const lines = {mac: INSTALL.mac.cmd, linux: INSTALL.linux.cmd, win: INSTALL.win.cmd};
  // The hidden field: people never see it, form-filling robots do. They get an answer and nothing happens.
  if (body.website) return res.status(200).json({ok: true, commands: lines});
  if (email.length > 254 || !SHAPE.test(email)) return res.status(400).json({ok: false, error: 'invalid'});
  if (!(await takesMail(email.split('@')[1]))) return res.status(400).json({ok: false, error: 'invalid'});
  if (!process.env.RESEND_API_KEY) return res.status(503).json({ok: false, error: 'setup'});

  try {
    // One thank-you per address: someone already on the list gets the lines again, not another email.
    const known = await resend('/contacts/' + encodeURIComponent(email), 'GET');
    if (known.status === 404) {
      const contact = {email: email, unsubscribed: false};
      if (process.env.RESEND_SEGMENT_ID) contact.segments = [{id: process.env.RESEND_SEGMENT_ID}];
      // Which computer and language, so news can go to the right people. If Resend refuses the extra fields, sign up without them.
      const lang = body.lang === 'en' ? 'en' : 'pt';
      let made = await resend('/contacts', 'POST', Object.assign({properties: {jarvis_os: os, jarvis_lang: lang}}, contact));
      if (!made.ok) made = await resend('/contacts', 'POST', contact);
      if (!made.ok) return res.status(502).json({ok: false, error: 'later'});
      const mail = Object.assign({from: FROM, to: [email], tags: [{name: 'source', value: 'jarvis-landing'}]}, thankYou(os, body.lang === 'en' ? 'en' : 'pt'));
      if (process.env.JARVIS_REPLY_TO) mail.reply_to = process.env.JARVIS_REPLY_TO;
      const sent = await resend('/emails', 'POST', mail);
      if (!sent.ok) console.error('thank-you email not sent', sent.status);
    } else if (!known.ok) {
      return res.status(502).json({ok: false, error: 'later'});
    }
  } catch (e) {
    console.error('resend unreachable', e && e.message);
    return res.status(502).json({ok: false, error: 'later'});
  }
  return res.status(200).json({ok: true, commands: lines});
};
