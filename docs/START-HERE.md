# Start here

**The path: install Omarchy, then install jarvis-kit.** Jarvis runs on Omarchy (Arch Linux + Hyprland); that's what the
team uses day to day. Step 0 gets Omarchy onto the laptop, then seven steps take you to talking to Jarvis. Do them in
order. Each step says what you should see. If you don't see it, stop there and run `jarvis doctor` (after step 5), or
send a screenshot to whoever set you up.

**You need:** a laptop for Omarchy, a USB stick (8 GB or more) and a paid Claude account. On the team that makes
Jarvis you also need a GitHub account that's in the company's GitHub org.

**Not on the team?** These steps work for you too, with two differences: in step 4 download the kit with
`git clone https://github.com/Revenue-Precision/jarvis-kit ~/Work/jarvis-kit` (no GitHub account needed, so skip step
3), and in step 5 run `./install.sh` as written. Yours is then an *outside install*: nothing is pushed anywhere and
nothing updates by itself ([OUTSIDE-INSTALL.md](OUTSIDE-INSTALL.md)). On the team, add `--team` in step 5:
`./install.sh --team`.

## 0. Install Omarchy

Already on Omarchy? Run `omarchy update`, then go to step 1.

1. Download the Omarchy ISO from [omarchy.org](https://omarchy.org) and write it to the USB stick (the site links a
   writer tool; on a Mac, balenaEtcher works). This wipes the stick.
2. Boot the laptop from the stick (hold the boot-menu key at power-on: often F12, F2 or Esc) and follow the installer.
   It wipes the laptop's disk: back up first. Pick a disk password you'll remember; you type it at every boot.
3. After the first login, connect to Wi-Fi from the Omarchy menu (`SUPER + SPACE`), open a terminal (`SUPER + RETURN`)
   and run `omarchy update`.

**You should see:** the Omarchy desktop with the bar at the top. `SUPER + SPACE` opens the Omarchy menu.

*Coming from a Mac?* Read [start-here-mac.md](start-here-mac.md) alongside this: it maps the Mac habits (shortcuts,
where settings live) onto Omarchy. *Staying on your Mac?* Jarvis runs there too: follow [MAC.md](MAC.md) instead of
this page.

**Typing commands:** a line in a grey box is a command. Copy it, paste it into the terminal with `Ctrl + Shift + V`
(not `Ctrl + V`), and press Enter.

## 1. Open a terminal

Press `SUPER + RETURN` (SUPER is the ⌘ / Windows key).

**You should see:** a window with a blinking cursor.

## 2. Log in to Claude Code

```sh
claude
```

Pick a colour theme, then choose to log in with your Claude account. A browser opens: log in and approve. Type `/exit`
to leave.

**You should see:** Claude's welcome box with your account. If it says `command not found`, install it first, then try again:

```sh
curl -fsSL https://claude.ai/install.sh | bash
```

## 3. Log in to GitHub

```sh
gh auth login
```

Answer: **GitHub.com**, **HTTPS**, **Yes**, **Login with a web browser**. It shows a code: copy it, press Enter, paste
it in the browser.

**You should see:** `✓ Logged in as <your GitHub name>`. If it says `command not found`: `omarchy pkg add github-cli`.

## 4. Download the kit

```sh
gh repo clone Revenue-Precision/jarvis-kit ~/Work/jarvis-kit
```

**You should see:** `Cloning into '/home/<you>/Work/jarvis-kit'...` and then the prompt again. If it says "not found"
and you are on the team, ask to be added to the GitHub org.

## 5. Install

```sh
cd ~/Work/jarvis-kit && ./install.sh
```

It asks two things: your first name, and one line about what you do (for example "Partner: sales, proposals and client
calls"). Everything else is the recommended setup. It may ask for your laptop password to install a few packages and
to build the Jarvis Chat window. Say yes.

**You should see:** a list of green ✓ lines, then Jarvis says "Hello. Jarvis can talk now.", then either **All good.**
or a short numbered list of things to fix. Do those in order (each one says how), then run `jarvis doctor` again.

## 6. Connect Gmail and Calendar

In the browser, go to **claude.ai → Settings → Connectors**, and connect **Gmail** and **Google Calendar** with your work
Google account. This is what the morning brief and meeting alerts read.

**You should see:** both say **Connected**.

## 7. Say hello

Tap `SUPER`, type `Jarvis Chat`, press Enter. (No Jarvis Chat? Type `jarvis` in a terminal instead.) Type:

> Hi. What can you do for me?

**You should see:** an answer within a few seconds. You're set up.

Next, read **[What to say on day one](FIRST-10-MINUTES.md)** (or run `jarvis tips`).

---

**Later on**

| You want to... | Do this |
|---|---|
| Talk instead of type | Hold `SUPER + ALT + V`, speak, let go. Nothing happens? Run `superwhisper` once to finish its setup. |
| Quick one-liners ("open Spotify", "volume up") | `SUPER + ALT + J` |
| Stop it talking (the mute key) | `SUPER + .` (to keep it quiet: say "mute", or `SUPER + SHIFT + H`) |
| Stop everything it's doing | `jarvis pause` (and `jarvis resume`) |
| Check something is broken | `jarvis doctor` |
| An "Update ready" notification | `jarvis apps` installs the new Jarvis Chat (or switcher, swipes); it asks your password once. Close Jarvis Chat and open it again afterwards. |
| Change anything | Ask Jarvis: "make the voice British", "call me Fil", "turn off the afternoon nudge" |

The longer guides: [coming from a Mac](start-here-mac.md) (shortcuts, safety switches, where settings live) and
[getting started](GETTING-STARTED.md) (the quick box vs the chat, agents, voice, when stuck).

**Words you'll see:** *terminal* = the text window where you type commands. *Claude Code* = the Claude that Jarvis runs
on. *repo* = a product's code folder. *agent* = a Claude that works on one repo by itself. *PR* (pull request) = a
proposed code change that a developer reviews before it goes live.
