# Jarvis Chat: tiling chats (proposal, not built)

Status: an idea for after the one-app merge (0.15.0). Nothing here is in the app yet.

## The idea

Today Jarvis Chat shows one chat at a time. Several chats can answer at once
(Fil's side-by-side chats: each has its own `claude` process), but you see one.
Omarchy users already work in tiles: Hyprland puts every new window next to the
others, and keys move between them. Jarvis Chat could do the same inside its
window, so three or four chats (say, one per agent or per project) are all in
view at once.

## How it would work

- **A new chat tiles.** Opening a chat while one is shown splits the stage: the
  first split is side by side, the next splits the focused tile the other way
  (dwindle, as Hyprland does by default). Closing a tile gives its room back.
- **Keys, the Omarchy way.** Super is taken by Hyprland, so the app uses its own
  modifier: Ctrl+Alt+H/J/K/L (or the arrows) moves focus, Ctrl+Alt+Shift+H/J/K/L
  swaps tiles, Ctrl+Alt+W closes a tile, Ctrl+Alt+F makes one tile fill the
  stage and back (like Super+F), Ctrl+Alt+Space switches between tiled and one
  chat. On a Mac the same with ⌃⌥.
- **Each tile is a full chat**: its own composer, model and working folder (the
  ChatSession objects from the side-by-side work already carry them), so a
  tile can keep answering while you type in another.
- **Focus is visible**: the focused tile has the accent border Omarchy uses for
  the active window; the others dim slightly.
- **Remembered**: the layout and which chats are in it are kept per window, so
  the app opens as you left it.
- **Gaps and borders follow the Omarchy theme** (the same tokens the rest of the
  app uses); the Mac look keeps Fil's spacing.

## Why not just open several windows?

That works today and Hyprland tiles them. Tiles inside one window keep one
sidebar, one palette, one set of notifications and one place where For you and
the Timeline live, and they also work on a Mac, where windows don't tile.

## What it builds on

- `ChatSession` (in `src/backend.h`): one object per open chat with its own
  process and entries, already used so several chats answer at once. Today the
  backend exposes one current session (`m_cur`); tiling would expose one per tile.
- The chat stage in `Main.qml` (`chatArea`): one MessageList and Composer today;
  tiling would put them in a small binary tree of panes, each bound to a session.

## Open questions

- A limit on tiles (four?) so a laptop screen stays readable.
- Whether the HUD and the inspector take a tile or stay as overlays.
- Mouse: drag a chat from the sidebar onto a tile edge to split there?
