#!/bin/sh
# Builds iytm.app for macOS (arm64) into build/: the release binary, its icon
# from assets/icon.png and Info.plist, signed ad hoc. Needs iyi 0.22.0 on
# PATH and Xcode's command line tools.
#
#   dev/macos/bundle.sh
set -eu
cd "$(dirname "$0")/../.."

# The oldest macOS the binary says it runs on; the linker reads it from here.
export MACOSX_DEPLOYMENT_TARGET=13.0
version=$(sed -n 's/.*VERSION = "\(.*\)".*/\1/p' iytm/version.iyi)
app=build/iytm.app

rm -rf "$app" build/iytm.iconset
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" build/iytm.iconset
iyi build --release iytm.iyi -o build/iytm
# iyi leaves the debug information beside the binary; it stays out of the app.
mv build/iytm "$app/Contents/MacOS/iytm"

for side in 16 32 128 256 512; do
  sips -z $side $side assets/icon.png --out "build/iytm.iconset/icon_${side}x${side}.png" > /dev/null
  # The picture is 512 px: there is no sharper one for 512@2x.
  [ $side = 512 ] || sips -z $((side * 2)) $((side * 2)) assets/icon.png --out "build/iytm.iconset/icon_${side}x${side}@2x.png" > /dev/null
done
iconutil -c icns build/iytm.iconset -o "$app/Contents/Resources/iytm.icns"
rm -rf build/iytm.iconset

cp LICENSE THIRD-PARTY.txt "$app/Contents/Resources/"
sed -e "s/@VERSION@/$version/g" -e "s/@MACOS@/$MACOSX_DEPLOYMENT_TARGET/g" dev/macos/Info.plist > "$app/Contents/Info.plist"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "$app ($version)"
