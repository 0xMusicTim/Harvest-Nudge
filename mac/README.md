# Harvest Nudge for Mac

The same Harvest Nudge as on Windows — hourly check-ins, the Idle button, the week view and Friday report, stats,
themes and all five languages — as a small app in the Mac menu bar. It reads and writes the same `data.json` format,
so a data folder can move between a PC and a Mac.

Needs macOS 13 (Ventura) or newer, on Apple Silicon or Intel.

## Install

1. Download **HarvestNudge-mac.zip** from the [Releases page](https://github.com/0xMusicTim/Harvest-Nudge/releases)
   (test builds are under **Mac test build**).
2. Double-click the zip, then drag **Harvest Nudge** into your **Applications** folder.
3. Open it. macOS says it can't verify the app — click **Done** (or **OK**).
4. Open **System Settings → Privacy & Security**, scroll down to the message about Harvest Nudge, and click
   **Open Anyway** (you'll be asked for your password). You only do this once.

The app isn't signed with a paid Apple developer certificate, which is why step 4 is needed. If there's no
**Open Anyway** button, this in Terminal does the same:
`xattr -dr com.apple.quarantine "/Applications/Harvest Nudge.app"`

Harvest Nudge lives in the menu bar — the small clock at the top right of the screen. A filled-in clock means
you're clocked in. **⌃⌥H** (Control-Option-H) switches project or logs time from anywhere.

## Window titles (optional)

Out of the box, check-ins suggest projects from the **app** you had in front (Figma, Premiere, Chrome…).
To let it also use **window titles** (the file or web page you were in), open **Settings → Allow window titles…**
and switch on Harvest Nudge in **System Settings → Privacy & Security → Accessibility**.

After an update you may need to switch it off and on again there — macOS ties the permission to the exact build.

## Your data

Everything stays in `~/Library/Application Support/Harvest Nudge` (Settings → Open data folder). Nothing is sent
anywhere; the only network call is a check for new versions on GitHub.

## Updates

Harvest Nudge checks GitHub every few hours and updates itself. It can only do that from the Applications folder —
if it says "Move Harvest Nudge to your Applications folder", do that and open it again.

## For whoever maintains it

- Source: `mac/Sources/*.swift` (no Xcode project — `mac/build.sh` compiles it with `swiftc`).
- GitHub builds it on every upload to the `mac` folder (`.github/workflows/mac.yml`) and publishes a
  **Mac test build** pre-release. Publishing a normal release (e.g. `v3.4.0`) attaches `HarvestNudge-mac.zip` to it
  automatically after a few minutes; Macs then update themselves.
- Each build also opens every window in every theme and language and keeps pictures of them
  (Actions → the run → Artifacts) — a quick way to spot layout problems.
- Translations are shared with Windows: `tools/tr*.py` → `python3 tools/genlang.py` writes both
  `src/LangData.cs` and `mac/Sources/LangData.swift`.
