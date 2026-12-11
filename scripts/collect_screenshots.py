#!/usr/bin/env python3
"""Copy screenshots exported from an .xcresult into fastlane's screenshots folders.

Usage: collect_screenshots.py <exported-attachments-dir> <device-label> <output-dir>

`xcrun xcresulttool export attachments` writes the image files plus a manifest.json
mapping each file to the attachment name given in the UI test ("01-Today", ...).
Images are saved as JPEG (App Store screenshots can't have an alpha channel) and named
"<device>-<name>.jpg"; fastlane deliver works out the display size from the pixels.
iMessage app screenshots ("iMessage" in the name) go in an "iMessage" subfolder, which
scripts/upload_imessage_screenshots.py uploads to the iMessage app section.

Mac window captures ("mac-..." names) are centered on a 2880x1800 background in
Cana's colors, since the Mac App Store only accepts a few exact sizes. That needs
Pillow (pip install pillow).
"""
import json
import os
import re
import subprocess
import sys

MAC_SIZE = (2880, 1800)


def attachments(node):
    """Yield (exported file, human name) pairs from anywhere in the manifest."""
    if isinstance(node, dict):
        if "exportedFileName" in node:
            yield node["exportedFileName"], node.get("suggestedHumanReadableName", "")
        for value in node.values():
            yield from attachments(value)
    elif isinstance(node, list):
        for value in node:
            yield from attachments(value)


def frame_mac(source, target):
    from PIL import Image

    window = Image.open(source).convert("RGBA")
    canvas = Image.new("RGB", MAC_SIZE)
    # Vertical navy gradient matching the app icon.
    top, bottom = (23, 53, 100), (11, 26, 54)
    for y in range(MAC_SIZE[1]):
        t = y / (MAC_SIZE[1] - 1)
        color = tuple(round(a + (b - a) * t) for a, b in zip(top, bottom))
        canvas.paste(color, (0, y, MAC_SIZE[0], y + 1))
    max_w, max_h = MAC_SIZE[0] - 240, MAC_SIZE[1] - 200
    scale = min(max_w / window.width, max_h / window.height, 1.0)
    if scale < 1.0:
        window = window.resize((round(window.width * scale), round(window.height * scale)), Image.LANCZOS)
    x = (MAC_SIZE[0] - window.width) // 2
    y = (MAC_SIZE[1] - window.height) // 2
    canvas.paste(window, (x, y), window)
    canvas.save(target, "JPEG", quality=92)


def main():
    src, device, out = sys.argv[1], sys.argv[2], sys.argv[3]
    os.makedirs(out, exist_ok=True)
    with open(os.path.join(src, "manifest.json")) as f:
        manifest = json.load(f)

    count = 0
    for exported, human in attachments(manifest):
        # XCTest can attach non-image files too (a spindump .txt when the app is slow
        # to go idle); only screenshots belong in the upload.
        if os.path.splitext(exported)[1].lower() not in (".png", ".jpg", ".jpeg", ".heic"):
            continue
        # "01-Today_0_1A2B....png" -> "01-Today"
        name = re.split(r"_\d+_", os.path.splitext(human)[0])[0] or os.path.splitext(exported)[0]
        folder = os.path.join(out, "iMessage") if "imessage" in name.lower() else out
        os.makedirs(folder, exist_ok=True)
        target = os.path.join(folder, f"{device}-{name}.jpg")
        source = os.path.join(src, exported)
        if name.startswith("mac-"):
            frame_mac(source, target)
        else:
            subprocess.run(
                ["sips", "-s", "format", "jpeg", "-s", "formatOptions", "92", source, "--out", target],
                check=True, stdout=subprocess.DEVNULL,
            )
        size = subprocess.run(["sips", "-g", "pixelWidth", "-g", "pixelHeight", target],
                              capture_output=True, text=True).stdout.split()
        print(f"{os.path.basename(target)}: {size[-3]}x{size[-1]}")
        count += 1

    if count == 0:
        sys.exit("No screenshots found in the test results")


if __name__ == "__main__":
    main()
