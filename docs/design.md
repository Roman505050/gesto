# Gesto: design

**Intent.** A menu bar app for a MacBook that changes the volume when an index
finger turns in front of the camera, the way some cars do it.
Volume is the first gesture; others come later, so name and logo are neutral.

**Why the camera is not always on.** Its green lamp is wired to the sensor. The
app keeps it off unless there is sound to regulate.

## Behaviour

| State | Icon | Lamp | When |
|---|---|---|---|
| Off | crossed out | off | hotkey, switch in the menu, right click on the icon, or every gesture switched off |
| Waiting | plain | off | silence, or a call |
| Watching | green dot | on | sound has played for over 1 s |
| Gesture | green dot | on | the index finger has made a circle |

- Any sound counts by default. The settings can narrow it to chosen apps
  (Music and Spotify to begin with).
- A busy microphone means a call: pause at once (can be switched off).
- After silence the camera stops in 10 s (5, 10 or 30). Off is immediate.
- Gesture: the index finger circles around its knuckle, whichever way it points.
  Nearly a whole circle one way starts it, without a pause before; rest for
  0.5 s or a lost hand ends it. A turn is 10 % (5–50 %, step 5). Clockwise from
  the user's side is louder.
- Why so: a natural turn is fast, a few circles a second. The finger points every
  way during it, and the camera loses a held pose within a few frames.
- **Nothing of the macOS interface is replaced.** The volume is set through
  CoreAudio in fine steps of 1/64, and the sliders of macOS follow. The app never
  draws an indicator of its own.
- One permission: the camera.
- Hotkey Ctrl+Option+G, can be changed, works in every app.
- Menu: header with the switch, status line, pause with the hotkey shown,
  slider "Один оберт", "Запускати при вході", "Налаштування…", "Вийти з Gesto".
- No Dock icon. No network. Frames never leave the memory of the process.

## Growth

A gesture is a movement of the hand and an action in a file of its own, with a
switch of its own in the settings. The hand points are shared by all.

## Approaches

1. **SwiftPM app, Apple Vision, CoreAudio volume** (chosen): no Xcode needed,
   everything on the device, only the camera permission. macOS is not expected to
   pop up its indicator for it.
2. Volume key events: the native indicator, and the first choice. Dropped:
   recent macOS asks for "System & App Protection Override" for it,
   which is control of the whole Mac: too much for a volume knob.
3. MediaPipe: more ready gestures, a heavy dependency.

## Not in this version

Other gestures, notarization, a drawn volume indicator.

## Known limits

The lamp cannot be off while the camera works. Some apps keep their output open
in silence. HDMI outputs without a volume control ignore the gesture, as they
ignore the keys. With the lid closed there is no camera: the app waits.
