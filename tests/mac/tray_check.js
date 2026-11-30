// Renders the Needs-you tray page (modules/mac/home/.hammerspoon/jarvis/web/tray.html) in headless Chromium with
// sample items, clicks a button and checks the message the page would send to Hammerspoon. Optional: tests/mac.sh
// doesn't need it. Usage: node tests/mac/tray_check.js [screenshot.png]
const { chromium } = require('playwright');
const fs = require('fs'), path = require('path');
(async () => {
  const tpl = fs.readFileSync(path.join(__dirname, '../../modules/mac/home/.hammerspoon/jarvis/web/tray.html'), 'utf8');
  const data = { count: 4, items: [
    { id: 'need:1', kind: 'approval', title: 'Send the quote to Acme (3 seats, 1,200 a year)?', detail: 'Hi Dana,\nHere is the quote we discussed: 3 seats on the Team plan...', source: 'routine:renewals', age: '2m',
      actions: [{ key: 'approve', label: 'Approve', primary: true }, { key: 'reject', label: 'Reject', danger: true }] },
    { id: 'session:abc', kind: 'session', title: 'Billing agent needs you', detail: 'Wants to use Bash: Remove node_modules', source: 'billing-api', age: 'now',
      actions: [{ key: 'open', label: 'Open session', primary: true, hide: true }, { key: 'dismiss', label: 'Dismiss' }] },
    { id: 'job:1130', kind: 'failed', title: 'Reconcile the November payouts', detail: 'That job hit a snag. The log has the details.', source: 'voice', age: '14m',
      actions: [{ key: 'read', label: 'Read report', primary: true, hide: true }, { key: 'dismiss', label: 'Dismiss' }] },
    { id: 'pr:https://github.example/x/1', kind: 'pr', title: 'acme-site#41  Fix the VAT total on invoices', detail: 'checks: passing', source: 'acme-site', age: 'now',
      actions: [{ key: 'open', label: 'Open on GitHub', primary: true, hide: true }, { key: 'dismiss', label: 'Dismiss' }] },
  ] };
  const html = tpl.replace('/*DATA*/null', JSON.stringify(data).replace(/<\//g, '<\\/'));
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 460, height: 640 }, deviceScaleFactor: process.argv[2] ? 2 : 1 });
  await page.setContent(html);
  const rows = await page.locator('.item').count();
  const head = await page.locator('#head').textContent();
  await page.getByRole('button', { name: 'Approve' }).click();
  const sent = await page.evaluate(() => window.__sent);
  const act = sent.find(m => m.act);
  const height = sent.find(m => m.height);
  if (process.argv[2]) await page.screenshot({ path: process.argv[2], omitBackground: false });
  const page2 = await browser.newPage({ viewport: { width: 460, height: 300 } });
  await page2.setContent(tpl.replace('/*DATA*/null', '{"count":0,"items":[]}'));
  const empty = await page2.locator('.empty').count();
  await browser.close();
  const ok = rows === 4 && head === 'Needs you · 4' && act && act.act === 'need:1' && act.key === 'approve' && height && height.height > 100 && empty === 1;
  console.log(ok ? 'PASS tray page renders, sends the clicked action, reports its height, and has an empty state' : 'FAIL ' + JSON.stringify({ rows, head, sent, empty }));
  process.exit(ok ? 0 : 1);
})();
