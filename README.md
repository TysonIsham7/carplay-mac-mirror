# CarPlay Mac Mirror

v0 prototype. The phone connects to a Mac with Screen Sharing (VNC over a tailnet), shows the framebuffer, and can re-encode that picture for `AVPlayer` and AirPlay. The same process is the trackpad and keyboard. One phone session feeds every surface.

Parked or charging only. This is not a driving interface.

## What v0 actually does

1. **VNC client.** An iPhone and iPad app links [RoyalVNCKit](https://github.com/royalapplications/royalvnc) 1.1.0. You save a Mac by host name, port, and account. The password and a per-Mac 32-byte pairing key go in the Keychain. The host list does not contain the password. Connect, shared session, 24-bit framebuffer, pointer, wheel, and key events.
2. **Stream harness.** VideoToolbox H.264 (baseline, no frame reordering, about 15 fps, long edge capped at 1280) into short MPEG-TS segments. A loopback HTTP server on `127.0.0.1` serves a live playlist with a one-time path token. `AVPlayer` plays it, including a system AirPlay route button aimed at video devices. Each encoded frame is stamped `t=<milliseconds since 1970>`. The harness also shows the player's program-date lag, which includes the player's own buffer. A test pattern runs with no Mac connected.
3. **One app, one session.** Watch (the picture, tap to click), Glass (trackpad and keyboard, no picture), Stream, and Probe. Home-indicator and app-switcher gestures are not forwarded. Input stops when the scene resigns active. iOS will suspend a backgrounded app, so the stream and the glass cannot be two apps.
4. **CarPlay video scene, off by default.** `CARPLAY_VIDEO_SCENE` compiles a `CPTemplateApplicationScene` stub. The default scheme does not set the flag and does not declare a CarPlay scene. See [docs/CARPLAY_ENTITLEMENT.md](docs/CARPLAY_ENTITLEMENT.md).
5. **Car-browser fallback.** `tesla/web/index.html` plus `scripts/tesla-websockify.sh`. noVNC is downloaded, not vendored. The script refuses private LAN hosts. See [docs/TESLA_BROWSER.md](docs/TESLA_BROWSER.md).
6. **AirPlay-plus-input probe.** Route picker, audio port types, external-playback flag, external-display scene size and scale, and any touch or press that arrives. The iOS 27 `registerSceneAccessory` call is behind `IOS_27_SDK`, off by default. See [docs/AIRPLAY_PLUS_INPUT.md](docs/AIRPLAY_PLUS_INPUT.md).

`swift test` covers the portable core: address classes, Keychain-shaped secret separation, letterboxing, trackpad clamping, edge gestures, the MPEG-TS packet layout, the playlist, and the token check. It does not encode video and it does not open a socket to a Mac.

## What is unproven

These are open, not solved:

- There is still no sanctioned way to put an arbitrary Mac desktop on CarPlay. The video entitlement is the candidate, and App Review can reject a desktop as "not video content."
- The system video player is view-only as far as the public API shows. Touch on the car screen is not forwarded. The external-display role is named non-interactive. AirPlay does not return touch.
- Whether a map template could host a desktop was not pursued. That would be the wrong entitlement.
- Glass-to-glass latency has not been measured. The budget people should expect, until a device says otherwise, is roughly: VNC 60–150 ms, encode 10–20 ms, low-latency HLS on the order of 1–3 s (AirPlay often 200–500 ms), display decode 30–50 ms. That is a glanceable picture, not a cursor you would drive from the car glass. The playlist pretends to be low-latency HLS: each part is a whole short segment, not a byte-range partial of a growing file. Players that insist on partial segments will fall back to the segment duration.
- The MPEG-TS muxer is checked for 188-byte alignment and table packet IDs. It has not been decoded by AVPlayer in this environment. The first device run may need a mux fix.
- Mac Virtual Display on Vision Pro is a system feature. The public iPhone APIs do not offer its sizes or its input path. The probe exists to confirm that on hardware.
- The per-Mac pairing key is generated and stored. v0 does not seal a second channel with it. Pointer and keys ride the VNC session, which should itself run inside the tailnet. The encrypted datagram channel from the trackpad prototype was not copied into this app.
- The car-browser page was not opened in a car. Websockify's websocket path can differ by build.

## Entitlements

The default build has an empty entitlement set. No team id is committed.

`com.apple.developer.carplay-video` lives in `Config/CarPlay.entitlements` and is not applied until that line is uncommented in `Config/Debug-CarPlay.xcconfig`. Uncommenting it before Apple grants the entitlement makes signing fail. The CarPlay Simulator needs the entitlement too, so it cannot be used to demo the scene today.

`IOS_27_SDK` is separate. Turn it on only with an SDK that contains `UISceneAccessory.externalNonInteractive(sceneConfiguration:)`.

## What could not be tested here

This environment is Linux. It has no Xcode, no iOS Simulator, no Apple TV, no CarPlay entitlement, and no Mac Screen Sharing peer. `swift test` is the run that happened. The app target was not compiled. RoyalVNCKit was not fetched. VideoToolbox, `AVPlayer`, AirPlay, the external-display scene, and the CarPlay stub were not executed.

## Setup

Xcode 16 or newer, iOS 17 deployment. The CarPlay playback symbols used by the optional scheme need an SDK that includes them (iOS 26.4 and later). The external-display accessory call needs the iOS 27 SDK.

On the Mac: Screen Sharing on, a VNC password or account password set, and a tailnet (or other) host name the phone can resolve. Port 5900 unless you changed it.

```sh
swift test
open CarPlayMacMirror.xcodeproj
```

The default scheme is `CarPlayMacMirror`. Do not set a signing team in the repo. Pick one locally if you run on a device. `CarPlayMacMirror-CarPlay` compiles the stub and will not appear on a car until the entitlement exists.

RoyalVNCKit is a dynamic library. The first resolve needs network. It is pinned to tag 1.1.0. That tag's own manifest depends on a CryptoSwift branch; that is upstream, not something this repo vendors.

## Layout

Phone scene and, when a display connects, the external-display scene share `SessionHub`. The VNC connection lives in one bridge. Watch, glass, the encoder, and the probe all talk to that bridge.

Picture, when the harness is running: Mac framebuffer, VNC, decode on the phone, H.264, loopback playlist or AirPlay, then whatever display accepted the route. Input: phone glass, VNC pointer and key events, Mac. The car does not start this. The phone has to be present.

## Security

- Passwords and pairing keys: Keychain item service `app.carplaymacmirror.credentials`, after first unlock, this device only. No access group, because that needs a team id.
- Host list: Application Support JSON. No password field.
- HLS: loopback only (`acceptLocalOnly` plus a remote-address check). The token is compared in constant time and is not written into the playlist body. A wrong token is a 404. The token lives in memory for the session.
- No cloud relay is built here.
- The car-browser helper refuses RFC 1918, loopback, and link-local targets.

## Tests

```sh
swift test
```

The GitHub workflow runs that on Ubuntu. It does not build the iOS app.

## Device test list

Do this parked. Nothing here was run on a device.

1. Create a Simulator or device build with the default scheme. Confirm it launches, the CarPlay scene is absent, and adding a Mac does not put the password in the host JSON (the file is under Application Support `app.carplaymacmirror/hosts.json`).
2. Connect to a Mac over its tailnet name, port 5900, with Screen Sharing on. Confirm the picture appears, a tap clicks, and a disconnect comes back cleanly.
3. Switch to Glass. Move one finger, tap, two-finger tap, two-finger scroll, long-press drag, and type, including ⌘. Swipe up from the bottom edge and confirm the Mac pointer does not move. Leave the app and confirm input stops.
4. Start the stream on the test pattern first. Confirm `AVPlayer` shows the pattern, the `t=` stamp is visible, and the lag line moves once a segment has a program date. Then switch the source to Mac frames and repeat.
5. AirPlay the player to an Apple TV. Compare the burned-in `t=` value with the phone clock, and read the on-screen lag. Write down both. That is the first real latency number.
6. Open the Probe tab. Tap Log routes and confirm the log has port types and `multipleRoutesDetected`, and no Apple TV name. Use the route button. In the Simulator, choose External Displays and confirm a log line with bounds, scale, and modes. Confirm no "external touch" line appears when you touch the external window. Touch the phone and confirm those touches are not described as external.
7. With an iOS 27 SDK only, add `IOS_27_SDK` to the active compilation conditions, rebuild, tap Register accessory, and read `available` / `enabled`.
8. Car browser, still parked: `scripts/fetch-novnc.sh`, then `scripts/tesla-websockify.sh <dns-name> 5900`, then publish `127.0.0.1:6080` with a tailnet HTTPS name. Open that name in the car browser. Confirm a private LAN URL is refused by the script and by the page. Type with the on-screen keys. Use the phone glass at the same time.
9. Do not expect the CarPlay Simulator to list the app. That needs the video entitlement. The steps are in `docs/CARPLAY_ENTITLEMENT.md`.

## Sibling projects

The VNC session shape and the glass trackpad were designed by reading the TailRemote and iphone-trackpad-mode repositories on this GitHub account. Those trees were not modified, and their files were not copied into this one.

## License

MIT. See `LICENSE`. RoyalVNCKit and noVNC keep their own licenses. See `THIRD_PARTY_NOTICES.md`.
