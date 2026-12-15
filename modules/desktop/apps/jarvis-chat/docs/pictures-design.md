# DESIGN.md: Pictures (Jarvis Chat)

Design direction for the Nano Banana picture studio inside Jarvis Chat (Mac and Linux) and the matching `jarvis-image` local web studio. Follows `loop-design` strictly while remaining 100% native to Jarvis Chat's own theme tokens (`theme.*`, `Mac.*`, `JarvisStyle`) in light and dark mode.

## 1. Signature

**In one line:** *A quiet darkroom contact sheet: borderless, variable-ratio photographs filling the canvas edge to edge, governed by a single floating drafting bar with geometric ratio marks and live tabular pricing.*

The two unmistakable ideas visible in every main screenshot:

1. **Borderless justified contact sheet (no card grid).** Photographs sit directly on `theme.canvas` (Mac) / `theme.background` (Linux) in horizontal justified rows that preserve each picture's real aspect ratio (`1:1`, `16:9`, `9:16`, `4:5`, `3:2`) with tight `8px` gutters and a quiet `6px` photo radius. Zero bordered cards, zero text footers beneath thumbnails, zero identical square tiles. Metadata appears only on hover (a subtle bottom gradient scrim with one-line prompt and plain mono version mark such as `v2`) or in the full-canvas viewer.
2. **One floating drafting bar.** Reusing the chat composer's elevation (`theme.composerSurface`, `Mac.radius.composer`, `Mac.shadow.composer`, `24px` top fade scrim), the entire studio control surface lives in one compact bar floating `16px` above the bottom edge: reference-picture thumbnail chips on top when attached, a clean prompt field with `↑` history recall, and one hairline-separated inline tool strip: model popover (with right-aligned tabular unit prices), 5 miniature geometric proportion rectangles (`1:1`, `16:9`, `9:16`, `4:5`, `3:2`), size selector, variation count (`×1`–`×4`), reference attach, history popover, and the primary action button showing the exact count and live total cost (`Generate 4 · $0.13`, shifting price text to warning colour whenever per-picture cost exceeds `$0.20`).

**Feel:** Calm, precise, and unhurried — Apple Photos' respect for the image paired with Midjourney Web's gallery-first flow and Krea's direct in-canvas mask editing.

### References (best-in-class picture tools)

| Reference | What makes it feel premium | What we adopt |
|---|---|---|
| **Apple Photos (macOS)** | Zero card chrome around images; tight rhythmic gutters; aspect-accurate justified rows; quiet lightbox where the photograph owns 85% of the frame. | Borderless justified contact sheet; calm overlay viewer with bottom filmstrip and subtle metadata bar. |
| **Midjourney Web** | Full-viewport gallery newest-first; aspect-matched shimmer placeholders appear immediately in the grid when generating; single floating prompt bar. | Aspect-accurate shimmer placeholders per variation at the top of the gallery; inline retry on tile failure. |
| **Krea Studio** | No bulky sidebars stealing canvas width; direct on-image brush masking with clear brush size/eraser controls and live before/after compare. | In-place viewer edit mode with direct canvas mask painting, brush size slider, eraser, clear, and press-and-hold / split-slider before/after compare. |
| **Ideogram** | Miniature proportion rectangles instead of text-heavy aspect dropdowns; inline reference thumbnails as compact chips; prompt history recall. | Geometric ratio glyphs (`1:1`, `16:9`, `9:16`, `4:5`, `3:2`), compact reference chips with thumbnails, last-30 prompt history via `↑` and popover. |
| **Adobe Firefly** | Clear per-generation cost/model transparency without clutter; non-destructive version lineage. | Model popover listing every model with tabular unit price; `Original → Edit 1 → Edit 2` version strip powered by sidecar `editOf` chains with undo/redo. |

### How it avoids every generic-AI tell (`loop-design` §0)

| Generic tell | What we do instead |
|---|---|
| Generic yellow / neon / new accent colour or "AI purple" | Strictly uses Jarvis Chat's own `theme.*` tokens (`theme.accent`, `theme.canvas`, `theme.composerSurface`, `theme.text`, `theme.warningText`). Zero yellow in QML or the `jarvis-image` web UI. |
| Uniform grid of white/dark bordered cards with identical radius & caption boxes | Justified variable-aspect contact sheet with zero card borders and zero caption footers; surfaces vary by role (borderless photos at `6px`, floating drafting bar at `14px`, quiet popovers at `10px`, setup sheet at `14px`). |
| Sparkle icons for AI; emoji as icons; icon on every row/button | Zero sparkle icons anywhere. Zero emoji anywhere. Navigation uses a quiet frame/photo glyph; aspect ratios use geometric proportion rectangles; controls use plain words and tabular mono figures (`1K`, `×4`, `$0.13`). |
| Sidebar form + KPI tiles + right preview pane ("dashboard template") | Gallery fills 100% of the view; no settings drawer or KPI strip. The composer floats at the bottom edge just like Jarvis Chat's own composer. |
| Tinted pills and badges around every number or price | Prices, sizes, and version markers (`$0.034`, `2K`, `v2`) are set as clean tabular monospace text (`font.features: { "tnum": 1 }`), never wrapped in tinted pill badges. Over-$0.20 unit cost uses `theme.warningText` text colour directly. |
| Even spacing everywhere with no rhythm or depth | Tight `8px` gutters between photographs contrast with generous `28–32px` page margins, a `24px` bottom fade scrim, and a softly shadowed floating drafting bar (`Mac.shadow.composer`). |
| Blank empty state, generic grey spinner boxes, alert popups | Empty state presents 4 curated, clickable typographic prompt starters with ratio glyphs directly on the canvas; generating shows aspect-matched diagonal shimmer tiles; errors appear inline on the failed tile with a `Retry` button; missing key shows one calm setup sheet. |

