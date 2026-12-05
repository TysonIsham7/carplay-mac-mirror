# Third-party notices

## RoyalVNCKit

The iOS app links RoyalVNCKit 1.1.0 from <https://github.com/royalapplications/royalvnc>. That project is MIT licensed. Its copyright stays with its authors. This repository does not copy RoyalVNCKit's source; Swift Package Manager fetches the tagged release when the Xcode project is resolved.

## noVNC

The car-browser page can load noVNC 1.5.0 from <https://github.com/novnc/noVNC>. noVNC is MPL-2.0. It is not committed here. `scripts/fetch-novnc.sh` downloads that tag into `tesla/web/vendor`, which is gitignored.

## websockify

`scripts/tesla-websockify.sh` shells out to a websockify binary the operator installs. This repository does not vendor it.
