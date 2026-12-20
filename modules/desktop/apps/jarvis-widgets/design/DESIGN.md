# The live wall: design direction

What the desktop shows when the lid opens: the business, running. Not Apple widgets (those may redraw every few
minutes and cannot animate) but the app's own panels on the desktop layer, behind every window.

`wall-mock.html` is the mock of this direction, with sample numbers. Open it in a browser at the desktop's size.
The charts in the mock are drawn by hand on a canvas because it is a mock; the app draws them with Swift Charts.

## Signature

1. **One day, one time axis.** The whole wall hangs off a single strip of today, midnight to midnight. Revenue per
   product, agent runs and every sale are plotted on the same hours, and one "now" line crosses all of them. It reads
   as an instrument, not as a dashboard: there is no row of KPI cards and no grid of charts.
2. **Colour means state, nothing else.** Everything is white ink on dark glass. Orange is only "this needs you",
   green and red are only health. Products are told apart by their lane and their name, never by a hue.

Tells this avoids: the KPI card row and 2×2 chart grid (the strip replaces both), same-card-everywhere (three kinds
of surface, below), an accent colour used as decoration, icons on every row (there are none), tinted delta pills
(deltas are plain words).

## Feel

A control room late in the evening: quiet, exact, alive only where something is happening.

## Hierarchy

1. Today's revenue, large, top left: the one number.
2. The day strip across the bottom: where that number came from, hour by hour, and where "now" is.
3. The live feed and the health line, top right: what just happened, and whether anything is wrong.

Left off on purpose: totals for the month and year (one line of text under the figure is enough), per-product
charts of their own, anything that needs a legend, navigation, settings.

## Type

- Display: New York (the system serif) for the words that name things: "Today", product names, "Needs you".
- Figures and UI: SF Pro, tabular figures, so a counting number does not jiggle.
- Small figures on the axis and in the feed: SF Mono.
- Three sizes per panel at most.

## Colour

- Ink: white at four strengths (1, 0.72, 0.5, 0.28). Surfaces: near-black glass over the wallpaper.
- Needs you: `#FF9F45`, the orange the island already uses, and nowhere else.
- Health: good `#0AAC23`, critical `#DC3C3D`, each with its word beside it, never colour alone.
- No gradients, glows or decoration. The one soft light on the wall is the "now" line.

## Surfaces and rhythm

- The figure sits in a tall slab with a large radius and no border.
- The day strip is one wide, low slab: the instrument.
- The feed has no surface at all: lines of text on the wallpaper's own scrim, with a hairline beside them.
- Tight inside a group (4–8), wide between groups (40+).

## Motion: what moves, and what it means

| What moves | It means |
|---|---|
| The figure counts up | Money just arrived |
| A ring opens on a lane at "now" | A sale, on that product, this minute |
| A line of the feed slides in, older lines dim | The same sale, in words |
| The lines of the day grow to the right | Time passing; the day filling in |
| An agent's mark breathes | That agent is running right now |
| A health light changes | A check changed state (it is otherwise still) |

Nothing moves to look busy. With no events the wall is almost still: only the "now" line breathes.

## When the wall holds still

- **Covered by a window:** each panel stops animating when it is fully hidden and holds its last picture. Data keeps
  arriving, so the moment it is uncovered it shows the present, without replaying what was missed.
- **Partly covered:** it keeps moving (the visible part should be true).
- **Reduce Motion (macOS setting):** numbers change without counting, sales appear without the ring, nothing breathes.
- **Battery saver, or the screen locked or asleep:** as when covered.
- **Demo switch:** sample figures in place of the real ones, for a screen other people can see.

## The parts

1. A collector (scheduled, no AI) reads each source and writes one snapshot; a live source (a payment webhook) can
   push a single event between snapshots.
2. The app draws the wall from the snapshot and the events.
3. The Apple widgets stay for Notification Center, where movement is not possible anyway.
