# Jarvis landing page

A static page: `index.html`, `styles.css`, `app.js`, and the files under `assets/` and `vendor/`, plus one small
function in `api/`. No build step.

- **Preview:** `python3 -m http.server -d site 8080`, then open http://localhost:8080.
- **Deploy:** the Vercel project `jarvis-landing` (root directory `site`) builds this folder on every push to the
  `mac` branch that changes it, and serves it at https://jarvis-kit.com. On any other static host, publish the
  folder as it is.
- **Two languages.** The page is written in Portuguese; `en.js` holds the English for each piece of Portuguese text
  (in `index.html` and `app.js`), and `i18n.js` applies it. The PT / EN switch in the header sets it (`?lang=en`,
  `?lang=pt`); a browser that isn't set to Portuguese starts in English. When you change or add Portuguese text, add its
  English to `en.js` with exactly the same Portuguese as the key, or that piece stays in Portuguese. The thank-you
  email has both languages in `api/subscribe.js`.
- **Copy** is in `index.html` (Portuguese). The interactive parts (the app tour, agent templates, timeline, model router,
  installer and where-it-runs demo) are in `app.js`, written with plain `React.createElement`.
- **Screens** are in `assets/app/`. To change one, replace the file and keep its name and size.
- **The installer asks for an email first.** `api/subscribe.js` (a Vercel function) checks the address (its shape, and
  that its domain takes mail), keeps it as a contact in Resend, sends the thank-you email with the install line, and
  only then answers with the lines for Mac, Linux and Windows. One email per address; a browser that has unlocked it
  once keeps the lines. The email's words and the install lines are in that file. It needs these in the Vercel
  project's environment: `RESEND_API_KEY`, and optionally `RESEND_SEGMENT_ID` (the segment new contacts join),
  `JARVIS_FROM` (the sender) and `JARVIS_REPLY_TO`. A plain static host can't run it: without the function the
  form says to try later.
- **An installed Jarvis can leave an email too.** `api/hello.js` takes the address a person typed when their own
  Jarvis asked (`jarvis-hello`, outside installs only, once, with a skip). It keeps the contact in the same segment
  and marks it with the contact field named in `RESEND_SOURCE_PROPERTY` ("install", or "page+install" for someone
  already on the list; `RESEND_INSTALL_SEGMENT_ID` adds a segment as well), so you can tell who installed. It sends no email
  and refuses requests that come from a web page.
- **The page's buttons lead to the installer, not to GitHub.** The one link to the repository is in the open source
  section; a visitor who wants Jarvis gets the install line by leaving an email.
- **Windows** installs from the `windows` branch (`git clone -b windows ...`) until that branch is merged.
- **If the address changes** (a custom domain): update `og:url`, the canonical link, `og:image` and `twitter:image` in
  `index.html`.

React 18.3.1 (MIT) is in `vendor/`; the app icons in `assets/icons/` are from Simple Icons 13.21.0 (CC0).

`tests/scrub.sh` allows this folder to name its publisher and link the repo: it is the public page.
