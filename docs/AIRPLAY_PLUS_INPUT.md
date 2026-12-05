# AirPlay plus input

The end state people want is the one macOS already gives Vision Pro: the Mac on another display, at the display's size, with input that goes back to the Mac. This note is what the public iPhone SDK actually exposes, and what the in-app probe is built to check.

## Mac Virtual Display is not an API

Mac Virtual Display, including the normal, wide, and ultrawide sizes, is a system feature. The public pieces next to it (RemoteImmersiveSpace, Spatial Preview) render from a Mac app or preview documents onto the active virtual display. They are not a "be a virtual display and receive touch" API, and they are not iPhone or CarPlay APIs.

## What an iPhone app can call

| API | What it does | Input back |
| --- | --- | --- |
| `AVRoutePickerView` | System picker for AirPlay routes | No |
| `AVPlayer` external playback | Plays the app's video on the selected route | No. Transport controls stay with the system player |
| `AVAudioSession` route | Reports the current audio port type | No device list, and no touch |
| `UIWindowSceneSessionRoleExternalDisplayNonInteractive` | Full-screen picture on a connected display | Apple names it non-interactive |
| `UISceneAccessory.externalNonInteractive(sceneConfiguration:)` | iOS 27 registration required before that scene is connected | Still non-interactive |
| CarPlay `carTemplateApplication` | Separate role. Templates only | Not an external display |

`AVRoutePickerView`, external playback, and the external-display scene push pixels out. None of them delivers touch, keyboard, or pointer events from the far display into the app. AirPlay Receiver on the Mac is not a developer API.

The iOS 27 change matters: through iOS 26 the system connected `windowExternalDisplayNonInteractive` on its own. Starting with iOS 27 the app receives that scene only after `UIViewController.registerSceneAccessory(_:)` with `UISceneAccessory.externalNonInteractive(sceneConfiguration:)`. The registration returns a `UISceneAccessoryRegistration` whose `isAvailable` reports whether a display is attached. The content is still full-screen and non-interactive.

Dynamic sizing, in the public API, means "the connected screen reports its own bounds, scale, and modes." There is no control that maps onto Vision Pro's normal / wide / ultrawide presets.

## What the probe does

`ProbeView` and `ExternalDisplaySceneDelegate`:

1. Shows `AVRoutePickerView` (`prioritizesVideoDevices = true`).
2. Logs `AVAudioSession` output port types and `AVRouteDetector.multipleRoutesDetected`. Port names are not logged, because those are device names.
3. Logs `AVPlayer.isExternalPlaybackActive` when it changes.
4. Declares `UIWindowSceneSessionRoleExternalDisplayNonInteractive` in `Info.plist`, which is the path the Simulator's External Displays menu and current SDKs use.
5. On connect, logs the scene role, bounds, scale, native scale, and available modes.
6. Installs a root view that logs touch began, touch ended, and hardware presses.
7. Behind `IOS_27_SDK` (off by default), calls `UISceneAccessory.externalNonInteractive(sceneConfiguration:)` and `registerSceneAccessory(_:)`, and logs `isAvailable` and `isEnabled`.

The default build logs whether the `UISceneAccessory` class is present and does not call it, so an SDK older than iOS 27 still compiles.

## How to read a result

- A log line for bounds and scale means a picture surface connected. That is output.
- A log line for touch or press means input arrived. The expected result on an Apple TV and on the Simulator's external display is that those lines never appear.
- `multipleRoutesDetected` is a boolean, not a device list. iOS does not give third-party apps the AirPlay video device list.
- CarPlay does not arrive as this scene. It is a different role and needs the entitlement in `docs/CARPLAY_ENTITLEMENT.md`.

## What remains unproven

This spike was not run on an Apple TV, a Simulator external display, or a car. The conclusion above is from Apple's documentation, not from a device log captured here. If a device log ever shows a touch on the external scene, that would change the conclusion. Until then, input belongs on the phone glass, over the shared VNC session.
