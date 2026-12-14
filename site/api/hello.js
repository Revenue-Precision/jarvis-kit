// POST /api/hello  {email, os, lang}
// An installed Jarvis (an outside install) asks its person once whether they want news about Jarvis; when they
// type an address, `jarvis-hello` posts it here. This checks it and keeps it as a contact in Resend, in the same
// segment as the page's own list. Who came from an install is marked with a contact field (RESEND_SOURCE_PROPERTY,
// the field's key) and, when RESEND_INSTALL_SEGMENT_ID is set, by that segment too. It sends no email, so it can't
// be used to send mail to anyone.
// Settings (Vercel project environment): RESEND_API_KEY (required), RESEND_SEGMENT_ID, RESEND_SOURCE_PROPERTY,
// RESEND_INSTALL_SEGMENT_ID.
const dns = require('node:dns').promises;

const SHAPE = /^[A-Za-z0-9._%+-]{1,64}@[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?)+$/;

// As in subscribe.js: a domain that says it takes no mail is not a valid address; a DNS hiccup passes.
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

// A few an hour from one address is plenty for a person. This is kept in the function's memory, so it slows a
// flood down rather than stopping it; with no email sent there is little to gain from one.
const SEEN = new Map(), LIMIT = 5, HOUR = 3600e3;
function tooMany(ip) {
  const now = Date.now(), list = (SEEN.get(ip) || []).filter(t => now - t < HOUR);
  list.push(now); SEEN.set(ip, list);
  if (SEEN.size > 5000) SEEN.clear();
  return list.length > LIMIT;
}

module.exports = async function handler(req, res) {
  res.setHeader('Cache-Control', 'no-store');
  if (req.method !== 'POST') { res.setHeader('Allow', 'POST'); return res.status(405).json({ok: false, error: 'method'}); }
  // An installed Jarvis sends no Origin; a web page always does. Pages use /api/subscribe.
  if (req.headers.origin) return res.status(403).json({ok: false, error: 'origin'});
  const ip = String(req.headers['x-forwarded-for'] || '').split(',')[0].trim() || 'unknown';
  if (tooMany(ip)) return res.status(429).json({ok: false, error: 'later'});

  let body = req.body;
  if (typeof body === 'string') { try { body = JSON.parse(body); } catch (e) { body = null; } }
  if (!body || typeof body !== 'object') return res.status(400).json({ok: false, error: 'invalid'});
  const email = String(body.email || '').trim().toLowerCase();
  if (email.length > 254 || !SHAPE.test(email)) return res.status(400).json({ok: false, error: 'invalid'});
  if (!(await takesMail(email.split('@')[1]))) return res.status(400).json({ok: false, error: 'invalid'});
  if (!process.env.RESEND_API_KEY) return res.status(503).json({ok: false, error: 'setup'});

  const installs = process.env.RESEND_INSTALL_SEGMENT_ID;
  const source = /^[A-Za-z0-9_]{1,50}$/.test(process.env.RESEND_SOURCE_PROPERTY || '') ? process.env.RESEND_SOURCE_PROPERTY : '';
  try {
    const known = await resend('/contacts/' + encodeURIComponent(email), 'GET');
    if (known.status === 404) {
      const contact = {email: email, unsubscribed: false};
      const segments = [process.env.RESEND_SEGMENT_ID, installs].filter(Boolean).map(id => ({id: id}));
      if (segments.length) contact.segments = segments;
      // the contact field that says where they came from (RESEND_SOURCE_PROPERTY, e.g. jarvis_source = "install");
      // if Resend doesn't know the field, the contact is kept without it
      let made = await resend('/contacts', 'POST', source ? Object.assign({properties: {[source]: 'install'}}, contact) : contact);
      if (!made.ok && source) made = await resend('/contacts', 'POST', contact);
      if (!made.ok) return res.status(502).json({ok: false, error: 'later'});
    } else if (!known.ok) {
      return res.status(502).json({ok: false, error: 'later'});
    } else {
      // already on the page's list: note that they installed too
      if (source) {
        const noted = await resend('/contacts/' + encodeURIComponent(email), 'PATCH', {properties: {[source]: 'page+install'}});
        if (!noted.ok) console.error('source not noted', noted.status);
      }
      if (installs) {
        const added = await resend('/contacts/' + encodeURIComponent(email) + '/segments/' + encodeURIComponent(installs), 'POST');
        if (!added.ok) console.error('not added to the installs segment', added.status);
      }
    }
  } catch (e) {
    console.error('resend unreachable', e && e.message);
    return res.status(502).json({ok: false, error: 'later'});
  }
  return res.status(200).json({ok: true});
};
