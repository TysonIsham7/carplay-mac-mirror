# Car browser fallback

Some cars have no app store and do not accept sideloading. The in-car browser, available in Park, is the interactive path that does not need an Apple entitlement. Reports from the field say that browser blocks private LAN addresses, so the page has to be reached by a DNS name: a tailnet name or a tunnel. A `192.168.*`, `10.*`, `172.16.*`, or loopback URL is the wrong target.

This repository does not vendor noVNC. `scripts/fetch-novnc.sh` downloads noVNC 1.5.0 (MPL-2.0) into `tesla/web/vendor`, which is gitignored.

## On the Mac

Screen Sharing must be on, and the account must allow VNC viewers. Tailscale (or another tunnel) provides the name the car will open.

```sh
scripts/fetch-novnc.sh
scripts/tesla-websockify.sh mac.example.ts.net 5900
```

`tesla-websockify.sh` listens on `127.0.0.1:6080` only. Publish that port with the tailnet's HTTPS front, for example:

```sh
tailscale serve --bg --https=443 http://127.0.0.1:6080
```

Use the HTTPS name `tailscale serve` prints. Do not hand the car a private LAN address. Do not commit that name if it identifies a machine; it is local configuration, not source.

The script refuses a host that `HostAddress` classifies as loopback, link-local, or RFC 1918. A carrier-grade numeric address is allowed with a warning, because the phone can use one, but the car browser may still block it. Prefer a DNS name.

## In the car

Park. Open the HTTPS tailnet name. The page is `tesla/web/index.html`.

- The websocket defaults to the same host the page was loaded from, so the car does not need a typed LAN address.
- The password is typed into the page and kept in memory for that connection. It is not written to disk by this page.
- The on-screen keyboard calls noVNC's `sendKey`. The car's own keyboard does not type into the remote desktop.
- If `vendor/novnc/core/rfb.js` is missing, the page explains how to fetch it and does not invent a second VNC stack.

## Phone

Leave this app in Glass mode. The trackpad and keyboard on the phone are the input the car screen does not have. They ride the phone's own VNC session to the Mac. The car page is a second viewer of Screen Sharing (`isShared` is true on the phone client, so it should not kick the console session). Two viewers will both receive the framebuffer. That is the point of the fallback, and it is untested in a car.

## What was not tested

This environment has no car browser and no tailnet. The page was not opened in a vehicle. Websockify's websocket path varies by build; if the default URL does not connect, try the origin root and `/websockify`.
