# Interspace Light

A light version of the original [Interspace](https://github.com/cnrad/interspace): a fast space switcher for macOS without the screen recording permission and without the animations. It needs only one permission, Accessibility.

Interspace Light is a fork of [cnrad/interspace](https://github.com/cnrad/interspace). The original app has animated transitions (Lightweight, Magnetic, Prism and Stack). To show your windows on the moving screens, it takes pictures of your desktops, so it needs the **Screen & System Audio Recording** permission as well as Accessibility.

This fork removes those transitions and all the screen capture code. What is left needs **Accessibility only**:

- The app never asks for Screen & System Audio Recording, and it cannot capture the screen or system audio.
- It has two transitions: **Instant** (the default) and **macOS Default**.

If you want the animated transitions and you're fine with giving the second permission, use the original project.

## Why

Switching desktops on macOS is slow. The slide animation scales with your display's refresh rate, so on a 120Hz ProMotion display it takes twice as long as at 60Hz: a full second from the swipe until the desktop you landed on is responsive. Your clicks and keys go nowhere until it has settled.

Interspace removes that wait. It follows your fingers, so one swipe can pass several desktops, and a key press in the middle of a switch starts the next one at once instead of being ignored.

## Install

You need macOS 14 or newer and the Xcode Command Line Tools (the installer asks for them if they are missing). The app runs on Apple silicon and Intel.

Build it on your Mac from this repository:

```sh
git clone https://github.com/YOUR_USERNAME/interspace.git ~/.interspace
~/.interspace/scripts/install.sh
```

The script builds the app, makes a signing identity for your Mac, and puts `Interspace.app` in `/Applications`. An app that is built on the Mac it runs on is not stopped by Gatekeeper. To update, run `~/.interspace/scripts/install.sh` again: it pulls this repository and builds again.

Do not install the `Interspace.dmg` from the original project's releases: it is the original app, with the animated transitions and the screen recording permission. This fork has no **Check for Updates…** in its menu, so it never replaces itself with the original.

### Permission

Allow Interspace in System Settings > Privacy & Security > Accessibility, so it can take the swipe before macOS does and tell the Dock to switch spaces. It takes effect at once; no relaunch is needed.

Until Accessibility is allowed, Interspace does nothing and the normal macOS swipe works as before.

Interspace never uses the network.

### Uninstall

```sh
~/.interspace/scripts/uninstall.sh
```

This removes the app, its login item, its Accessibility permission, its settings, its signing identity and the copy of the source.

## Transitions

| Name | What it does |
|---|---|
| Instant | No animation. The next space is there at once. |
| macOS Default | The standard transition. Interspace stays out of the way. |

Everything is in the menu of the menu bar icon, with no separate window:

- **Transition:** Instant or macOS Default.
- **Swipe Sensitivity:** how far a swipe goes for the same finger travel. Set high, one swipe can pass several spaces. It applies to Instant only.
- **Open at Login.**

Opening Interspace again from Spotlight or the Applications folder while it runs opens the same menu.

The macOS keyboard shortcuts for "move left a space" and "move right a space" switch at once too.

## How it works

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
