#!/usr/bin/env python3
"""Create the exact-size S1lentGram iOS app icon from the original logo."""
# Trigger the icon-preparation workflow and keep the transformation reproducible.
from pathlib import Path
from PIL import Image

source = Path("Telegram/Telegram-iOS/AppIcons.xcassets/S1lentGramLogo.imageset/S1lentGramLogo.PNG")
target = Path("Telegram/Telegram-iOS/DefaultAppIcon.xcassets/AppIconLLC.appiconset/S1lentGramAppIcon.png")

with Image.open(source) as image:
    if image.format != "PNG":
        raise SystemExit(f"Expected PNG source, got {image.format}")
    image = image.convert("RGBA")
    if image.width != image.height:
        raise SystemExit(f"Logo must be square, got {image.size}")
    resized = image.resize((1024, 1024), Image.Resampling.LANCZOS)
    resized.save(target, format="PNG", optimize=True)

with Image.open(target) as result:
    if result.size != (1024, 1024) or result.format != "PNG":
        raise SystemExit(f"Invalid generated app icon: {result.format}, {result.size}")
print(f"Verified {target}: 1024x1024 PNG")
