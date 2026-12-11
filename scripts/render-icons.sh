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
# iMessage app icon (4:3): every size the stickers icon set asks for.
MSG="App/Resources/MessagesAssets.xcassets/iMessage App Icon.stickersiconset"
mkdir -p "$MSG"
for size in 29x29@2 29x29@3 60x45@2 60x45@3 67x50@2 74x55@2 27x20@2 27x20@3 32x24@2 32x24@3 1024x768@1; do
  w=${size%%x*}; rest=${size#*x}; h=${rest%@*}; s=${size#*@}
  out="$MSG/icon-${w}x${h}@${s}x.png"
  if [ "$w" = 29 ]; then
    # The square Settings size: the mark on the square icon.
    rsvg-convert -w $((w * s)) -h $((h * s)) Design/cana-icon.svg -o "$out"
  else
    rsvg-convert -w $((w * s)) -h $((h * s)) Design/cana-imessage.svg -o "$out"
  fi
  flatten "$out"
done
rsvg-convert -w 512 -h 512 Design/cana-mark.svg -o Design/cana-mark.png
echo "Icons rendered."
