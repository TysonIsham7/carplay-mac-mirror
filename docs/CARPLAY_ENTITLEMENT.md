# CarPlay video entitlement

This is the candidate path for showing the Mac stream on a CarPlay display. It is not a sanctioned mirroring API, and it is off in the default build.

## What Apple actually allows

CarPlay apps draw through Apple's templates. There is no general third-party mirroring API. `CPWindow` is for navigation apps and is limited to maps. Do not use the navigation entitlement to host a desktop.

The video category (`com.apple.developer.carplay-video`, iOS 27) is the closest fit. Apple's documentation says:

- The entitlement is for video content with an audio component. It is not for audio-only playback.
- A video app has to be designed primarily for video playback.
- A video app has to support AirPlay video.
- Playback of an item marked as video presentation goes through Apple's system player.
- The app is hidden in cars that do not support in-car video.
- From iOS 26.3, this entitlement cannot be combined with other CarPlay entitlements, except where Apple's guide explicitly allows a combination. The video guide says an app whose content works as both audio and video may include the audio and video entitlements so it still appears in cars without in-car video. A remote desktop is not that kind of content.
- People can already AirPlay a video from an iPhone to a car that supports it, while parked, without a CarPlay scene. The entitlement adds a browsing UI on the CarPlay home screen.

WWDC 2026 session 212 ("Rev up your CarPlay app") is the session that introduces the parked video player. The system player is expected to expose transport controls, not a general touch surface that an app can forward to a Mac.

## Why a remote desktop may be rejected

App Review can decide a live Mac desktop is not "video content." That risk is open. This repository does not claim the entitlement will be granted, and it does not ship a provisioning profile.

## What v0 compiles

The default scheme does not define `CARPLAY_VIDEO_SCENE`. `CarPlaySceneDelegate` is not in that build, and `Info.plist` does not declare a CarPlay scene.

The shared scheme `CarPlayMacMirror-CarPlay` uses `Config/Debug-CarPlay.xcconfig`, which:

- sets `CARPLAY_VIDEO_SCENE` and `CARPLAY_PLAYBACK_CONFIG`
- switches `INFOPLIST_FILE` to `CarPlayMacMirror/Info-CarPlay.plist`
- does **not** set `CODE_SIGN_ENTITLEMENTS`

That plist declares `CPTemplateApplicationScene` with delegate `CarPlaySceneDelegate`. The stub installs a `CPListTemplate` with one row. With `CARPLAY_PLAYBACK_CONFIG`, and on an SDK that has the iOS 26.4 CarPlay symbols, the row's `playbackConfiguration` asks for `.video` presentation with duration zero (a live stream). The stub does not draw the framebuffer into a template. CarPlay templates cannot host an arbitrary view.

If that configuration fails to compile because `CPPlaybackConfiguration` is missing, remove `CARPLAY_PLAYBACK_CONFIG` from `Config/Debug-CarPlay.xcconfig` and keep the list stub.

## Steps after Apple grants the entitlement

1. Request the video entitlement at [developer.apple.com/carplay](https://developer.apple.com/carplay) and accept the CarPlay entitlement addendum. Apple reviews the request and, if it agrees, assigns the entitlement to the developer account.
2. On the App ID, enable CarPlay video. Create a provisioning profile that includes it.
3. Uncomment `CODE_SIGN_ENTITLEMENTS = Config/CarPlay.entitlements` in `Config/Debug-CarPlay.xcconfig`. The file sets `com.apple.developer.carplay-video` to true. Uncommenting it before the grant makes signing fail.
4. Select the `CarPlayMacMirror-CarPlay` scheme. The CarPlay Simulator also requires the entitlement, so it will not show the app until the profile contains it.
5. Point the system player at the loopback HLS playlist from the stream harness, or AirPlay that player to the car. Both are unproven here. The playlist is bound to 127.0.0.1 with a per-session token. A head unit that cannot reach loopback on the phone will not be able to open that URL directly; AirPlay from `AVPlayer` is the path that does not require the car to fetch from the phone's loopback interface.

## What this does not do

- It does not forward touch from the car screen. No public API for that was found.
- It does not put the Mac framebuffer in a map template.
- It was not run in the CarPlay Simulator. This environment has no Apple developer account, no entitlement, and no simulator.
