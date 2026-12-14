# CamAdjust

**The webcam controls macOS doesn't give you.** CamAdjust is a menu bar app
for USB (UVC) webcams: brightness, exposure, focus, white balance, zoom,
pan/tilt and more, with named profiles, daily schedules, and automatic
re-application when other apps or sleep reset your camera.

Native Swift, universal binary (Apple Silicon + Intel), macOS 13 or later.

Everything is in one pane: the live preview stays in view on the left with
your profiles under it, and every control your webcam supports is on the
right, grouped into Picture, Color, Exposure, and Focus & Framing.

CamAdjust is an independent, from-scratch replacement for the x86_64-only
Webcam Settings 3.0, with at least the same features. See
[docs/COMPATIBILITY.md](docs/COMPATIBILITY.md) for the behavior and camera
support it matches.

## Install

1. Download `CamAdjust-1.2.zip` from
   [Releases](https://github.com/danielwjohnston/CamAdjust/releases/latest)
   and unzip it.
2. Move `CamAdjust.app` to `/Applications`.
3. Open it. The first time, macOS says it can't verify the developer:
   click **Done**, then go to **System Settings → Privacy & Security**,
   scroll down and click **Open Anyway** next to CamAdjust. (Or run
   `xattr -dr com.apple.quarantine /Applications/CamAdjust.app`.)

The panel opens on first launch; after that, use the camera icon in the
menu bar.

## Build from source

### Requirements

- macOS 13 or later, Apple Silicon or Intel
- Xcode Command Line Tools (`xcode-select --install`)

### Build

    ./build.sh

The app is written to `build/CamAdjust.app`. Move it to `/Applications`
and open it. The panel opens on first launch; after that, use the camera
icon in the menu bar.

## Features

| Feature | Webcam Settings 3.0 | CamAdjust |
|---|---|---|
| Brightness, contrast, hue, saturation, sharpness, gamma, backlight, gain | Yes | Yes |
| White balance temperature + auto | Yes | Yes |
| White balance U/V + auto | Yes | Yes |
| Hue auto | No | Yes |
| Power line frequency (Disabled / 50 / 60 / Auto) | Yes | Yes, limited to what the camera supports |
| Auto-exposure mode (Manual / Auto / Shutter / Aperture priority) | Yes | Yes, limited to the camera's supported modes |
| Exposure time, focus + auto focus, zoom | Yes | Yes |
| Aperture (iris) | Relative −/+ | Relative −/+ and absolute slider |
| Pan / tilt | Yes | Absolute sliders; Logitech motor −/+ pad and reset |
| Logitech LED (Auto / On / Off) | Yes | Yes, same model list |
| Exposure "knob" cameras (LifeCam, Creative, HP) | Yes | Yes |
| LifeCam Studio stepped zoom | Yes | Yes |
| Sliders with −/+ step buttons and value field | Yes | Yes, stepped by the camera's resolution |
| Reset a single control to its default | No | Yes |
| Settings the camera refuses to change shown as read-only | No | Yes |
| Controls greyed out while their auto mode is on | Partly | Yes |
| Video format and FPS | Yes | Yes |
| Named profiles per camera, Camera Default, save/update/delete | Yes | Yes |
| Load profile at start | Yes | Yes, also when the camera is plugged in |
| Apply a profile from Shortcuts, Stream Deck or a script | No | Yes |
| Daily profile schedules | Yes | Yes, with per-schedule on/off |
| iPhone as a camera (preview, Center Stage, video effects) | No | Yes |
| Live preview while you adjust | No | Yes, can be turned off |
| Read auto values interval | Yes | Yes |
| Write settings back interval (for apps that reset the camera) | Yes | Yes |
| Re-apply after sleep/wake | Restarts timers | Restarts timers and rewrites settings |
| USB hot-plug | Yes | Yes |
| Apply profiles and set the LED from the menu bar | No | Yes |
| Colour or black-and-white icon, hide icon, launch at login | Yes | Yes |
| Noise reduction (CoreMediaIO, Apple built-in cameras only) | Yes | No, see below |
| Licence, purchase and update check | Yes | Not needed |

## How it talks to the camera

UVC requests go through each camera's VideoControl interface (class 14,
subclass 1) using the IOKit `IOUSBInterfaceInterface` user client. The
interface is never opened, so this works while macOS's UVC driver is using
the camera. If a camera stops responding, the app wakes it and retries once.

