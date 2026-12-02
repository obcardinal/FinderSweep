# <img src="FinderSweep/Assets.xcassets/AppIcon.appiconset/Icon128.png" width="40" height="40" align="top" alt=""> FinderSweep

FinderSweep is a native macOS menu bar utility that closes Finder windows on demand or on a schedule. It requires macOS 14 Sonoma or later.

<img src="docs/settings.png" width="520" alt="FinderSweep Settings with controls for automatic closing, manual closing, startup, and menu bar visibility.">

## Use FinderSweep

1. Build and run the `FinderSweep` scheme in Xcode. The FinderSweep icon appears in the menu bar.
2. The signed release requests Accessibility access the first time it opens. Follow the macOS prompt to enable FinderSweep under **System Settings → Privacy & Security → Accessibility**. Use **Grant Access** in FinderSweep Settings to request access again or to enable it for a development build.
3. Left-click the icon, press **Control–Option–Command–W**, or click **Close All Finder Windows** in Settings to close the windows immediately. Right-click the menu bar icon to pause or start automatic closing, open About or Settings, or quit.

Change or disable the global keyboard shortcut in Settings. Manual closing remains available while automatic closing is paused. Finder stays running and desktop items stay visible.

## Startup and menu bar

- **Open at Login** is on by default. macOS manages the login item, and System Settings may request approval.
- **Show Settings at launch** is off by default. Turn it on to open Settings when FinderSweep launches.
- **Show menu bar icon** is on by default. FinderSweep keeps running when the icon is hidden. To restore it, reopen FinderSweep from Finder and turn on **Show menu bar icon** in Settings.

## Automatic closing

Choose a mode and an interval in **Settings...**.

| Mode | Behavior |
| --- | --- |
| Per window | Each Finder window has its own countdown starting when FinderSweep first detects it. This is the default. |
| All windows | One repeating countdown closes all open Finder windows at the end of each interval. |

The available intervals are 1, 5, 10, 30 and 60 minutes. The default is 5 minutes. Pausing freezes active countdowns, and changing the mode or interval starts fresh countdowns. FinderSweep remembers your settings across launches.

## Build from source

Open `FinderSweep.xcodeproj` in Xcode 26 or later or build the Debug configuration:

```sh
xcodebuild -project FinderSweep.xcodeproj -scheme FinderSweep -configuration Debug -derivedDataPath .DerivedData build
```

Open `.DerivedData/Build/Products/Debug/FinderSweep.app`. Debug builds use a separate bundle identifier, so their Accessibility settings are independent of the installed app.

The Release configuration uses the project's Developer ID and the same designated signing requirement for every build. Update the installed copy by replacing FinderSweep in Applications with a signed Release build.

FinderSweep uses the macOS Accessibility API to enumerate Finder windows and press their close buttons. The app runs locally and has no external dependencies.
