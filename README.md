# <img src="FinderSweep/Assets.xcassets/AppIcon.appiconset/Icon128.png" width="40" height="40" align="top" alt=""> FinderSweep

FinderSweep is a native macOS menu bar utility that closes Finder windows on demand or on a schedule. It requires macOS 14 Sonoma or later.

## Use FinderSweep

1. Build and run the `FinderSweep` scheme in Xcode. The FinderSweep icon appears in the menu bar.
2. FinderSweep requests Accessibility access when it opens. Follow the macOS prompt to enable FinderSweep under **System Settings → Privacy & Security → Accessibility**. You can also request access again with **Grant Access** in FinderSweep Settings.
3. Left-click the icon to close all Finder windows immediately. Right-click to pause or start automatic closing, open About or Settings, or quit.

Manual closing remains available while automatic closing is paused. Finder stays running and desktop items stay visible.

## Startup and menu bar

- **Open at Login** is on by default. macOS manages the login item, and System Settings may request approval.
- **Hide main window at launch** is on by default. Turn it off to show Settings when FinderSweep launches.
- **Hide menu bar icon** is off by default. With the icon hidden, FinderSweep keeps running. Open FinderSweep again from Finder to show Settings and restore the icon.

## Automatic closing

Choose a mode and an interval in **Settings...**.

| Mode | Behavior |
| --- | --- |
| Per window | Each Finder window has its own countdown starting when FinderSweep first detects it. This is the default. |
| All windows | One repeating countdown closes all open Finder windows at the end of each interval. |

The available intervals are 1, 5, 10, 30 and 60 minutes. The default is 5 minutes. Pausing freezes active countdowns, and changing the mode or interval starts fresh countdowns. FinderSweep remembers your settings across launches.

## Build from source

Open `FinderSweep.xcodeproj` in Xcode 26 or later or run:

```sh
xcodebuild -project FinderSweep.xcodeproj -scheme FinderSweep -configuration Release -derivedDataPath .DerivedData build
```

Open `.DerivedData/Build/Products/Release/FinderSweep.app`. FinderSweep uses the macOS Accessibility API to enumerate Finder windows and press their close buttons. The app runs locally and has no external dependencies.
