# Global design rules (anything a user sees)

Every screen, app, landing page, modal or component a user sees must aim for **unique, modern, clean, premium, macOS-level quality — nothing standard**. "Fine" or "clean" is a fail; a designer seeing it should ask who made it.

These rules enforce the **quality bar**, not one shared visual theme. Never copy one product's aesthetic onto another; each product earns its own visual identity while meeting the same bar.

## 1. Generic "AI 2025" tells (fail on sight)
Agents routinely mistake the default AI aesthetic for "clean". Two or more of these on a screen is a blocker, regardless of how well the code works:
- Inter (or system font) everywhere with one weight jump and no characterful display face.
- One generic teal/emerald/indigo accent on plain white or slate ("alabaster + obsidian").
- Every surface the same white card (12–16 px radius, hairline border, identical padding) in a uniform grid.
- Outline icons (Lucide/Heroicons) on every row, tab and button; a sparkles icon for anything AI; emoji used as UI icons.
- Template dashboard skeleton: icon-and-label sidebar, KPI card row, 2×2 chart grid, "recent activity" list.
- Default library charts (fading area fill, dotted grid, grey axis labels) or hand-drawn SVG charts.
- Even spacing everywhere with no visual rhythm, hierarchy, material, depth or real imagery.
- Tinted pill badges on every number or delta.

## 2. Before building (new app, screen or major redesign)
- **Study real references first:** inspect 2–3 best-in-class products in the product's own space (plus Dribbble/Behance where helpful) and save real screenshots. Prose alone is not enough.
- **Write a short direction** (`DESIGN.md` or a brief section) before writing UI code:
  - **Signature:** the 1–2 distinctive choices that make this product unmistakably itself, naming which §1 tells it avoids and how.
  - **Feel:** one line describing the tone.
  - **Hierarchy:** what the eye lands on 1st, 2nd and 3rd, and what is deliberately left off the screen.
  - **Type:** a characterful display face paired with a quiet UI face and tabular/mono figures (`tabular-nums`) for numbers; no more than 3 sizes inside one component.
  - **Colour:** restrained neutrals, one purposeful signal/accent colour, intentional semantic colours; dark mode designed as a real palette, never inverted grey; no decorative gradient blobs or glows.
  - **Surfaces & rhythm:** vary surfaces, radii and spacing by role (hero, list, control); tight clusters inside groups, generous breathing room between sections.
- **Mock first on new apps or flagship screens:** verify a static mock at desktop and mobile against the references before building out full flows.

## 3. Craft and product standards
- **Phone-first and responsive:** verify at mobile (390 px) and desktop (1280–1440 px) with zero horizontal scroll, clean touch targets and no colliding overlays.
- **Real libraries and real states:** use real chart/UI libraries with proper tooltips and keyboard support — never hand-drawn SVG charts. Design hover, focus-visible, empty, loading and error states to the same bar as the happy path.
- **Minimal, intentional iconography:** prefer typography and crisp glyphs (`→`, `↗`, `✓`, `×`) over icon clutter.
- **Apps:** include Settings and a Light / Dark / System theme switch by default unless the product's own conventions forbid it.
- **Clarity and conversion:** one unmistakable primary action per screen, real product visuals unobstructed, copy scannable and concrete.

## 4. Honest verification before shipping
- Never judge UI from source code or a quick glance, and never treat an agent's self-score as proof of quality.
- Capture real rendered browser screenshots (desktop + mobile, light + dark where supported).
- Audit every screenshot against §1 first, then score honestly (1–5) on: **First impression** (premium vs template), **Hierarchy**, **Typography**, **Colour**, **Density/chunkiness**, **Detail**, and **Product usefulness**.
- Anything under 4/5 or with two or more §1 tells gets fixed and re-screenshotted before showing the user or calling the task done. Always lead with what still looks generic or rough.
