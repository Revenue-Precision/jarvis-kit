# Jarvis Chat's app icon

"Orbit": Jarvis as a lit core, with an agent on a tilted orbit passing in front of it. The Agents Map, reduced
to one mark. The drawing is ours: it is option 1b of the icon studies in the Jarvis design project ("Jarvis
Mark"), taken as it was drawn there, numbers and colours unchanged.

| File | What it is |
|---|---|
| `make-icon.js` | the drawing, as numbers, and what turns it into the files below |
| `jarvis-chat.svg` | the icon, full size |
| `jarvis-chat-small.svg` | the icon for 40 px and under: the second orbit, two of the three moons and the highlight on the core drop away, and what is left is drawn heavier |
| `../macos/jarvis-chat.icns` | the Mac app's icon: 16 to 1024 px, each on its canvas with the room a Mac icon has around it (824 of 1024) and its shadow in that room |
| `../pkgbuild/jarvis-chat.svg` | the Linux icon (`/usr/share/icons/hicolor/scalable/apps/`) |

## Changing it

Change the drawing in `make-icon.js`, then make the files again and build the app:

    node make-icon.js            # needs Playwright's Chromium, to draw the PNGs the .icns holds
    node make-icon.js --check    # writes nothing: says whether the files are what the script makes

The app test `appIconHasEverySize` checks that the `.icns` holds every size a Mac asks for and that the Linux
icon is this drawing.

A Mac keeps app icons in a cache: after a rebuild the Dock can show the old one until the app is opened again,
or until `killall Dock`.

The marks inside the app (the yellow "J" beside a reply, on the welcome screen) are a different thing,
`../src/JarvisMark.qml`, and are not changed by this.
