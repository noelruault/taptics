# Taptics

Taptics is a small macOS menu bar app that lets you arrange windows and press buttons without reaching for the pointer. It adds trackpad gestures, window layouts, a hyper key, key swaps and keyboard clicking, all in one settings window.

It is free, open source, never connects to the network and collects nothing. It is an independent project and is not affiliated with Apple.

## What it does

- **Window layouts.** Send the front window to a half, quarter, third, fourth or sixth of the screen, fill the screen, centre it, grow it or shrink it. Tile or stack all windows of an app, move a window to another screen, and put a window back where it was.
- **Trackpad gestures.** Tap or swipe with three, four or five fingers, tap a corner of the trackpad, or rest one finger and tap beside it.
- **Hold keys.** Turn a modifier such as Right Command into a hyper key that presses several modifiers at once, or into a layer where H J K L are arrows. The same key can type something else, such as Escape, when you press it on its own.
- **Swapped keys.** Make one key type another, or let Shift and Delete erase forward.
- **Keyboard clicking.** Show a short label over everything clickable in the front window and the menu bar, then type a label to click it. Escape cancels.

A shortcut or a gesture can run any layout, start keyboard clicking, or press other keys for you.

## Install

Taptics needs macOS 14 or later.

```sh
brew install noelruault/tap/taptics
taptics
```

The first command builds the app from source, which takes a minute or so. The second one opens it. Look for the hand icon in the menu bar. To open it at login, add it under System Settings > General > Login Items.

## Permissions

- **Control of the Mac** is required, to read and change key presses, to find the buttons it can click, and to move windows. Nothing works without it, and Taptics starts by itself as soon as you allow it. The Taptics window opens on the first start: click "Open the list", which goes to System Settings > Privacy & Security, then:
  - **macOS 27.3 or later**, where the page is called System & App Protection Override: press **+**, choose Taptics (its "Show Taptics in Finder" button shows where it is), choose **Override System Protections** and not Choose Apps, press **OK** on each item, then **Allow**. macOS words this as control of your entire Mac. It has no smaller permission for an app that moves the windows of every other app.
  - **Older versions**, where the page is called Accessibility or Device Control and Data Access: switch Taptics on.
- **Input Monitoring** covers apps that only watch the keyboard. The permission above normally includes what Taptics does. If macOS asks for Input Monitoring as well, it is for the same key presses.

Key presses are handled in memory and never stored or sent anywhere.

The Homebrew build is signed ad hoc, which means without a paid Apple developer certificate. macOS ties a permission to the exact code of such an app, so every new version counts as a different one. After an upgrade, if Taptics waits for permission again, remove it from the same list and allow it once more.

## Private framework

Trackpad gestures use MultitouchSupport, a private Apple framework, because macOS has no public way to read finger positions outside an app's own windows. An app that does this cannot be in the App Store, and a macOS update could break the gestures. The rest of the app does not depend on it.

## First steps

These shortcuts work from the start, and you can change or remove all of them:

| Keys | Action |
|---|---|
| ⌃⌥⌘ and an arrow | Half of the screen on that side |
| ⌃⌥⌘F, or a four-finger tap | Fill the screen |
| ⌃⌥⌘Z | Put the window back |
| ⌃⌥⌘Space | Label everything clickable |

Ordinary typing does not change until you add a hold key or a swapped key under Settings > Keys. A good first one is Right Command as ⌃⌥⌘, which makes every shortcut above a two-key press.

## Good to know

- macOS keeps acting on its own swipes, such as the one that opens Mission Control. The settings mark every swipe that macOS also uses. Turn that one off in System Settings under Trackpad, or use a tap, which never clashes.
- Two-finger taps and swipes are not offered, because macOS uses them for secondary click and scrolling. Gestures on a mouse are not supported.
- Caps Lock cannot be a hold key.
- macOS hides key presses from other apps while you type in a password field, so shortcuts pause there.
- Keyboard clicking finds what an app describes to macOS for accessibility. Some apps describe little or nothing.
- `taptics --check 5` lists your trackpads and counts readings for five seconds, which shows whether gestures can work on your Mac.

## Build from source

You need Xcode or its Command Line Tools with Swift 6. There are no other dependencies.

```sh
git clone https://github.com/noelruault/taptics
cd taptics
swift test
swift build -c release
scripts/bundle.sh .
open Taptics.app
```

The code has two parts. `TapticsCore` decides what every key press, finger movement and window should do, and has no access to the system, so it can be tested without a trackpad or any permission. `taptics` connects it to macOS.

## License

[MIT](LICENSE)
