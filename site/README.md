# Jarvis landing page

A static page: `index.html`, `styles.css`, `app.js`, and the files under `assets/` and `vendor/`. No build step.

- **Preview:** `python3 -m http.server -d site 8080`, then open http://localhost:8080.
- **Deploy:** the Vercel project `jarvis-landing` (root directory `site`) builds this folder on every push to the
  `mac` branch that changes it, and serves it at https://jarvis-landing-smoky-iota.vercel.app. On any other static host, publish the
  folder as it is.
- **Copy** is in `index.html` (Portuguese). The interactive parts (the app tour, agent templates, timeline, model router,
  installer and where-it-runs demo) are in `app.js`, written with plain `React.createElement`.
- **Screens** are in `assets/app/`. To change one, replace the file and keep its name and size.
- **If the address changes** (a custom domain): update `og:url`, the canonical link, `og:image` and `twitter:image` in
  `index.html`.

React 18.3.1 (MIT) is in `vendor/`; the app icons in `assets/icons/` are from Simple Icons 13.21.0 (CC0).

`tests/scrub.sh` allows this folder to name its publisher and link the repo: it is the public page.
