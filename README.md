# CanvasBar

A macOS menu bar app that shows your Canvas assignments due today, with a quick notes list.

- **Menu bar count** of what's left today
- **Coming Up** shows the next 7 days, folded into one line
- **Overdue** keeps unchecked assignments for two days after they were due
- **Streak** counts the days in a row without a missed assignment
- **Reminders** 1 to 6 hours before a deadline (optional)
- **⌃⌥C** opens it from any app (optional)

Canvas's calendar feed doesn't say what you've submitted, so check assignments off as you finish them.

Requires macOS 14 Sonoma or later.

## Setup

1. In Canvas, open **Calendar** and click **Calendar Feed** in the right sidebar. Copy the link.
2. Click the school logo in the menu bar, open Settings (⌘,), go to **Assignments**, paste the link, and click **Connect**.

Pick your school's logo for the menu bar in Settings → Menu Bar (Washington, Stanford,
Berkeley, UCLA, Michigan, Harvard, MIT, Yale), in color or monochrome.

Notes, check marks, and your streak are saved to
`~/Library/Containers/com.adikasar.CanvasBar/Data/Library/Application Support/CanvasBar/CanvasBar.json`
(Settings → General → Show in Finder).

## Building

- **Develop:** open `CanvasBar.xcodeproj` in Xcode and press ⌘R.
- **Add a school logo:** put a transparent PNG at `scripts/logo-sources/<id>.png`, add a line for it in
  `scripts/make_logos.sh`, run that script, then add a matching case to `SchoolLogo.swift`.
- **Package for sharing:** `./scripts/package.sh` writes `build/dist/CanvasBar.dmg` and `CanvasBar.zip`.

## Installing a shared copy

The app isn't notarized by Apple, so macOS blocks it the first time:

1. Drag **CanvasBar** into **Applications** and open it. macOS says it can't verify the app. Click **Done**.
2. Open **System Settings → Privacy & Security**, scroll down, and click **Open Anyway** next to CanvasBar.
