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
  check('each row says what kind of thing it is, in words', (await page.locator('.meta').allTextContents()).join('|')
    === 'Wants your OK · routine: renewals|Claude Code session · billing-api|Job failed · voice|Pull request · acme-site');
  check('no emoji anywhere on it', plainMac(await page.locator('#panel').innerText()));
  let msgs = await sent(page);
  check('it tells Hammerspoon how tall it is', msgs.some(m => m.height > 200));
  await forget(page); await page.keyboard.press('Enter');
  check('Return with no row chosen does nothing (a stray Return never approves)', (await sent(page)).length === 0);
  await page.locator('.item').nth(0).hover(); await page.keyboard.press('Enter');
  check('...and pointing at a row is not choosing it', (await sent(page)).filter(m => m.act).length === 0);
  await page.keyboard.press('ArrowDown'); await page.keyboard.press('ArrowDown'); await page.keyboard.press('ArrowUp');
  check('the arrow keys choose a row, and the footer names what Return will do',
    (await page.locator('.item.sel').count()) === 1 && (await page.locator('.item.sel .title').textContent()).startsWith('Send the quote')
    && (await page.locator('#foot-do').textContent()) === 'Approve');
  await page.evaluate(d => update(d), { count: 3, items: ITEMS.slice(0, 3), dark: true });
  check('the list changing under you keeps your place', (await page.locator('.item.sel .title').textContent()).startsWith('Send the quote'));
  await forget(page); await page.keyboard.press('Enter');
  msgs = (await sent(page)).filter(m => m.act);
  check('Return then does the chosen row\'s main button', msgs.length === 1 && msgs[0].act === 'need:1' && msgs[0].key === 'approve' && msgs[0].hide === false, JSON.stringify(msgs));
  await page.keyboard.press('Enter');
  check('...once: a second Return while it is being done sends nothing more', (await sent(page)).filter(m => m.act).length === 1);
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
  check('nothing waiting: it says so', (await page.locator('.empty').count()) === 1 && (await page.locator('.empty b').textContent()) === 'Nothing needs you.'
    && !(await page.locator('#count').isVisible()) && !(await page.locator('#foot').isVisible()));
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
  check('a permission says so in words, and a stopped job says stopped, not failed', (await page.locator('.meta').allTextContents()).join('|')
    === 'Wants permission · billing-api|Job stopped · voice');
  check('the permission shows exactly what will run, in a fixed-width box', (await page.locator('.detail.cmd').textContent()) === 'npm test -- --run invoices'
    && /mono|Menlo/i.test(await page.evaluate(() => getComputedStyle(document.querySelector('.detail.cmd')).fontFamily)));
  check('its buttons: Allow Once, Deny, Open Session', (await page.locator('.item').nth(0).locator('button').allTextContents()).join('|') === 'Allow Once|Deny|Open Session');
  check('it has a picture of its own, on the warning colour', (await page.locator('.item').nth(0).locator('.ic.warn svg path').count()) === 2);
  check('no emoji on it', plainMac(await page.locator('#panel').innerText()));
  await forget(page); await page.keyboard.press('Enter');
  check('a stray Return allows nothing', (await sent(page)).filter(m => m.act).length === 0);
  await page.getByRole('button', { name: 'Deny' }).click();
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
  await forget(page); await page.locator('#p-accessibility button').click();
  check('Allow… asks Hammerspoon for that permission', JSON.stringify((await sent(page)).filter(m => m.ask)) === '[{"ask":"accessibility"}]');
  await forget(page); await page.keyboard.press('Enter');
  check('Return does the blue button', JSON.stringify((await sent(page)).filter(m => m.ask || m.done)) === '[{"ask":"accessibility"}]');
  check('the keys are shown as key caps, with a name a screen reader can say', (await page.locator('#k-talk kbd').allTextContents()).join('') === '⌃⌥V'
    && (await page.locator('#k-talk').getAttribute('aria-label')) === 'Control-Option-V' && (await page.locator('#k-stop').getAttribute('aria-label')) === 'Control-Option-Period');
  // a 13-inch laptop has room for about 700 points of page: the window scrolls there, with its last row kept in view
  check('on a small screen Done stays in view (the last row sticks to the bottom of the window)',
    await page.evaluate(() => document.getElementById('done').getBoundingClientRect().bottom <= window.innerHeight
      && document.querySelector('[data-open=guide]').getBoundingClientRect().bottom <= window.innerHeight));
  await forget(page);
  await page.evaluate(() => new Promise(done => { update(STATE); requestAnimationFrame(() => requestAnimationFrame(done)); }));
  const heights = (await sent(page)).filter(m => m.height).map(m => m.height);
  const content = await page.evaluate(() => document.querySelector('main').offsetHeight);
  check('it tells Hammerspoon the height of its content, not of the window (so the window can shrink as well as grow)',
    heights.length >= 1 && heights[heights.length - 1] === content && content > 700, JSON.stringify(heights) + ' / ' + content);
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
  await forget(page); await page.locator('#s-stt button').click(); await page.locator('button[data-try=tray]').click(); await page.locator('button[data-open=guide]').click();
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
    && (await page.locator('.row.ok').count()) === 6);
  await forget(page); await page.keyboard.press('Enter');
  check('...and Return is Done', (await sent(page)).some(m => m.done));
  check('it follows the Mac into dark mode', (await page.evaluate(() => getComputedStyle(document.body).backgroundColor)) === 'rgb(30, 30, 32)');
  check('no emoji on it either', plainMac(await page.locator('main').innerText()));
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
