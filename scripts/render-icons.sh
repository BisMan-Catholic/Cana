#!/bin/sh
# Renders the app icons and in-app logo from the SVGs in Design/.
# Needs rsvg-convert (brew install librsvg) and python3 with Pillow.
set -e
cd "$(dirname "$0")/.."
python3 Design/make_logo.py
ICON=App/Resources/Assets.xcassets/AppIcon.appiconset
LOGO=App/Resources/Assets.xcassets/Logo.imageset
mkdir -p "$ICON" "$LOGO"
render() { rsvg-convert -w "$2" -h "$2" "$1" -o "$3"; }
flatten() { python3 -c "from PIL import Image; im=Image.open('$1').convert('RGB'); im.save('$1')"; }
render Design/cana-icon.svg 1024 "$ICON/icon-ios.png"; flatten "$ICON/icon-ios.png"
render Design/cana-icon-dark.svg 1024 "$ICON/icon-ios-dark.png"; flatten "$ICON/icon-ios-dark.png"
render Design/cana-icon-tinted.svg 1024 "$ICON/icon-ios-tinted.png"; flatten "$ICON/icon-ios-tinted.png"
cp "$ICON/icon-ios.png" "$ICON/icon-watch.png"
for s in 16 32 64 128 256 512 1024; do render Design/cana-icon-mac.svg $s "$ICON/mac-$s.png"; done
for s in 1 2 3; do render Design/cana-icon.svg $((s * 256)) "$LOGO/logo@${s}x.png"; done
rsvg-convert -w 512 -h 512 Design/cana-mark.svg -o Design/cana-mark.png
echo "Icons rendered."
