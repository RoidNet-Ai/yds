#!/usr/bin/env python3
"""Build store/ios/screenshots/<locale>/APP_IPHONE_67/*.png from the framed
Apple screenshots already in the repo (store/frames/apple/<loc>, 1290x2796),
letterboxed onto the 6.7-inch canvas (1320x2868) without distorting the UI.
Run by ios_publish.yml before publishing; output is not committed, the
sources are.
"""
import os
from PIL import Image

W, H = 1290, 2796  # 6.7-inch iPhone (APP_IPHONE_67); APP_IPHONE_69 is not a valid display type in the ASC API
LOCALES = {  # ASC locale -> framed source dir
    "ar-SA": "store/frames/apple/ar",
    "en-US": "store/frames/apple/en",
    "tr": "store/frames/apple/tr",
}

def canvas(src):
    im = Image.open(src).convert("RGB")
    if im.size == (W, H):
        return im
    scale = min(W / im.width, H / im.height)
    resized = im.resize((round(im.width * scale), round(im.height * scale)), Image.LANCZOS)
    # Background from the screenshot's own top-left pixel, no invented art.
    out = Image.new("RGB", (W, H), im.getpixel((0, 0)))
    out.paste(resized, ((W - resized.width) // 2, (H - resized.height) // 2))
    return out

def main():
    for locale, src_dir in LOCALES.items():
        if not os.path.isdir(src_dir):
            print(locale, "no source screenshots, skipped")
            continue
        files = sorted(f for f in os.listdir(src_dir) if f.lower().endswith(".png"))[:10]
        dst = os.path.join("store/ios/screenshots", locale, "APP_IPHONE_67")
        os.makedirs(dst, exist_ok=True)
        for i, name in enumerate(files, 1):
            canvas(os.path.join(src_dir, name)).save(os.path.join(dst, f"{i:02d}.png"))
        print(locale, len(files), "screenshots from", src_dir)

if __name__ == "__main__":
    main()
