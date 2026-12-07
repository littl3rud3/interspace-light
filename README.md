<p align="center">
  <img src="./assets/readme/hero.svg" width="100%" alt="Interspace Light: switch macOS desktops instantly, with no slide animation and no screen recording. One swipe can jump two spaces and lands in about one frame.">
</p>

Interspace Light is a menu bar app that switches macOS desktops without the slide animation. It follows your fingers, so one swipe can pass several desktops, and a key press in the middle of a switch starts the next one at once instead of being ignored. It needs one permission: **Accessibility**.

It is a fork of [cnrad/interspace](https://github.com/cnrad/interspace) with the animated transitions and all the screen capture code removed.

## Why

<p align="center">
  <img src="./assets/readme/timing.svg" width="100%" alt="On a 120 Hz display the macOS slide takes about one second before the next desktop takes clicks; Interspace Light takes about one frame.">
</p>

The macOS slide animation scales with your display's refresh rate, so on a 120Hz ProMotion display it takes twice as long as at 60Hz: a full second from the swipe until the desktop you landed on is responsive. Your clicks and keys go nowhere until it has settled, and macOS has no setting to change it.

## Light or original?

| | Interspace Light | [Interspace](https://github.com/cnrad/interspace) |
|---|---|---|
| Permissions | Accessibility | Accessibility, Screen & System Audio Recording |
| Transitions | Instant, macOS Default | Instant, macOS Default, Lightweight, Magnetic, Prism, Stack |
| Install | Build from source | DMG download |
| Updates | Run the installer again | Check for Updates… in the menu |

The original takes pictures of your desktops to show your windows on the moving screens, which is why it needs screen recording. Light never asks for it and cannot capture the screen or system audio. If you want the animated transitions, use the original.

## Install

You need macOS 14 or newer and the Xcode Command Line Tools (the installer asks for them if they are missing). Apple silicon and Intel are both supported.

```sh
git clone https://github.com/littl3rud3/interspace-light.git ~/.interspace
~/.interspace/scripts/install.sh
```

The script builds the app, makes a signing identity for your Mac, and puts `Interspace.app` in `/Applications`. An app built on the Mac it runs on is not stopped by Gatekeeper.

Then allow Interspace in **System Settings › Privacy & Security › Accessibility**. It takes effect at once, with no relaunch. Until then Interspace does nothing and the normal macOS swipe works as before.

> [!NOTE]
> Do not install `Interspace.dmg` from the original project's releases: that is the original app, with the animated transitions and the screen recording permission.

**Update:** run `~/.interspace/scripts/install.sh` again. It pulls this repository and builds again. Light has no **Check for Updates…**, so it never replaces itself with the original.

**Uninstall:** run `~/.interspace/scripts/uninstall.sh`. It removes the app, its login item, its Accessibility permission, its settings, its signing identity and the copy of the source.

Interspace never uses the network.

## Settings

Everything is in the menu of the menu bar icon. There is no separate window.

- **Transition:** **Instant** (the default, no animation) or **macOS Default** (the standard slide; Interspace stays out of the way).
- **Swipe Sensitivity:** how far a swipe goes for the same finger travel. Set high, one swipe can pass several spaces. Instant only.
- **Open at Login.**

Opening Interspace again from Spotlight or the Applications folder while it runs opens the same menu. The macOS keyboard shortcuts for "move left a space" and "move right a space" switch at once too.

## How it works

<p align="center">
  <img src="./assets/readme/how-it-works.svg" width="100%" alt="Three steps: an event tap catches the swipe before the Dock sees it, raw finger travel decides how many spaces to go, and one synthetic swipe per space lets the Dock switch in about one frame.">
</p>

Interspace does not change macOS. The Dock still does every space switch.

1. An event tap takes the system's swipe events before the Dock sees them, so the built-in animation never starts.
2. Raw finger positions from the trackpad decide how many spaces the swipe goes.
3. Interspace posts a synthetic swipe for each space, which the Dock completes in about one frame.

Quit Interspace and the normal macOS behaviour is back at once.

## Limits

- **Private macOS behaviour.** The trackpad data, the synthetic swipe and the list of spaces are not public API. A macOS update can break any of them.
- **Not notarized.** Build it from source as above.
- **Mission Control.** A swipe while Mission Control is open is not handled well.

## Development

```sh
scripts/setup-signing.sh   # one time: a local signing identity, so Accessibility survives rebuilds
scripts/bundle.sh          # builds build/Interspace.app
```

The tuning values are in `Sources/Interspace/Config.swift`, with the sensitivity range in `AppSettings.swift` and the instant-switch margin in `TransitionController.swift`.

## Credits

Interspace is by [cnrad](https://github.com/cnrad/interspace). The synthetic swipe and its macOS 27 event format come from [InstantSpaceSwitcher](https://github.com/jurplel/InstantSpaceSwitcher) by jurplel (MIT).

## License

MIT. See [LICENSE](LICENSE).
