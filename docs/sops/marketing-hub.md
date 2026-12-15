# Marketing hub: in every site and app

**Decided:** 14 Dec 2026 (Alex): "marketing must become a part of all sites and apps from now on". Every RP product gets one **Admin → Marketing** page. Admins only. It has three tabs, built the same way in every app.

## 1. Studio (make the pictures and clips)
- **Pictures:** Google's current Nano Banana image models, with an aspect picker (16:9, 1:1, 9:16, 4:5). The product's brand is built into every prompt: colours, logo, product facts and the brand guide, editable as a preset. Nobody has to read the repo to stay on-brand.
- **Clips:** picture → short clip with Gemini Omni (about $0.07 a second). Export MP4 or GIF.
- **Longer video:** pick clips, order them, join them into one MP4, with optional captions and an end card with the logo. Joining has no AI cost.
- **Ideas:** clickable ready ideas, plus "Suggest ideas" and "Suggest motion" buttons (text model, about $0.002 each).
- **Library:** everything made, downloadable, kept in Supabase Storage.
- **Spend:** every AI call is logged in the app's AI-cost table with purpose = `marketing`, so marketing spend is split from product spend on the same key. The page shows the totals.
- **Models:** one price table in code, with Google's pricing link and the date it was checked. Retired models are removed. Veo is off: since 22 Oct 2026 it needs Vertex AI project logins, not an API key.
- **Reference:** Emily, `app/(app)/admin/marketing`, `lib/marketing/*` (PRs #593, #595, #597, #601).

### Edit (pictures and clips)
- **Select and edit:** pick a picture, paint or box the part to change and type the change ("make the car red", "remove the person"). Only the painted part changes (Nano Banana 3 mask edit). With nothing painted, the model decides what to change. About $0.045 an edit at 1K.
- **References:** add library pictures and the brand marks to combine a product, a person and a scene, or to keep the same person across pictures. Up to 14 pictures in one edit.
- **New shape, upscale, cut-out:** extend a picture to another shape (16:9 → 9:16 …) with the original kept in the middle, upscale to 2K/4K/8K, or cut the subject out onto a transparent PNG. Pictures can also be made at 2K/4K (8K on Nano Banana 3), each with its price.
- **Versions:** every edit is a new version (Original → Edit 1 → Edit 2), with Undo and Redo. Nothing is overwritten.
- **Clips:** trim, and save a frame as a picture, in the browser at no AI cost. Extend a clip by 3–10 s (up to 30 s in all) or change it with words, on clips Omni made: about $0.28 for +3 s or a change at 720p. Make new motion from the same picture, or end a clip on a second picture (first → last frame).
- **Google doesn't offer:** click-to-select (a click paints a dot), a real outpaint call (done with a mask), or editing uploaded or trimmed video in the EU. Costs come from Google's own token counts and are logged as `marketing`.

## 2. Calendar and posts (what goes out, and when)
- The content calendar for the 8 weeks after launch, then month by month. Each post has an id `w<week>-<channel>-<lang>-<nn>`.
- One file per post: date, channel, language, owner, a link with UTM tags (`utm_campaign` = post id), the text ready to paste, alt text and the image or clip it uses. The image can come from the Studio.
- The tab shows the calendar, each post with its image, a copy button and a "posted" tick. A person posts by hand: no auto-posting and no logins to social accounts.
- **Reference:** PlotRender, `docs/marketing/` (content-calendar, posts, img/_build) and the admin Marketing tab (`components/admin/marketing-panel.tsx`). The SOP for writing posts is `plotrender-posts.md`.

## 3. Kit (the rest of the marketing material)
The launch checklist's Marketing section, readable in one place: MARKETING.md, the launch plan, email sequences, outreach templates, directories, the ads proposal.

## Rules
- AI spend outside quick tests needs a $ estimate that Alex accepts first.
- Claims are checked against the code. AI-made pictures carry the "indicative image" label where the product needs it.
- Same tabs and the same layout in every app. Only the brand and content differ.
