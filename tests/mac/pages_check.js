// The two pages Jarvis for Mac shows in a Hammerspoon web view, run in a real browser engine (headless Chromium):
// the Needs-you tray (web/tray.html) and the set-up window (web/welcome.html). It clicks their buttons, presses keys
// and checks the messages they would send to Hammerspoon. Optional: tests/mac.sh runs it when Node has Playwright.
//   node tests/mac/pages_check.js            checks, PASS/FAIL lines, exit 1 on a failure
//   node tests/mac/pages_check.js <folder>   also saves pictures of both pages, light and dark, into the folder
const { chromium } = require('playwright');
const fs = require('fs'), path = require('path');
const WEB = path.join(__dirname, '../../modules/mac/home/.hammerspoon/jarvis/web');
const OUT = process.argv[2];
let passed = 0, failed = 0;
function check(name, ok, detail) {
  if (ok) { passed++; console.log('  PASS ' + name); } else { failed++; console.log('  FAIL ' + name + (detail ? '  (' + detail + ')' : '')); }
}
const fill = (tpl, data) => tpl.replace('/*DATA*/null', JSON.stringify(data).replace(/<\//g, '<\\/'));
const sent = page => page.evaluate(() => window.__sent || []);
const forget = page => page.evaluate(() => { window.__sent = []; });
const plainMac = s => !/[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}]/u.test(s);   // no emoji, no dingbats

const ITEMS = [
  { id: 'need:1', kind: 'approval', title: 'Send the quote to Acme (3 seats, 1,200 a year)?', detail: 'Hi Dana,\nHere is the quote we discussed: 3 seats on the Team plan...', source: 'routine: renewals', age: '2m',
    actions: [{ key: 'approve', label: 'Approve', primary: true }, { key: 'reject', label: 'Reject', danger: true }] },
  { id: 'session:abc', kind: 'session', title: 'Billing agent needs you', detail: 'Wants to use Bash: Remove node_modules', source: 'billing-api', age: 'now',
    actions: [{ key: 'open', label: 'Open Session', primary: true, hide: true }, { key: 'dismiss', label: 'Dismiss' }] },
  { id: 'job:1130', kind: 'failed', title: 'Reconcile the November payouts', detail: 'That job hit a snag. The log has the details.', source: 'voice', age: '14m',
    actions: [{ key: 'read', label: 'Read Report', primary: true, hide: true }, { key: 'dismiss', label: 'Dismiss' }] },
  { id: 'pr:https://github.example/x/1', kind: 'pr', title: 'acme-site#41  Fix the VAT total on invoices', detail: 'checks: passing', source: 'acme-site', age: 'now',
    actions: [{ key: 'open', label: 'Open on GitHub', primary: true, hide: true }, { key: 'dismiss', label: 'Dismiss' }] },
];
const key = (signs, spoken) => ({ signs, text: signs.join(''), spoken });
const KEYS = { talk: key(['⌃', '⌥', 'V'], 'Control-Option-V'), prompt: key(['⌃', '⌥', 'H'], 'Control-Option-H'),
  tray: key(['⌃', '⌥', 'N'], 'Control-Option-N'), stop: key(['⌃', '⌥', '.'], 'Control-Option-Period') };
const FRESH = { name: 'Sam', keys: KEYS, permissions: { accessibility: false, microphone: false, screenRecording: false }, asked: {},
  claude: 'signed-out', stt: false, voice: 'mac', busy: null };
const READY = { name: 'Sam', keys: KEYS, permissions: { accessibility: true, microphone: true, screenRecording: true }, asked: {},
  claude: 'ok', stt: true, voice: 'kokoro', busy: null };
const WALL = dark => `<body style="margin:0;background:${dark ? 'linear-gradient(160deg,#1b2a4a,#3a2a5c)' : 'linear-gradient(160deg,#9fd0ff,#ffd7c2)'}">`;

(async () => {
  const browser = await chromium.launch();
  const tray = fs.readFileSync(path.join(WEB, 'tray.html'), 'utf8');
  const welcome = fs.readFileSync(path.join(WEB, 'welcome.html'), 'utf8');

  // ------------------------------------------------------------------ the Needs-you tray
  console.log('Pages: the Needs-you tray');
  let page = await browser.newPage({ viewport: { width: 452, height: 760 } });
  await page.setContent(fill(tray, { count: 4, items: ITEMS, dark: true, maxh: 700 }));
  check('four things waiting: four rows, the count beside the title', await page.locator('.item').count() === 4
    && (await page.locator('#head').textContent()) === 'Needs You' && (await page.locator('#count').textContent()) === '4');
  check('two sections: what waits on you, then updates, each with its count', (await page.locator('.sh').allTextContents()).join('|') === 'Waiting on you2|Updates2');
  check('each row says where it is from in plain words (no "routine:", no repo#number glued to the title)', (await page.locator('.meta').allTextContents()).join('|')
    === 'Renewals routine · 3 seats, 1,200 a year|billing-api|Job failed|acme-site #41 · Checks passing', (await page.locator('.meta').allTextContents()).join('|'));
  check('...and the title is the question or the pull request itself', (await page.locator('.title').allTextContents()).join('|')
    === 'Send the quote to Acme?|Billing agent needs you|Reconcile the November payouts|Fix the VAT total on invoices');
  check('an approval\'s draft reads as a quotation, the greeting set apart', (await page.locator('.detail.quote b').textContent()) === 'Hi Dana,');
  check('no emoji anywhere on it', plainMac(await page.locator('#panel').innerText()));
  let msgs = await sent(page);
  check('it tells Hammerspoon how tall it is', msgs.some(m => m.height > 200));
  check('the first row is chosen to begin with, and only the chosen row has a filled button', (await page.locator('.item.sel').count()) === 1
    && (await page.locator('.item').nth(0).getAttribute('class')).includes('sel') && (await page.locator('button.primary').count()) === 1
    && (await page.locator('.item.sel button.primary').textContent()) === 'Approve');
  await forget(page); await page.keyboard.press('Enter');
  check('Return opens the chosen row and never answers it: an approval has nothing to open, so a stray Return sends nothing', (await sent(page)).filter(m => m.act).length === 0);
  await page.locator('.item').nth(1).hover(); await page.keyboard.press('Enter');
  check('...and pointing at a row is not choosing it', (await sent(page)).filter(m => m.act).length === 0);
  await page.keyboard.press('ArrowDown'); await page.keyboard.press('ArrowUp');
  check('the arrow keys choose a row, and the footer names what Return will do',
    (await page.locator('.item.sel').count()) === 1 && (await page.locator('.item.sel .title').textContent()).startsWith('Send the quote')
    && (await page.locator('#foot-do').textContent()) === 'Approve');
  await page.evaluate(d => update(d), { count: 3, items: ITEMS.slice(0, 3), dark: true });
  check('the list changing under you keeps your place', (await page.locator('.item.sel .title').textContent()).startsWith('Send the quote'));
  check('the footer: ⌘↩ and the name of the chosen row\'s main button', (await page.locator('#foot-go').isVisible()) && !(await page.locator('#foot-open').isVisible()));
  await forget(page); await page.keyboard.press('Meta+Enter');
  msgs = (await sent(page)).filter(m => m.act);
  check('⌘Return does the chosen row\'s main button', msgs.length === 1 && msgs[0].act === 'need:1' && msgs[0].key === 'approve' && msgs[0].hide === false, JSON.stringify(msgs));
  await page.keyboard.press('Meta+Enter');
  check('...once: a second ⌘Return while it is being done sends nothing more', (await sent(page)).filter(m => m.act).length === 1);
  await page.evaluate(d => update(d), { count: 4, items: ITEMS, dark: true, maxh: 700 });
  await page.keyboard.press('ArrowDown');
  await forget(page); await page.keyboard.press('Enter');
  msgs = (await sent(page)).filter(m => m.act);
  check('Return on a session opens it (and closes the tray)', msgs.length === 1 && msgs[0].act === 'session:abc' && msgs[0].key === 'open' && msgs[0].hide === true, JSON.stringify(msgs));
  await page.evaluate(d => update(d), { count: 4, items: ITEMS, dark: true, maxh: 700 });
  await forget(page); await page.getByRole('button', { name: 'Open session' }).click();
  msgs = (await sent(page)).filter(m => m.act);
  check('a button that opens something also closes the tray', msgs.length === 1 && msgs[0].act === 'session:abc' && msgs[0].key === 'open' && msgs[0].hide === true, JSON.stringify(msgs));
  await forget(page); await page.keyboard.press('Escape');
  check('esc closes it', (await sent(page)).some(m => m.close));
  await forget(page); await page.mouse.click(4, 300);
  check('so does a click in the clear margin beside the panel', (await sent(page)).some(m => m.close));
  const darkBg = await page.evaluate(() => getComputedStyle(document.getElementById('panel')).backgroundColor);
  await page.evaluate(d => update(d), { count: 4, items: ITEMS, dark: false });
  const lightBg = await page.evaluate(() => getComputedStyle(document.getElementById('panel')).backgroundColor);
  check('it is light on a light Mac and dark on a dark one', darkBg !== lightBg && /rgba?\(2\d\d/.test(lightBg) && /rgba?\(\d\d,/.test(darkBg), darkBg + ' / ' + lightBg);
  await page.evaluate(d => update(d), { count: 0, items: [] });
  check('nothing waiting: it says so, and when it last looked', (await page.locator('.empty').count()) === 1 && (await page.locator('.empty b').textContent()) === 'Nothing needs you'
    && /Checked \d\d:\d\d\.$/.test(await page.locator('.empty span').textContent())
    && !(await page.locator('#count').isVisible()) && !(await page.locator('#foot-choose').isVisible()) && (await page.locator('#foot').isVisible()));
  // longer than the room: a fade over the next row and "N more"
  await page.evaluate(d => update(d), { count: 8, items: ITEMS.concat(ITEMS.map(i => Object.assign({}, i, { id: i.id + 'b' }))), dark: false, maxh: 380 });
  check('longer than the screen: the list fades out and says how many more', (await page.locator('#wrap').getAttribute('class') || '').includes('cut')
    && /^\d+ more$/.test(await page.locator('#morechip').textContent()) && (await page.locator('#morechip').isVisible()));
  // the fade (36) lies over the next row only: every row above it is whole, buttons and all, and the next row starts
  // exactly where the fade starts; scrolling stops the same way (scroll snap), and the chip counts the rows under it
  const cutAt = () => page.evaluate(() => {
    const list = document.getElementById('list'), b = list.getBoundingClientRect().bottom, edge = b - 36;
    const r = Array.from(document.querySelectorAll('.item')).map(x => x.getBoundingClientRect());
    const whole = r.filter(x => x.top < edge - 1), next = r.find(x => x.top >= edge - 1);
    return { whole: whole.length, overlap: Math.max(0, ...whole.map(x => x.bottom - edge)), next: next ? next.top - edge : null,
      hidden: r.length - whole.length, chip: document.getElementById('morechip').hidden ? '' : document.getElementById('morechip').textContent,
      fade: document.getElementById('fade').getBoundingClientRect().height };
  });
  let cut = await cutAt();
  check('...the fade covers only the next row: no whole row\'s buttons under it, and the next row starts where it starts',
    cut.whole >= 1 && cut.overlap <= 1 && cut.next !== null && Math.abs(cut.next) <= 1 && cut.fade === 36, JSON.stringify(cut));
  check('..."N more" counts the rows from the faded one on', cut.chip === cut.hidden + ' more', JSON.stringify(cut));
  // the chip never sits on the peeking row's text: that row's age moves to the left of the chip and its title fades out
  // before the age (a mask), and doing so changes no row's size or place
  const peekAt = () => page.evaluate(() => {
    const chip = document.getElementById('morechip'), c = chip.hidden ? null : chip.getBoundingClientRect();
    const peek = Array.from(document.querySelectorAll('.item.peek')).map(r => {
      const t = r.querySelector('.top').getBoundingClientRect(), title = r.querySelector('.title'), age = r.querySelector('.age');
      const tr = title.getBoundingClientRect(), ar = age ? age.getBoundingClientRect() : null;
      const cs = getComputedStyle(title), mask = cs.webkitMaskImage || cs.maskImage || '';
      const shown = tr.right - parseFloat(getComputedStyle(r).getPropertyValue('--peek'));   // where the title's ink ends
      return { level: !!c && t.top < c.bottom && t.bottom > c.top, masked: /gradient/.test(mask), toLeft: /to left/.test(mask), topH: t.height,
        id: r.dataset.id, line: { top: t.top, right: tr.right }, shown, title: title.textContent,
        age: ar ? { left: ar.left, right: ar.right, text: age.textContent } : null };
    });
    const boxes = () => Array.from(document.querySelectorAll('.item, .item .title, .item .meta')).map(e => { const b = e.getBoundingClientRect(); return [b.top, b.height, b.width].join(','); }).join(';');
    const was = boxes(), marked = Array.from(document.querySelectorAll('.item.peek'));
    marked.forEach(r => r.classList.remove('peek')); const bare = boxes(); marked.forEach(r => r.classList.add('peek'));
    const level = !c ? 0 : Array.from(document.querySelectorAll('.item .top')).filter(t => { const b = t.getBoundingClientRect(); return b.top < c.bottom && b.bottom > c.top; }).length;
    return { chip: c ? { left: c.left, right: c.right, top: c.top, bottom: c.bottom } : null, peek, level, still: was === bare };
  });
  const clear = p => p.chip && p.peek.length >= 1 && p.peek.length === p.level && p.peek.every(x => x.level && x.masked && x.toLeft && x.shown <= p.chip.left - 8 + .5
    && (!x.age || (x.age.right <= p.chip.left - 7.5 && x.shown <= x.age.left - 7.5))) && p.still;
  let pk = await peekAt();
  check('...and the chip leaves the peeking row\'s title and age readable: the age moves left of the chip, the title fades out before the age',
    clear(pk), JSON.stringify(pk));
  // a long title on the row that peeks (the same row, in the same section: rows above it keep their height, so it still
  // starts at the fade), wrapping onto a second line, as on a short screen
  const LONG = 'Billing agent on the spring pricing page and the November invoices needs you', peeker = pk.peek.length ? pk.peek[0].id : '';
  const LONGT = ITEMS.concat(ITEMS.map(i => Object.assign({}, i, { id: i.id + 'b' }))).map(i => i.id === peeker ? Object.assign({}, i, { title: LONG }) : i);
  await page.evaluate(d => update(d), { count: 8, items: LONGT, dark: true, maxh: 380 });
  pk = await peekAt();
  check('...a long title too, light or dark, and no row moved for it', clear(pk) && pk.peek.length === 1 && pk.peek[0].title === LONG && pk.peek[0].topH > 18,
    JSON.stringify(pk));
  // ...and what the mask hides is really gone: between the title's visible end and the moved age, the picture is the
  // same as with no title at all, and differs from the title with its mask taken off
  const p0 = pk.peek[0], gap = p0 && p0.age ? { x: Math.ceil(p0.shown + 1), y: Math.floor(p0.line.top), width: Math.floor(p0.age.left - 1 - Math.ceil(p0.shown + 1)), height: 16 } : null;
  const shot = () => page.screenshot({ clip: gap });
  const restyle = (prop, v) => page.evaluate(([id, prop, v]) => { document.querySelector(`.item[data-id="${id}"] .title`).style.setProperty(prop, v); }, [p0.id, prop, v]);
  let hides = false;
  if (gap && gap.width >= 4){
    const asIs = await shot();
    await restyle('visibility', 'hidden'); const none = await shot(); await restyle('visibility', '');
    await restyle('-webkit-mask-image', 'none'); await restyle('mask-image', 'none'); const bare = await shot();
    await restyle('-webkit-mask-image', ''); await restyle('mask-image', '');
    hides = asIs.equals(none) && !asIs.equals(bare);
  }
  check('...its title fades out from the right: past its visible end no ink shows (it would without the mask)', hides, JSON.stringify(gap));
  // while you scroll (no snap, as mid-gesture) the age glides aside with the list rather than jumping: a pixel of
  // scroll never moves it more than a few pixels, and once the line is in the chip's band the room is whole
  const glide = await page.evaluate(id => {
    const list = document.getElementById('list'), r = id && document.querySelector(`.item[data-id="${id}"]`), keep = list.scrollTop;
    if (!r || !r.querySelector('.age')) return { worst: -1 };
    list.style.scrollSnapType = 'none';
    const at = y => { list.scrollTop = y; list.dispatchEvent(new Event('scroll')); return r.querySelector('.age').getBoundingClientRect().left; };
    let worst = 0, prev = at(Math.max(0, keep - 40));
    for (let y = Math.max(0, keep - 40) + 1; y <= keep + 40; y++){ const x = at(y); worst = Math.max(worst, Math.abs(x - prev)); prev = x; }
    at(keep); list.style.scrollSnapType = '';
    return { worst: Math.round(worst * 10) / 10, rest: getComputedStyle(r).getPropertyValue('--peek'), keep };
  }, p0 ? p0.id : '');
  check('...and while you scroll, the age glides aside with the list, it never jumps', glide.worst > 0 && glide.worst <= 8, JSON.stringify(glide));
  // ...anywhere in the list, a pixel at a time from the top to the end (both edges of the chip's band for every row,
  // and the chip going away when only one row is left in the fade): no row's age ever moves sideways more than a few px
  // Both ways, and at every step the chip shows at all (opacity 0.05 or more) nothing is under it, no age and no title
  // ink (past a peeking title's visible end its mask hides it), and it says a true "N more", N two or more
  const SWEEP = () => {
    const list = document.getElementById('list'), chip = document.getElementById('morechip'), keep = list.scrollTop;
    list.style.scrollSnapType = 'none';
    const ages = () => Array.from(document.querySelectorAll('.item .age')).map(a => a.getBoundingClientRect().left);
    const at = y => { list.scrollTop = y; list.dispatchEvent(new Event('scroll')); return ages(); };
    const meets = (a, c) => a.right > c.left + .5 && a.left < c.right - .5 && a.bottom > c.top + .5 && a.top < c.bottom - .5;
    const under = [], words = [], fading = new Set();
    const look = y => {
      const op = chip.hidden ? 0 : parseFloat(getComputedStyle(chip).opacity);
      if (op < .05) return;
      const c = chip.getBoundingClientRect(), bottom = list.getBoundingClientRect().bottom;
      // N: the rows from the faded one on; while the chip fades out with one row left, the two it said a moment before
      const hidden = Array.from(document.querySelectorAll('.item')).filter(r => r.getBoundingClientRect().top >= bottom - 37).length;
      const m = /^(\d+) more$/.exec(chip.textContent);
      if (!m || +m[1] < 2 || !(+m[1] === hidden || (hidden === 1 && +m[1] === 2))) words.push({ y, text: chip.textContent, op, hidden });
      if (op < 1) fading.add(y);
      for (const r of document.querySelectorAll('.item')){
        const age = r.querySelector('.age'), title = r.querySelector('.title'), a = age && age.getBoundingClientRect();
        if (a && a.top < bottom && meets(a, c)) under.push({ y, op, age: age.textContent, row: r.dataset.id });
        const ends = title.getBoundingClientRect().right - (parseFloat(getComputedStyle(r).getPropertyValue('--peek')) || 0);
        const rg = document.createRange(); rg.selectNodeContents(title);
        for (const x of rg.getClientRects()){
          const ink = { left: x.left, right: Math.min(x.right, ends), top: x.top, bottom: x.bottom };
          if (ink.top < bottom && meets(ink, c)){ under.push({ y, op, title: title.textContent.slice(0, 20), row: r.dataset.id }); break; }
        }
      }
    };
    const end = list.scrollHeight - list.clientHeight;
    let worst = 0, where = 0, peeked = 0, notched = 0, chipGone = false, prev = at(0), chipWas = !chip.hidden;
    look(0);
    for (const [from, to, step] of [[1, end, 1], [end - 1, 0, -1]]) for (let y = from; step > 0 ? y <= to : y >= to; y += step){
      const now = at(y);
      now.forEach((x, k) => { const d = Math.abs(x - prev[k]); if (d > worst){ worst = d; where = y; } });
      peeked = Math.max(peeked, document.querySelectorAll('.item.peek').length);
      notched = Math.max(notched, document.querySelectorAll('.notch').length);
      if (chipWas && chip.hidden && list.scrollHeight - list.scrollTop - list.clientHeight > 2) chipGone = true;
      chipWas = !chip.hidden; prev = now;
      look(y);
    }
    // and one jump straight into the fading chip, from the end and from the top (a flick moves more than a row a frame)
    for (const y of fading){ at(end); at(y); look(y); at(0); at(y); look(y); }
    at(keep); list.style.scrollSnapType = '';
    return { worst: Math.round(worst * 10) / 10, where, end, peeked, notched, chipGone, under: under.length, firstUnder: under.slice(0, 2), words: words.length, firstWords: words.slice(0, 3), fading: fading.size };
  };
  const sweep = await page.evaluate(SWEEP);
  check('...the whole list through, the chip going away included, no age ever jumps aside',
    sweep.end > 100 && sweep.peeked >= 1 && sweep.chipGone && sweep.worst > 0 && sweep.worst <= 8, JSON.stringify(sweep));
  check('...and while the chip shows at all, down and back up, no age and no title is ever under it', sweep.under === 0, JSON.stringify(sweep));
  check('...and it says a true count, two or more, as it fades too and after a jump', sweep.words === 0 && sweep.fading > 0, JSON.stringify(sweep));
  check('...and on a screen this size only a title ever fades out for the chip, never a summary, draft or command', sweep.notched === 0, JSON.stringify(sweep));
  pk = await peekAt();
  check('...and back at rest the room is whole again', clear(pk) && pk.peek[0].title === LONG, JSON.stringify(pk));
  await page.mouse.move(226, 200); await page.mouse.wheel(0, 170); await page.waitForTimeout(700);
  cut = await cutAt();
  const scrolled = await page.evaluate(() => document.getElementById('list').scrollTop);
  check('...and after scrolling, a row\'s bottom stops just above the fade (scroll snap), never under it',
    scrolled > 0 && cut.overlap <= 1 && (cut.next === null || Math.abs(cut.next) <= 1), JSON.stringify(cut) + ' scrollTop ' + scrolled);
  pk = await peekAt();
  check('...where the row that peeks now gets the same room beside the chip, and no other row keeps it',
    !pk.chip ? pk.peek.length === 0 : clear(pk), JSON.stringify(pk));
  await page.evaluate(d => update(d), { count: 8, items: ITEMS.concat(ITEMS.map(i => Object.assign({}, i, { id: i.id + 'b' }))), dark: false, maxh: 2000 });
  check('...and with room for everything there is no fade and no chip', !(await page.locator('#wrap').getAttribute('class') || '').includes('cut')
    && !(await page.locator('#morechip').isVisible()) && (await page.locator('.item.peek').count()) === 0);
  // a short screen (a 13-inch Mac with Larger Text) and rows taller than the space above the fade (long questions, a
  // draft): wherever the list can come to rest, by scroll snap, the wheel or the arrow keys, no row's buttons lie in the
  // fade; they are clear of it, or the row is cut off above them
  const PERMLONG = cmd => ({ id: 'permission:9-1', kind: 'permission', title: 'Release agent wants to use Bash', detail: cmd, source: 'acme-site', age: 'now',
    actions: [{ key: 'allow', label: 'Allow Once', primary: true }, { key: 'deny', label: 'Deny', danger: true }, { key: 'open', label: 'Open Session', hide: true }] });
  const ASK = 'Which plan should the new pricing page lead with for the spring launch next month, Team or Pro, and should the yearly price show first?';
  const TALL = Array.from({ length: 12 }, (_, k) => Object.assign({}, ITEMS[[1, 0, 2, 3][k % 4]], { id: ITEMS[[1, 0, 2, 3][k % 4]].id + '#' + k }, k % 4 === 1
    ? { title: 'Send the renewal quote to Acme for the spring launch, the November invoices and the two new seats on the Team plan (3 seats, 1,200 a year)?',
      detail: 'Hi Dana,\nHere is the quote we discussed: 3 seats on the Team plan, billed yearly. It is valid until the end of the month.' }
    : k % 4 === 2 ? { title: ASK } : {}));
  const inFade = () => page.evaluate(() => {
    const list = document.getElementById('list'), b = list.getBoundingClientRect().bottom, edge = b - 36;
    if (!document.getElementById('wrap').classList.contains('cut')) return [];
    return Array.from(document.querySelectorAll('.item')).filter(r => Array.from(r.querySelectorAll('.actions button')).some(x => {
      const q = x.getBoundingClientRect(); return q.bottom > edge + 1 && q.top < b - .5; })).map(r => r.dataset.id + '@' + list.scrollTop);
  });
  const restsOf = maxh => page.evaluate(async maxh => {
    update(Object.assign({}, DATA, { maxh, dark: false })); await new Promise(r => requestAnimationFrame(r)); await new Promise(r => requestAnimationFrame(r));
    const list = document.getElementById('list'), b = () => list.getBoundingClientRect().bottom, seen = new Set(), bad = [];
    const look = how => { if (!document.getElementById('wrap').classList.contains('cut')) return;
      document.querySelectorAll('.item').forEach(r => r.querySelectorAll('.actions button').forEach(x => { const q = x.getBoundingClientRect();
        if (q.bottom > b() - 36 + 1 && q.top < b() - .5) bad.push(how + ' ' + r.dataset.id + '@' + list.scrollTop); })); };
    for (let y = 0; y <= list.scrollHeight; y++){ list.scrollTop = y; seen.add(list.scrollTop); }   // the snap moves each to a rest
    for (const y of seen){ list.scrollTop = y; list.dispatchEvent(new Event('scroll')); look('rest'); }
    const n = document.querySelectorAll('.item').length; list.scrollTop = 0;
    for (let k = 1; k < n; k++){ select(k, true); look('down'); }
    for (let k = n - 2; k >= 0; k--){ select(k, true); look('up'); }
    return { maxh, list: list.clientHeight, rests: seen.size, bad: [...new Set(bad)].slice(0, 4) };
  }, maxh);
  await page.evaluate(d => update(d), { count: 12, items: TALL, dark: false, maxh: 450 });
  const shorts = [];
  for (const maxh of [360, 400, 450, 520]) shorts.push(await restsOf(maxh));
  check('a short screen with rows taller than the room above the fade: no rest (scroll snap, arrow keys) leaves a row\'s buttons in the fade',
    shorts.every(r => r.bad.length === 0 && r.rests > 4), JSON.stringify(shorts));
  // until the list has not moved for 300 ms (no snap or settle still gliding), at most 3 s
  const still = () => page.evaluate(() => new Promise(done => {
    const list = document.getElementById('list'), t0 = performance.now(); let y = list.scrollTop, since = t0;
    const tick = () => { const now = performance.now();
      if (list.scrollTop !== y){ y = list.scrollTop; since = now; }
      if (now - since >= 300 || now - t0 > 3000) done(); else requestAnimationFrame(tick); };
    requestAnimationFrame(tick); }));
  const wheelRests = async (maxh, steps, delta, settle) => {
    await page.evaluate(d => update(d), { count: 12, items: TALL, dark: false, maxh });
    await page.evaluate(() => { document.getElementById('list').scrollTop = 0; });
    await page.waitForTimeout(100); await page.mouse.move(226, 150);
    const bad = [];
    for (let i = 0; i < steps; i++){ await page.mouse.wheel(0, delta); await page.waitForTimeout(settle); bad.push(...await inFade()); }
    await still();
    return { maxh, bad, y: await page.evaluate(() => document.getElementById('list').scrollTop) };
  };
  const wheeled = [await wheelRests(450, 8, 100, 500), await wheelRests(400, 6, 150, 500)];
  check('...nor does the wheel', wheeled.every(w => w.bad.length === 0 && w.y > 300), JSON.stringify(wheeled));
  // a screen too small even for the tallest row and the fade: once scrolling stops, the list glides to a rest that keeps
  // the buttons clear
  const tiny = await wheelRests(300, 6, 100, 1000);
  check('...and on a screen too small for the tallest row, the list settles where no buttons are in the fade', tiny.bad.length === 0 && tiny.y > 300, JSON.stringify(tiny));
  // at a normal height none of this changes anything: the list still ends 36 pt into the first row that doesn't fit
  await page.evaluate(d => update(d), { count: 12, items: TALL, dark: false, maxh: 760 });
  await page.evaluate(() => { const l = document.getElementById('list'); l.scrollTo({ top: 0, behavior: 'instant' }); l.dispatchEvent(new Event('scroll')); });
  await still();
  cut = await cutAt();
  check('...while on a normal screen the list still ends 36 pt into the next row', cut.whole >= 1 && cut.overlap <= 1 && cut.next !== null && Math.abs(cut.next) <= 1, JSON.stringify(cut));
  // where such a list ends inside a tall row (a long command, a long question), "N more" sits on no text of that row:
  // in the first view and at every rest, no title ink past its fade, no age, no summary, draft or command line past
  // its own fade (a line level with the chip fades out before it), no button; and no title fades for a chip lines away
  const CMD = 'git fetch origin && git rebase origin/main && npm ci && npm run build -- --mode production && npm run test -- --coverage && ./scripts/deploy.sh --env staging --confirm';
  const RSYNC = 'rsync -av --delete --exclude node_modules --exclude .git ./build/ deploy@example.com:/srv/acme-site/releases/2026-12-02/ && ssh deploy@example.com "cd /srv/acme-site && ./bin/switch-release 2026-12-02 && ./bin/smoke-test --all --verbose"';
  const QUESTION = { id: 'decision:7', kind: 'decision', title: 'Which plan should the new pricing page lead with? Team or Pro, for the spring launch next month and after?',
    detail: 'Team converts better in the last 30 days, but Pro brings in more per customer.', source: 'Growth agent', age: '9m',
    actions: [{ key: 'team', label: 'Team', primary: true }, { key: 'pro', label: 'Pro' }, { key: 'session', label: 'Open Session', hide: true }, { key: 'dismiss', label: 'Dismiss' }] };
  const DEEP = { zig: Array.from({ length: 8 }, (_, k) => Object.assign({}, [ITEMS[1], PERMLONG(CMD), QUESTION, ITEMS[0]][k % 4], { id: 'z' + k })),
    ask: Array.from({ length: 4 }, (_, k) => Object.assign({}, [ITEMS[1], QUESTION, PERMLONG(RSYNC), QUESTION][k], { id: 'q' + k })) };
  const onText = maxh => page.evaluate(async maxh => {
    update(Object.assign({}, DATA, { maxh, dark: false })); await new Promise(r => requestAnimationFrame(r)); await new Promise(r => requestAnimationFrame(r));
    const list = document.getElementById('list'), chip = document.getElementById('morechip'), hits = [];
    const meets = (a, c) => a.right > c.left + .5 && a.left < c.right - .5 && a.bottom > c.top + .5 && a.top < c.bottom - .5;
    const ink = (e, clip) => { const b = e.getBoundingClientRect(), rg = document.createRange(); rg.selectNodeContents(e);
      return Array.from(rg.getClientRects()).filter(x => x.top < b.bottom - 1).map(x => ({ left: x.left, right: Math.min(x.right, clip(x)), top: x.top, bottom: x.bottom })).filter(x => x.right > x.left); };
    const look = how => {
      const op = chip.hidden ? 0 : parseFloat(getComputedStyle(chip).opacity); if (op < .05) return;
      const c = chip.getBoundingClientRect(), bottom = list.getBoundingClientRect().bottom;
      for (const r of document.querySelectorAll('.item')){
        const title = r.querySelector('.title'), top = r.querySelector('.top').getBoundingClientRect(), age = r.querySelector('.age');
        const peek = r.classList.contains('peek') ? parseFloat(getComputedStyle(r).getPropertyValue('--peek')) || 0 : 0, tr = title.getBoundingClientRect();
        if (ink(title, () => tr.right - peek).some(x => x.top < bottom && meets(x, c))) hits.push(how + ' title ' + r.dataset.id);
        if (age && meets(age.getBoundingClientRect(), c)) hits.push(how + ' age ' + r.dataset.id);
        if (r.classList.contains('peek') && !(top.top < c.bottom && top.bottom > c.top) && !ink(title, () => 1e9).some(x => x.top < c.bottom + 12 && x.bottom > c.top - 12 && x.top < Math.min(...ink(title, () => 1e9).map(q => q.top)) + 1))
          hits.push(how + ' title fades for a chip lines away ' + r.dataset.id);
        for (const e of r.querySelectorAll('.meta, .detail')){
          const b = e.getBoundingClientRect(), cs = getComputedStyle(e), notch = e.classList.contains('notch');
          const cut = notch ? parseFloat(cs.getPropertyValue('--cut')) || 0 : 0, lo = b.top + (parseFloat(cs.getPropertyValue('--lo')) || 0), hi = b.top + (parseFloat(cs.getPropertyValue('--hi')) || 0);
          if (ink(e, x => notch && x.top >= lo - .5 && x.bottom <= hi + .5 ? b.right - cut : 1e9).some(x => x.top < bottom && meets(x, c))) hits.push(how + ' ' + e.className + ' ' + r.dataset.id);
        }
        if (Array.from(r.querySelectorAll('.actions button')).some(x => meets(x.getBoundingClientRect(), c))) hits.push(how + ' button ' + r.dataset.id);
      }
    };
    list.scrollTop = 0; list.dispatchEvent(new Event('scroll')); look('first');
    const seen = new Set(); for (let y = 0; y <= list.scrollHeight; y++){ list.scrollTop = y; seen.add(list.scrollTop); }
    for (const y of seen){ list.scrollTop = y; list.dispatchEvent(new Event('scroll')); look('rest@' + y); }
    list.scrollTop = 0; list.dispatchEvent(new Event('scroll'));
    return { maxh, rests: seen.size, deep: list.style.maxHeight, hits: hits.slice(0, 4), n: hits.length };
  }, maxh);
  const deep = [];
  for (const [name, items] of Object.entries(DEEP)){
    await page.evaluate(d => update(d), { count: items.length, items, dark: false, maxh: 400 });
    for (const maxh of [360, 400, 450]) deep.push(Object.assign({ name }, await onText(maxh)));
  }
  check('...and where it ends inside a tall row, "N more" sits on none of that row\'s text, first view and every rest', deep.every(d => d.n === 0 && d.rests > 3), JSON.stringify(deep));
  // a failed job in one line: "Job failed · <reason>", no paragraph repeating it; its buttons stay
  const FAILED = [{ id: 'job:1131', kind: 'failed', title: 'Reconcile the November payouts', detail: 'That job hit a snag: the bank export was empty. The report has the details.',
    source: 'voice', age: '14m', actions: [{ key: 'read', label: 'Read Report', primary: true, hide: true }, { key: 'retry', label: 'Try Again' }, { key: 'dismiss', label: 'Dismiss' }] },
    { id: 'pr:https://github.example/x/2', kind: 'pr', title: 'Move the footer links into one list', detail: 'acme-site #42 · checks: failing', repo: 'acme-site', number: 42, checks: 'failing',
      source: 'acme-site', age: '3h', section: 'update', actions: [{ key: 'open', label: 'Open on GitHub', primary: true, hide: true }, { key: 'dismiss', label: 'Dismiss' }] }];
  await page.evaluate(d => update(d), { count: 2, items: FAILED, dark: false, maxh: 700 });
  check('a failed job says why in its one line, "Job failed · the bank export was empty", with no paragraph under it',
    (await page.locator('.item').nth(0).locator('.meta').textContent()) === 'Job failed · the bank export was empty' && (await page.locator('.item').nth(0).locator('.detail').count()) === 0,
    await page.locator('.item').nth(0).locator('.meta').textContent());
  check('...and keeps Read Report, Try Again and Dismiss', (await page.locator('.item').nth(0).locator('button').allTextContents()).join('|') === 'Read Report|Try Again|Dismiss');
  check('a pull request from today\'s jarvis-needs: its line from the fields, the plain-list detail not shown again',
    (await page.locator('.item').nth(1).locator('.meta').textContent()) === 'acme-site #42 · Checks failing' && (await page.locator('.item').nth(1).locator('.detail').count()) === 0,
    await page.locator('.item').nth(1).locator('.meta').textContent());
  // the ⋯ menu: Dismiss All Updates dismisses the updates only; Open Jarvis Chat
  await page.evaluate(d => update(d), { count: 4, items: ITEMS, dark: false, maxh: 700 });
  await forget(page); await page.locator('#more').click(); await page.locator('#m-dismiss').click();
  msgs = (await sent(page)).filter(m => m.act);
  check('⋯ › Dismiss All Updates dismisses each update, and nothing that waits on you', msgs.map(m => m.act + ':' + m.key).join('|') === 'job:1130:dismiss|pr:https://github.example/x/1:dismiss', JSON.stringify(msgs));
  await forget(page); await page.locator('#more').click(); await page.locator('#m-chat').click();
  check('⋯ › Open Jarvis Chat', (await sent(page)).some(m => m.chat));
  await page.evaluate(d => update(d), { count: 4, items: ITEMS, dark: false, maxh: 700, accent: '#ffc600' });
  check('it takes the system accent colour, with dark text on yellow', (await page.evaluate(() => getComputedStyle(document.querySelector('button.primary')).backgroundColor)) === 'rgb(255, 198, 0)'
    && (await page.evaluate(() => getComputedStyle(document.querySelector('button.primary')).color)) === 'rgb(29, 29, 31)');
  await page.close();

  // ------------------------------------------------------------------ the tray: permissions and stopped jobs
  console.log('Pages: the tray: a permission request, a stopped job');
  const PERM = [
    { id: 'permission:1-2', kind: 'permission', title: 'Billing agent wants to use Bash', detail: 'npm test -- --run invoices', source: 'billing-api', age: 'now',
      actions: [{ key: 'allow', label: 'Allow Once', primary: true }, { key: 'deny', label: 'Deny', danger: true }, { key: 'open', label: 'Open Session', hide: true }] },
    { id: 'job:1201', kind: 'failed', status: 'stopped', title: 'Research standing desks', detail: 'Stopped by hand.', source: 'voice', age: '3m',
      actions: [{ key: 'retry', label: 'Try Again', primary: true }, { key: 'dismiss', label: 'Dismiss' }] },
  ];
  page = await browser.newPage({ viewport: { width: 452, height: 760 } });
  await page.setContent(fill(tray, { count: 2, items: PERM, dark: false, maxh: 700 }));
  check('a permission says where it is from, and a stopped job says stopped, not failed', (await page.locator('.meta').allTextContents()).join('|')
    === 'billing-api|Job stopped', (await page.locator('.meta').allTextContents()).join('|'));
  check('the permission shows exactly what will run, in a fixed-width box', (await page.locator('.detail.cmd').textContent()) === 'npm test -- --run invoices'
    && /mono|Menlo/i.test(await page.evaluate(() => getComputedStyle(document.querySelector('.detail.cmd')).fontFamily)));
  check('its buttons: Allow Once, Deny, Open Session', (await page.locator('.item').nth(0).locator('button').allTextContents()).join('|') === 'Allow Once|Deny|Open Session');
  check('it has a picture of its own, on the warning colour', (await page.locator('.item').nth(0).locator('.ic.warn svg path').count()) >= 1);
  check('its main button is the only filled one, Deny reads in red and Open Session is quiet', (await page.locator('button.primary').allTextContents()).join() === 'Allow Once'
    && (await page.locator('.item').nth(0).locator('button.danger').textContent()) === 'Deny' && (await page.locator('.item').nth(0).locator('button.quiet').textContent()) === 'Open Session');
  check('no emoji on it', plainMac(await page.locator('#panel').innerText()));
  await forget(page); await page.keyboard.press('Enter');
  msgs = (await sent(page)).filter(m => m.act);
  check('a stray Return allows nothing: it opens the session that asks', msgs.length === 1 && msgs[0].key === 'open', JSON.stringify(msgs));
  await page.evaluate(d => update(d), { count: 2, items: PERM, dark: false, maxh: 700 });
  await forget(page); await page.getByRole('button', { name: 'Deny' }).click();
  msgs = (await sent(page)).filter(m => m.act);
  check('Deny answers it and keeps the tray open', msgs.length === 1 && msgs[0].act === 'permission:1-2' && msgs[0].key === 'deny' && msgs[0].hide === false, JSON.stringify(msgs));
  const lightIc = await page.evaluate(() => getComputedStyle(document.querySelector('.item .ic.warn')).color);
  const lightCmd = await page.evaluate(() => getComputedStyle(document.querySelector('.detail.cmd')).color);
  await page.evaluate(d => update(d), { count: 2, items: PERM, dark: true });
  const darkIc = await page.evaluate(() => getComputedStyle(document.querySelector('.item .ic.warn')).color);
  const darkCmd = await page.evaluate(() => getComputedStyle(document.querySelector('.detail.cmd')).color);
  check('light and dark: the picture and the command follow the Mac', lightIc !== darkIc && lightCmd !== darkCmd, `${lightIc} ${darkIc} ${lightCmd} ${darkCmd}`);
  await page.close();

  // ------------------------------------------------------------------ the set-up window
  console.log('Pages: the set-up window');
  page = await browser.newPage({ viewport: { width: 640, height: 700 } });
  await page.setContent(fill(welcome, Object.assign({ dark: false }, FRESH)));
  check('it greets you by name and says what is left to do', (await page.locator('#title').textContent()) === 'Welcome to Jarvis, Sam'
    && (await page.locator('#lede').textContent()).startsWith('Allow three things'));
  check('one blue button at a time: the next thing to allow', (await page.locator('button.primary').count()) === 1
    && (await page.locator('#p-accessibility button').getAttribute('class')).includes('primary'));
  check('three steps, the first open: Step 1 of 3, and Continue waits as a plain button', (await page.locator('#stepword').textContent()) === 'Step 1 of 3'
    && (await page.locator('.step.open').count()) === 1 && (await page.locator('#step1').getAttribute('class')).includes('open')
    && (await page.locator('#done').textContent()) === 'Continue' && !(await page.locator('#done').getAttribute('class') || '').includes('primary'));
  check('the later steps are one line each', (await page.locator('#sum2').textContent()) === 'Sign in to Claude · speech to text and voice to download'
    && (await page.locator('#k-sum').getAttribute('aria-label')) === 'Hold Control-Option-V');
  await forget(page); await page.locator('#p-accessibility button').click();
  check('Allow… asks Hammerspoon for that permission', JSON.stringify((await sent(page)).filter(m => m.ask)) === '[{"ask":"accessibility"}]');
  await forget(page); await page.keyboard.press('Enter');
  check('Return does the blue button', JSON.stringify((await sent(page)).filter(m => m.ask || m.done)) === '[{"ask":"accessibility"}]');
  check('the keys are shown as key caps, with a name a screen reader can say', (await page.locator('#k-talk kbd').allTextContents()).join('') === '⌃⌥V'
    && (await page.locator('#k-talk').getAttribute('aria-label')) === 'Control-Option-V' && (await page.locator('#k-stop').getAttribute('aria-label')) === 'Control-Option-Period');
  // a 13-inch laptop has room for about 700 points of page: the window scrolls there, with its last row kept in view
  await page.setViewportSize({ width: 640, height: 420 });
  check('on a small screen Continue stays in view (the footer sticks to the bottom of the window)',
    await page.evaluate(() => document.getElementById('done').getBoundingClientRect().bottom <= window.innerHeight));
  await page.setViewportSize({ width: 640, height: 700 });
  await forget(page);
  await page.evaluate(() => new Promise(done => { update(STATE); requestAnimationFrame(() => requestAnimationFrame(done)); }));
  const heights = (await sent(page)).filter(m => m.height).map(m => m.height);
  const content = await page.evaluate(() => document.querySelector('main').offsetHeight);
  check('it tells Hammerspoon the height of its content, not of the window (so the window can shrink as well as grow)',
    heights.length >= 1 && heights[heights.length - 1] === content && content > 400 && content + 28 <= 700, JSON.stringify(heights) + ' / ' + content);
  await page.evaluate(s => update(s), Object.assign({}, FRESH, { permissions: { accessibility: true, microphone: false, screenRecording: false }, asked: { microphone: true }, busy: 'setup-voice', keys: Object.assign({}, KEYS, { prompt: null }) }));
  check('a tick appears the moment something is allowed, and the blue button moves on', (await page.locator('#p-accessibility .tick').isVisible())
    && !(await page.locator('#p-accessibility button').isVisible()) && (await page.locator('#p-microphone button').getAttribute('class')).includes('primary')
    && (await page.locator('#lede').textContent()) === 'Two more things to allow, then try it.');
  check('once macOS has been asked, the button opens System Settings instead', (await page.locator('#p-microphone button').textContent()) === 'Open System Settings'
    && (await page.locator('#p-screenRecording button').textContent()) === 'Allow…');
  check('a download in progress says so and can\'t be started twice', (await page.locator('#s-voice button').textContent()) === 'Downloading…'
    && (await page.locator('#s-voice').getAttribute('class')).includes('busy'));
  check('a key that isn\'t set says so, and where the reason is', (await page.locator('#k-prompt').textContent()) === 'No key yet. Jarvis menu › Settings shows why.');
  check('while one download runs the other waits, and says why', (await page.locator('#s-stt').getAttribute('class')).includes('busy')
    && (await page.locator('#s-stt button').getAttribute('title')) === 'When the other download has finished' && (await page.locator('#s-voice button').getAttribute('title')) === '');
  await page.evaluate(s => update(s), Object.assign({}, FRESH, { claude: 'missing' }));
  check('without Claude Code the button installs it', (await page.locator('#s-claude button').textContent()) === 'Install…');
  await page.locator('#step2 .sh').click();
  check('a step can be opened by its heading', (await page.locator('#step2').getAttribute('class')).includes('open') && (await page.locator('#stepword').textContent()) === 'Step 2 of 3');
  await forget(page); await page.locator('#s-stt button').click();
  await page.locator('#done').click();
  check('Continue opens the next step', (await page.locator('#step3').getAttribute('class')).includes('open') && (await page.locator('#done').textContent()) === 'Done');
  await page.locator('button[data-try=tray]').click(); await page.locator('button[data-open=guide]').click();
  check('the guide button names what it opens', (await page.locator('button[data-open=guide]').textContent()) === 'What to Say First');
  check('Download, Open and What to Say First each tell Hammerspoon what to do',
    JSON.stringify((await sent(page)).filter(m => !m.height)) === '[{"run":"setup-stt"},{"try":"tray"},{"open":"guide"}]', JSON.stringify(await sent(page)));
  // macOS has allowed everything, but Jarvis can't think or hear yet: that is not "ready"
  await page.evaluate(s => update(s), Object.assign({}, READY, { claude: 'signed-out', stt: false, voice: 'mac' }));
  check('allowed by macOS but not signed in to Claude: Nearly there, and what is still to do', (await page.locator('#title').textContent()) === 'Nearly there, Sam'
    && (await page.locator('#lede').textContent()) === 'macOS has allowed everything. Still to do: sign in to Claude and download speech to text.');
  check('...the blue button is Sign In, not Done', (await page.locator('button.primary').count()) === 1
    && (await page.locator('#s-claude button').getAttribute('class')).includes('primary') && !(await page.locator('#done').getAttribute('class') || '').includes('primary'));
  await page.evaluate(s => update(s), Object.assign({}, READY, { stt: false, voice: 'mac' }));
  await forget(page); await page.keyboard.press('Enter');
  check('signed in, no speech model yet: the blue button (and Return) is its Download', (await page.locator('#s-stt button').getAttribute('class')).includes('primary')
    && JSON.stringify((await sent(page)).filter(m => !m.height)) === '[{"run":"setup-stt"}]', JSON.stringify(await sent(page)));
  await page.evaluate(s => update(s), Object.assign({ dark: true }, READY));
  check('everything allowed: it says Jarvis is ready, and Done is the blue button', (await page.locator('#title').textContent()) === 'Jarvis is ready, Sam'
    && (await page.locator('button.primary').count()) === 1 && (await page.locator('#done').getAttribute('class')).includes('primary')
    && (await page.locator('.row.ok').count()) === 6 && (await page.locator('#step3').getAttribute('class')).includes('open')
    && (await page.locator('.step.done').count()) === 2);
  await forget(page); await page.keyboard.press('Enter');
  check('...and Return is Done', (await sent(page)).some(m => m.done));
  check('it follows the Mac into dark mode', (await page.evaluate(() => getComputedStyle(document.body).backgroundColor)) === 'rgb(35, 35, 37)');
  await forget(page); await page.locator('#skip').click();
  check('Skip for Now closes the window', (await sent(page)).some(m => m.close));
  await page.locator('#help').click();
  check('the ? button explains Hammerspoon and restarts', (await page.locator('#note').isVisible()) && (await page.locator('#note').textContent()).includes('Hammerspoon'));
  check('no emoji on it either', plainMac(await page.locator('main').innerText()));
  // news about Jarvis: an outside install is asked once; nothing is sent unless Send is pressed
  check('a team install is never asked for an email', !(await page.locator('#hello').isVisible()));
  await page.evaluate(s => update(s), Object.assign({ dark: true, hello: 'ask' }, READY));
  await forget(page); await page.locator('#hello-send').click();
  check('an outside install is asked, and Send with nothing typed sends nothing', (await page.locator('#hello').isVisible()) && !(await sent(page)).some(m => 'hello' in m));
  await page.locator('#hello-email').fill('sam@example.com'); await page.keyboard.press('Enter');
  check('...Return in the field sends the address typed, and is not Done', JSON.stringify((await sent(page)).filter(m => !m.height)) === '[{"hello":"sam@example.com"}]', JSON.stringify(await sent(page)));
  await forget(page); await page.locator('#hello-no').click();
  check('...No Thanks says so', (await sent(page)).some(m => m.hello === false));
  await page.evaluate(s => update(s), Object.assign({ dark: true, hello: 'sent' }, READY));
  check('...once sent it says thank you and the field is gone', (await page.locator('#hello-text').textContent()).startsWith('Thank you') && !(await page.locator('#hello-email').isVisible()));
  await page.close();

  // ------------------------------------------------------------------ pictures (for the guide)
  if (OUT) {
    fs.mkdirSync(OUT, { recursive: true });
    for (const dark of [false, true]) {
      const suffix = dark ? '-dark' : '';
      let p = await browser.newPage({ viewport: { width: 452, height: 760 }, deviceScaleFactor: 2, colorScheme: dark ? 'dark' : 'light' });
      await p.setContent(WALL(dark) + fill(tray, { count: 4, items: ITEMS, dark, maxh: 760 }));
      await p.keyboard.press('ArrowDown');
      let h = await p.evaluate(() => document.getElementById('panel').offsetHeight + 30);
      await p.screenshot({ path: path.join(OUT, `needs-you${suffix}.png`), clip: { x: 0, y: 0, width: 452, height: h } });
      await p.close();
      p = await browser.newPage({ viewport: { width: 640, height: 700 }, deviceScaleFactor: 2, colorScheme: dark ? 'dark' : 'light' });
      await p.setContent(fill(welcome, Object.assign({ dark }, FRESH, { permissions: { accessibility: true, microphone: false, screenRecording: false }, claude: 'ok', stt: true })));
      // as on a Mac with room for it: the window is as tall as its content, with the last row at the bottom
      const tall = await p.evaluate(() => document.querySelector('main').offsetHeight);
      await p.setViewportSize({ width: 640, height: tall });
      await p.screenshot({ path: path.join(OUT, `welcome${suffix}.png`), clip: { x: 0, y: 0, width: 640, height: tall } });
      await p.close();
    }
  }
  await browser.close();
  console.log(`RESULT: ${passed} passed, ${failed} failed`);
  process.exit(failed ? 1 : 0);
})().catch(e => { console.error(String(e)); process.exit(1); });
