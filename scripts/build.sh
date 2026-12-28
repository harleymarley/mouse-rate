#!/bin/bash
# Builds "Mouse Rate.app" (Apple silicon + Intel) and MouseRate.dmg.
# Needs a Mac with the Xcode Command Line Tools (xcode-select --install). No Xcode project needed.
#
#   ./scripts/build.sh                 # version 2.1.0
#   VERSION=2.2.0 ./scripts/build.sh
#   TESTING=1 INSTALL=0 ./scripts/build.sh   # a copy for the tests in tests/, never for release
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${VERSION:-2.1.0}"
REPO_URL="${REPO_URL:-https://github.com/harleymarley/mouse-rate}"
SITE_URL="${SITE_URL:-https://mouse.almostperfecttech.com}"
# The Almost Perfect Mac mouse video. "Copy for YouTube" opens it.
VIDEO_URL="${VIDEO_URL:-https://youtu.be/xiBbThhUgvY}"
APP_NAME="Mouse Rate"
EXE="MouseRate"
OUT="build"
# Assemble and sign in a temporary folder outside Desktop/Documents. iCloud Drive and Finder
# add hidden file attributes there, and codesign refuses to sign files that carry them.
WORK="$(mktemp -d "${TMPDIR:-/tmp}/mouserate.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
APP="$WORK/$APP_NAME.app"
SDK="$(xcrun --sdk macosx --show-sdk-path)"

# Mouse Rate must not talk to the network. If anything that could shows up in the code, there is no build.
if grep -rnE "URLSession|NSURLConnection|CFNetwork|import Network|NWConnection|CFSocket|socket\(|import WebKit|WKWebView" Sources; then
  echo "Network code found. Mouse Rate must not talk to the network."; exit 1
fi

rm -rf "$OUT"; mkdir -p "$OUT" "$WORK/src"
cp Sources/*.swift "$WORK/src/"
# stamp version and links into the build copy only
sed -i '' -e "s|static let version = \".*\"|static let version = \"$VERSION\"|" \
          -e "s|static let repoURL = \".*\"|static let repoURL = \"$REPO_URL\"|" \
          -e "s|static let siteURL = \".*\"|static let siteURL = \"$SITE_URL\"|" \
          -e "s|static let videoURL = \".*\"|static let videoURL = \"$VIDEO_URL\"|" \
          -e "s|static let built = \".*\"|static let built = \"$(date '+%B %-d, %Y')\"|" "$WORK/src/AppConfig.swift"
FLAGS=()
if [ "${TESTING:-}" = "1" ]; then FLAGS=(-D TESTING); cp tests/Harness.swift tests/Robot.swift "$WORK/src/"; fi

for ARCH in arm64 x86_64; do
  echo "Compiling for $ARCH"
  swiftc -O -swift-version 5 -parse-as-library -sdk "$SDK" -target "$ARCH-apple-macos13.0" \
    ${FLAGS[@]+"${FLAGS[@]}"} "$WORK"/src/*.swift -o "$WORK/$EXE-$ARCH"
done
lipo -create "$WORK/$EXE-arm64" "$WORK/$EXE-x86_64" -output "$WORK/$EXE"
# The same check on the finished program: which system functions does it call?
if nm -u -arch all "$WORK/$EXE" | grep -E "_(socket|connect|getaddrinfo|sendto)$|URLSession|URLConnection|CFSocket|CFHTTP|CFReadStreamCreateFor|_nw_"; then
  echo "The finished app calls network functions."; exit 1
fi
echo "No network code, in the source or in the finished app."

mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$WORK/$EXE" "$APP/Contents/MacOS/$EXE"
sed "s/__VERSION__/$VERSION/g" Resources/Info.plist > "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns Resources/logo.png Resources/Gabarito.woff2 Resources/OFL.txt "$APP/Contents/Resources/"
cp -R Resources/mouse "$APP/Contents/Resources/mouse"
printf 'APPL????' > "$APP/Contents/PkgInfo"

# Strip hidden attributes (Finder info, quarantine, iCloud) so codesign accepts the bundle.
xattr -cr "$APP"

# Ad-hoc signature (free). Apple silicon needs at least this to run the app.
# To sign with a Developer ID later, set SIGN_ID="Developer ID Application: ..." and notarize.
codesign --force --options runtime --timestamp=none --sign "${SIGN_ID:--}" "$APP"
codesign --verify --verbose "$APP"

# Quit any running copy, then eject any Mouse Rate disk image that's still mounted,
# so an old one can't be opened by mistake.
if [ "${CI:-}" != "true" ]; then
  osascript -e "quit app \"$APP_NAME\"" >/dev/null 2>&1 || true
  pkill -x "$EXE" >/dev/null 2>&1 || true
fi
for VOL in /Volumes/"$APP_NAME"*; do
  [ -d "$VOL" ] && hdiutil detach "$VOL" -force >/dev/null 2>&1 || true
done

# Disk image. Its window shows where to drag the app and how to open it the first time. The picture is
# Resources/dmg/background.tiff, and DS_Store holds the size of the window and where the icons go
# (tests/dmg/layout.py makes it).
STAGE="$WORK/dmg"
mkdir -p "$STAGE"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
if [ -f Resources/dmg/DS_Store ]; then
  cp Resources/dmg/background.tiff "$STAGE/.background.tiff"
  cp Resources/dmg/DS_Store "$STAGE/.DS_Store"
fi
hdiutil create -volname "$APP_NAME" -srcfolder "$STAGE" -fs HFS+ -ov -format UDZO "$OUT/MouseRate.dmg"
(cd "$OUT" && shasum -a 256 MouseRate.dmg | tee MouseRate.dmg.sha256)    # check it with: shasum -c MouseRate.dmg.sha256
cp -R "$APP" "$OUT/"
echo "Done: $OUT/MouseRate.dmg"

# Local builds: replace the copy in Applications with this one and open it.
# (CI sets CI=true and skips this.)
if [ "${CI:-}" != "true" ] && [ "${INSTALL:-1}" = "1" ]; then
  echo "Installing to /Applications"
  rm -rf "/Applications/$APP_NAME.app"
  ditto "$APP" "/Applications/$APP_NAME.app"
  # Tell macOS to forget any older copies so Spotlight and the Dock open this one.
  LSREG=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
  "$LSREG" -f "/Applications/$APP_NAME.app" >/dev/null 2>&1 || true
  # A rebuilt app has a new signature, so the old Input Monitoring entry no longer matches it.
  tccutil reset ListenEvent com.almostperfecttech.mouserate >/dev/null 2>&1 || true
  open "/Applications/$APP_NAME.app"
  echo "Opened /Applications/$APP_NAME.app"
fi
