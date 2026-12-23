# Crossmount design system: native macOS

Owner decision, 21 Nov 2026: Crossmount uses the native macOS look, following the Macloving Mac UI
guide (`macloving-mac-ui.md`, main-window profile, Settings and sidebar profiles). This replaces
the earlier custom "Interchange" look (Overpass fonts, transit-sign palette, custom controls).

Every metric and colour role lives in `Crossmount/Design/Theme.swift`. Views never use literals.

## Main window (Disks)

- `.windowStyle(.hiddenTitleBar)`; the window background is `NSVisualEffectView` (`.sidebar`,
  `.behindWindow`, `.followsWindowActiveState`).
- No sidebar (the app has nothing to navigate), so the window has a 28 pt strip for the traffic
  lights above one opaque container (`controlBackgroundColor`, 12 pt continuous corners, 12 pt
  margins left, right and bottom, a 2% shadow).
- The container starts with the top bar: "Disks" (`.headline`) and a subtitle with the count and
  how many disks need attention (`.subheadline`), a flexible spacer, then one glass capsule group
  (36 pt) with Eject All and Settings. No main action in the bar: each disk has its own.
- Disk rows: an SF Symbol in a 32 pt column; the name (`.title3` semibold) and facts
  (`.subheadline`, secondary); a state badge (symbol + word, tinted green, accent, red or
  secondary, so state never depends on colour alone); a native linear progress bar for space used
  with the free space beside it; callouts for the read-write offer and safety advice; native
  bordered buttons (Mount Read-Write or a first mount is `.borderedProminent`); a segmented
  "Next time" picker. Rows are separated by dividers inset to the text column. Every row has a
  context menu with the same actions and symbols.
- Callouts (offer, safety advice, notices, extension off) are a flat `quaternaryLabelColor` fill at
  60%, 10 pt corners, never glass inside the container.
- The empty state is `ContentUnavailableView`. The health check is a native sheet.

## Type

The system font in four sizes only: 11 pt `.subheadline`, 13 pt `.body` / `.headline`,
15 pt `.title3`, 22 pt `.title` (icons only here). No bundled fonts.

## Colour

System colours and the user's accent; nothing is tinted. Roles: window `windowBackgroundColor`,
container `controlBackgroundColor`, hairlines `separatorColor`, hover fills `quaternaryLabelColor`,
status `systemGreen` (read-write, healthy), `systemOrange` (look at, extension off), `systemRed`
(read-only for safety, problems).

## Symbols

The same SF Symbol for the same action everywhere: Mount Read-Write `pencil`, Mount Read-Only
`lock`, Eject `eject`, Check Health `stethoscope`, Show in Finder `folder`, Settings `gearshape`,
the extension `puzzlepiece.extension`, a disk `externaldrive.fill`.

## Settings

The Macloving Settings layout: a 200 pt category sidebar (General, Disks, Extension) with a working
search field (Return opens the first match, Esc clears, "No settings match" when empty), compact
rows (13 pt labels, 14 pt symbols in an 18 pt column, 8 pt gap, 28 pt rows, 8 pt selection
corners, 12 pt inset), a leading 15 pt page title, and grouped native `Form` controls. The window
keeps a fixed 720 × 500 size, so switching pages never resizes it.

## Onboarding

`MaclovingOnboarding` with the template's native `OnboardingStyle()`. The pages' content is
unchanged; the look changed from the custom style the owner approved for 1.0.0, so the pages need
the owner's review again before the next release.

## Menu bar

A standard menu with the Crossmount mark as a template image.
