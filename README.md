<p align="center"><img src="docs/images/hero.svg" alt="Gesto: a finger turns, the volume follows" width="960"></p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-15%2B-3b4270" alt="macOS 15+">
  <img src="https://img.shields.io/badge/Swift-6-f05138" alt="Swift 6">
  <img src="https://img.shields.io/badge/dependencies-0-2ea56b" alt="Dependencies: 0">
  <img src="https://img.shields.io/badge/network-none-2ea56b" alt="Network code: none">
</p>

**Gesto** lives in the menu bar of your MacBook and changes the volume when you circle a finger in the air, the way some cars do it. No keys, no mouse, no looking away from what you are doing.

- ↻ Clockwise is **louder**, ↺ counter-clockwise is **quieter**.
- Point the finger up, sideways or at the screen, it does not matter. The first circle starts the gesture.
- The volume sliders of macOS follow. Gesto draws nothing over the interface.

## The camera is not always on

No app can switch off the green light next to the camera. So Gesto keeps the camera itself off unless there is something to turn up or down.

| State | When | Icon | Camera light |
|---|---|---|---|
| **Paused** | you pressed <kbd>⌃</kbd><kbd>⌥</kbd><kbd>G</kbd> or right-clicked the icon | crossed-out palm | off |
| **Waiting** | nothing plays, or you are on a call | palm | off |
| **Watching** | sound has played for over a second | palm with a green dot | on |

After 10 seconds of silence the camera goes off again. Pausing turns it off at once.

## Privacy

- **One permission: the camera.** Gesto never asks to control your Mac.
- Apple Vision finds your hand on the Mac itself. Frames are never stored.
- There is no network code at all.

## Install

You need a MacBook with a built-in camera, macOS 15 or later, and the Command Line Tools (`xcode-select --install`). Xcode is not needed.

```bash
git clone https://github.com/Roman505050/gesto.git
cd gesto
scripts/build-app.sh
ditto dist/Gesto.app /Applications/Gesto.app
open /Applications/Gesto.app
```

Play some music, allow the camera, and turn your finger.

<details>
<summary><b>The camera stays off after an update</b></summary>

Quit Gesto before you update it. Without a certificate every build gets a new signature, and the old permission may stay ticked but no longer work. Reset it, then allow the camera again:

```bash
tccutil reset Camera local.gesto
```

To avoid this, sign with a certificate of your own: `GESTO_SIGN_IDENTITY="name" scripts/build-app.sh`.
</details>

<details>
<summary><b>A bright frame appears around the screen in the dark</b></summary>

That is Edge Light, a feature of macOS that apps cannot turn off. While the frame is on, open the camera menu in the menu bar, click the arrow next to Edge Light, turn off its automatic start, and then turn off Edge Light itself.
</details>

## Settings

| Setting | Choices | Default |
|---|---|---|
| Volume per turn | 5–50 % | 10 % |
| Watch when | any sound plays, or only chosen apps | any sound |
| Camera off after silence | 5, 10 or 30 s | 10 s |
| Pause while the microphone is in use | on, off | on |
| Pause shortcut | any combination with ⌃, ⌥ or ⌘ | ⌃⌥G |
| Open at login | on, off | off |

## How it works

> **Is anything playing?** → camera at 15–30 fps → Apple Vision finds the hand → angle around the knuckle → **volume in steps of 1/64**

A turning finger is fast: a few circles a second. It points every way during a circle and blurs in the frame, so waiting for a certain pose does not work.

Gesto follows the **direction from the knuckle to the fingertip** instead, and adds up the angles. A misread frame goes there and back again, and cancels itself out.

The other decisions are in [docs/design.md](docs/design.md).

## Add a gesture

Volume is only the first one. To add another:

1. Write a class that implements `Gesture` in `Sources/Gesto/Gestures/`. Use [`TwirlGesture.swift`](Sources/Gesto/Gestures/TwirlGesture.swift) as a model.
2. Give it a switch: a property in `SettingsStore.swift` and a row in `SettingsView.swift`.
3. Add a line to the `gestures` list in `AppState.swift`: the gesture, its action and its switch.

Run the tests with `scripts/test.sh`.

## Limits

- The interface of the app is in Ukrainian for now.
- The camera and hand tracking use some battery while sound plays.
- Many HDMI monitors do not let a Mac set their volume. The gesture then does nothing.
- With the lid closed there is no camera, so Gesto waits.

## License

[MIT](LICENSE)
