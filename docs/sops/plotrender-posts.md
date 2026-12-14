# Making PlotRender social posts

**For:** Fil's Jarvis (and anyone's). Ask it things like "make me a LinkedIn post in Portuguese about the compliance check" or "what's this week's PlotRender post?". Written 14 Dec 2026.

Jarvis writes the post and its image. **A person posts it by hand.** Jarvis never publishes, schedules or logs into a social account.

## 1. Get the repo
- Repo: `Revenue-Precision/plotrender`, branch `dev`. Clone or pull it into the usual work folder (one checkout, no worktrees).
- Read these before writing anything:
  - `docs/MARKETING.md`: positioning, audiences, their words, and **§ 9, the claims we may and may not make**.
  - `lib/billing/plans.ts`: the only source of prices. Never type a price from memory.
  - `lib/faq.ts`: approved FAQ wording. Quote it, never reword it.
  - `docs/marketing/posts/README.md`: the post format, the image style and how to post by hand.
  - `docs/marketing/content-calendar.md`: the 8-week plan after launch (5 Jan 2027).

## 2. If the post already exists
70 launch posts are ready in `docs/marketing/posts/<post id>.md`, with images in `docs/marketing/posts/img/`. When Fil asks for "the post for <date>" or "this week's posts", find them in the README index and give him:
- the text from the code block (copy it exactly, the line breaks and UTM link included);
- the image path and its alt text;
- the "Before posting" checks from that file.

## 3. A new post
1. **Id:** `<topic or week>-<channel>-<lang>-<nn>`. Channels: `linkedin`, `instagram`, `x`, `facebook`, `reddit`, `hn`. Languages: `pt`, `es`, `en`, `fr`, `de`.
2. **File:** `docs/marketing/posts/<id>.md`, in the same layout as the existing ones: date, channel, language, owner, link, image, alt text, the post text in a code block, then "Before posting".
3. **Link:** a real plotrender.com page with `?utm_source=<channel>&utm_medium=social&utm_campaign=<id>`. `utm_campaign` is always the post id.
4. **Text:** plain words, in the audience's words from MARKETING.md. Say only what the product does today: check the claims list, and check that France and Germany coverage is described as MARKETING.md says. Results and images are **indicative**, never planning advice. X: 280 characters, a link counts as 23.
5. **Image:**
   - Style: paper `#F4F3EF`, ink `#16181A`, accent `#1F55C0`, Instrument Sans and IBM Plex Mono, with a framed, cropped **real screenshot** of the product. Sizes: 1200 × 627 for LinkedIn, X, Facebook, Reddit and HN; 1080 × 1350 for Instagram. JPEG, under 400 KB.
   - Source screenshots: `public/marketing/shots/` (listed in `lib/marketing-shots.ts`), `public/renders/`, `public/media/`. For a new screenshot, run the app locally (`npm run dev`), open a sample plot and take it with Playwright. That uses no AI calls.
   - Build: add the post to a `docs/marketing/posts/img/_build/posts-*.mjs` data file and run `node docs/marketing/posts/img/_build/render.mjs`. It rewrites post files and images from that data, so for a one-off, make the image by hand in the same style instead of re-running the build.
   - Any image made from a render shows "Indicative image" (in the post's language) on the picture.
6. **AI images or videos** (photoreal stills, Gemini Omni clips) cost real money: about $0.05 for an image and $0.56 for a video. Give Fil or Alex the $ estimate and wait for a yes before making any.

## 4. Hand it over
- Commit on a branch `jarvis/posts-<id>` and open a PR into `dev`. Don't merge it.
- In chat, give Fil the text ready to paste, the image (attach it or give its path), the alt text and the link. Keep it short.

## Don'ts
- Don't post, schedule or log into a social account.
- Don't invent numbers, customers, quotes or coverage.
- Don't change prices, FAQ wording or the approved headlines in `lib/site.ts`.
- Don't use one text in two Facebook groups or subreddits on the same day.