Tested on macOS 27 with a Razer Kiyo and the Apple Thunderbolt Display
FaceTime HD camera: controls are discovered, profiles, Camera Default and
write-back restore values correctly, and schedules compute the right times.

Not tested on hardware: Logitech LED and motor commands, exposure-knob and
LifeCam quirks (no such cameras were available), USB hot-plug, and
sleep/wake.

## Not included

- **Noise reduction.** The original reached this through CoreMediaIO, only
  for Apple's built-in (non-USB) cameras. Current macOS no longer exposes
  those controls for built-in cameras.

## iPhone cameras

An iPhone that works as a Mac webcam (Continuity Camera) appears in the
Webcam menu, along with its Desk View. You can preview it, switch Center
Stage, and open macOS's panel for Portrait and Studio Light.

macOS doesn't let apps change an iPhone camera's brightness, color, exposure
or focus, so there are no sliders, profiles or schedules for it. To use the
iPhone in a video call, pick it in that app's own camera menu.

## Shortcuts, Stream Deck and scripts

Open a link to apply a profile without opening the panel:

    open -g "camadjust://apply?profile=Evening&camera=Razer%20Kiyo"

- **Copy Link for Shortcuts** in a profile's ••• menu gives you its link. In
  Shortcuts, use the Open URLs action; on a Stream Deck, use the Website
  action.
- Leave out `camera` to apply the profile to every connected webcam that has
  one by that name. `Camera Default` works as a profile name too.
- Names ignore upper and lower case. Write spaces as `%20`.
- If nothing matches, CamAdjust beeps and changes nothing.

## Tips

- The live preview shows the picture as other people see it, not mirrored.
  macOS asks for camera access the first time; every other feature works
  without it. The video button above the preview turns it off,
  and the camera stops whenever the panel isn't visible.
- If the menu bar icon is hidden, open CamAdjust again from Finder or
  Spotlight to show the panel.
- Double-click a control's name to reset just that control, or right-click it
  to see its default first. Reset to Default resets everything.
- Click a profile to apply it. The checkmark shows which profile matches the
  current settings. The ••• menu on each profile updates or deletes it,
  applies it at start, or schedules it daily.

## Acknowledgements

CamAdjust exists because of **Webcam Settings** by
[Mactaris](https://mactaris.blogspot.com/) (Liang-Hsin Chen), a long-running
Mac App Store utility for UVC webcams (available since at least 2012). The
Mactaris blog documents its history, for example
[2.2](https://mactaris.blogspot.com/2013/12/webcam-settings-22-on-mac-app-store.html),
which added Logitech LED control, and
[2.3](https://mactaris.blogspot.com/2014/02/webcam-settings-23-on-mac-app-store.html),
which added Update Profile. Mactaris also makes Sight Control, Orbit
Command and iVision. If the original still works for you, consider
[buying it on the Mac App Store](https://apps.apple.com/app/webcam-settings/id533696630).

CamAdjust is an independent project. It is not affiliated with, endorsed
by, or derived from code or assets of Mactaris. "Webcam Settings" is
Mactaris's product name and is used here only to describe compatibility.

## Distribution

Release builds are ad-hoc signed, not notarized: there is no paid Apple
Developer ID behind this project. macOS asks you to approve the app once
(see Install). To ship a notarized build, sign with a Developer ID
certificate, add the `com.apple.security.device.camera` entitlement (the
live preview needs it under the hardened runtime), and notarize with
`notarytool`.