## 2. Typography & Tabular Figures

Uses Jarvis Chat's native type system (SF Pro on macOS via `Mac.font.*`, bundled `Inter` on Linux, and `monoFont` — SF Mono / Menlo / system monospace — for technical specs and prices):

- **Page / Empty / Setup titles:** `Mac.font.pageTitle` (`22px` Bold, `-0.44` tracking) on Mac; `theme.textDisplay` on Linux.
- **Prompt input & viewer prompt:** `Mac.font.message` (`14px` Regular) / `theme.textReading`.
- **Controls & model names:** `Mac.font.bodyMedium` (`13px` Medium) / `theme.textMd`.
- **Technical metadata, prices, dimensions, version labels:** `monoFont`, `11–12px`, `tabular-nums` (`font.features: { "tnum": 1 }`), so `$0.034`, `$0.113`, `$0.340` align vertically in popovers and never jitter on the Generate button.

## 3. Colour & Light/Dark Parity

Every colour comes from `theme.*`:

- **Gallery canvas:** `theme.canvas` (Mac: `#F7F7F8` light / `#19191A` dark) or `theme.background` (Linux).
- **Floating drafting bar:** `theme.composerSurface` (`#FFFFFF` light / `#2A2A2C` dark) with `1px` `theme.borderStrong` border and `Mac.shadow.composer`.
- **Popovers (Model picker, History):** `theme.popover` with `0.5px` `Mac.shadow.hairline` and `Mac.shadow.popover`.
- **Primary action (Generate / Apply / Save Key):** `theme.accent` fill, `theme.onAccent` label.
- **High-cost warning (unit price > `$0.20`):** `theme.warningText` in model/size pickers and high-contrast warning highlight on the Generate button price readout (`$0.34`, `$0.24`).
- **Errors (inline tile error / setup error):** `theme.dangerText` on `theme.dangerBg` hairline surface with plain `Retry`.
- **Mask paint overlay:** `theme.accent` at `0.42` opacity (clearly visible on both light and dark photographs without introducing a foreign brand colour).
- **Web studio (`jarvis-image`):** Mirrors Jarvis Chat's exact Mac neutral light/dark palette (`#F7F7F8`/`#FFFFFF`/`#1D1D1F`/`#0071E3` in light, `#19191A`/`#2A2A2C`/`#F5F5F7`/`#0091FF` in dark) with zero yellow.

## 4. Layout & States

1. **Gallery (default when API key is set and images exist):**
   - Full-width justified rows (newest first), padded `24–32px` horizontally, `16px` top, `136px` bottom clearance so the last row scrolls completely above the floating drafting bar.
   - Generating tiles prepend at index 0 in the grid at the exact requested aspect ratio, displaying a subtle diagonal shimmer (`1.6s` linear sweep, static soft surface under `theme.reduceMotion`) and quiet mono status (`Generating 1/4…`). Failed tiles stay in place with the plain error sentence and `Retry` + `Dismiss`.
2. **Empty State (API key set, 0 pictures):**
   - Centered quiet column above the composer: heading (`Pictures`), folder note (`~/Pictures/Jarvis`), and 4 clickable example prompt rows separated by `1px` `theme.separator` hairlines (each showing its miniature aspect rectangle, prompt text, and right-aligned ratio). Clicking fills the composer and sets the ratio.
3. **API Key Setup Card (no API key):**
   - Replaces the gallery and composer with one centered calm surface (`440px` max width): title, brief explanation of local storage (`~/.config/jarvis/gemini.env`, mode `600`, never logged), link to Google AI Studio (`aistudio.google.com/apikey`), masked input field, and `Save Key`.
4. **Viewer Overlay (click any picture):**
   - Full-view overlay over the page. Top bar: quiet breadcrumb/version count on left, `Close` (`Esc`) on right.
   - Stage: full-fit photograph (or interactive split before/after compare when toggled, or press-and-hold `Compare` to view parent/original immediately).
   - Right inspector column (on wide windows `>= 880px`) or clean bottom strip (narrow): prompt text, mono specs (`Model · Aspect · Size · $Price`), and actions: `Edit`, `Use as reference`, `More like this`, `Copy`, `Reveal in folder`.
   - Bottom version strip (when image has ancestors or descendants via `editOf`): horizontal thumbnails `Original → Edit 1 → Edit 2` with `Undo` / `Redo` stepping through the chain and `Compare` toggle/hold.
5. **Edit Mode (inside Viewer):**
   - Direct mask painting on a `Canvas` mapped to the exact rendered bounds of the photograph.
   - Controls: `Brush` / `Eraser`, size slider (`12–120px`), `Clear`, edit instruction input, `Cancel`, and `Apply · $0.03`.
   - Never overwrites the source file; creates a new version linked via `editOf` and selects it immediately in the version strip.

## 5. Motion

- Respects `theme.reduceMotion` (turns slides/shimmers into instant or quiet opacity states).
- Tile hover scrim: `120ms` opacity fade.
- Popover open/close: `100ms` fade (`Mac.motion.fast`).
- Viewer open/close: `160ms` opacity fade.
- Shimmer sweep on generating tiles: `1.6s` gentle luminance pass.
