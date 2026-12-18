# Jarvis Widgets (Mac)

Jarvis as macOS widgets, on the desktop and in Notification Center. So far one widget: **Needs You**, the list of
what is waiting on you, with each item's main button.

Opt-in. Build and install it with `jarvis-widgets install`; `docs/MAC.md` says how to add the widget and what it needs.

## How it is made

A widget is sandboxed: it can't read Jarvis's files and can't run a command. So there are two parts, which share one
folder (the app group `<team>.com.jarvis.widgets`, in `~/Library/Group Containers`):

| Part | What it does |
|---|---|
| `App/` | Jarvis Widgets.app: no window, no Dock icon, kept running by a LaunchAgent. Writes `jarvis-needs list --json` to `needs.json` when Jarvis's state folders change and once a minute, and reloads the widget when the list is different. Runs each press left in `presses/` as `jarvis-needs act <id> <key>`, only for an item and button that are on the list it last wrote. A click on a row, or anywhere else on the widget, opens the app with the item's id; it runs `jarvis-needs show <id>`, which opens where that item lives in Jarvis Chat and changes nothing. |
| `Widget/` | The widget. Shows `needs.json`. A button leaves a file in `presses/` and takes the item off its own copy, so the click shows at once. |
| `Shared/` | The list's shape and the shared folder, used by both. |

`project.yml` is turned into an Xcode project by `xcodegen`; `bin/build-mac` builds and signs it. The team in the
folder's name comes from the signing certificate, which is why the app and the widget must be signed by the same one.

## Adding a widget

Add the view to `Widget/`, list it in `JarvisWidgetBundle`, and have the app write what it shows into the shared
folder. macOS limits how often a widget redraws, so widgets suit things that change by the minute (what needs you,
agents, the next meeting), not live states such as listening or speaking: those stay in the island.

## Releasing a ready-made app

So that nobody needs Xcode, `jarvis-widgets install` downloads a ready-made app when `release.conf` names one, and
builds it otherwise. It only uses the download when the zip's checksum is the one in `release.conf`, the app is
signed by the team named there, and macOS accepts it as notarized.

Making that app is `bin/release-mac`, run by whoever holds the team's Apple Developer account:

1. Once: a **Developer ID Application** certificate in the keychain, and a notary sign-in stored with
   `xcrun notarytool store-credentials jarvis-notary …` (both are spelled out at the top of `bin/release-mac`).
2. `bin/release-mac --check` rehearses without sending anything: it says what is missing and checks what Apple's
   scan looks at (hardened runtime, Apple's timestamp, no debugging entitlement, the widget sandboxed).
3. `bin/release-mac` sends the build to Apple's notary service (an automatic scan that takes minutes, not App Store
   review), staples the answer to the app and zips it. `--publish` also uploads the zip as a GitHub release.
4. It prints four lines for `release.conf`. Commit them through the usual pull request; from then on installs
   download.

The App Store is not an option for this app as it is: the Store requires the whole app to be sandboxed, and the app
has to run `jarvis-needs` from the home folder.

A release changes the app's team, and with it the shared folder's name, so a widget placed from a self-built app has
to be added again after the first downloaded install.

## Not done yet

- No release has been made yet: `release.conf` is empty, so each person still needs Xcode and a certificate.
- `jarvis-kit update` doesn't rebuild it; run `jarvis-widgets install` again after the sources change.
