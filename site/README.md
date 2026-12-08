# Jarvis landing page

A static page: `index.html`, `styles.css`, `app.js`, and the files under `assets/` and `vendor/`. No build step.

- **Preview:** `python3 -m http.server -d site 8080`, then open http://localhost:8080.
- **Deploy:** publish this folder as it is on any static host (on Vercel, set the project's root directory to `site`).
- **Copy** is in `index.html` (Portuguese). The interactive parts (the app tour, agent templates, timeline, model router,
  installer and where-it-runs demo) are in `app.js`, written with plain `React.createElement`.
- **Screens** are in `assets/app/`. To change one, replace the file and keep its name and size.
- **Before going live:** add `og:url` and a canonical link with the final address, and make `og:image` an absolute URL.

React 18.3.1 (MIT) is in `vendor/`; the app icons in `assets/icons/` are from Simple Icons 13.21.0 (CC0).

`tests/scrub.sh` flags this folder because the page names its publisher and links the repo. That is intentional here;
the folder is not on the scrub allowlist yet.
