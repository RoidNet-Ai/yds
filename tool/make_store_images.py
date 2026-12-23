"""Compose the Play store art from the app's own per-locale captures.

Reproducible on purpose: the frame library and the fonts live in this repo, and
the repo root is derived from this file's location, so the same commit produces
the same images on any machine. Run it from anywhere:

    python3 tool/make_store_images.py

Captures come from test/screenshots/<lang>/ (tr-TR reads test/screenshots/),
which test/screenshot_test.dart writes when run with SHOT_LANG.
"""
import os
import shutil
import sys

_HERE = os.path.dirname(os.path.abspath(__file__))
R = os.path.dirname(_HERE)
sys.path.insert(0, _HERE)
from frame_lib import feature, frame  # noqa: E402

pal = dict(bg1=(0, 45, 54), bg2=(0, 130, 148), accent=(255, 200, 87),
           fg=(255, 255, 255), fg2=(212, 240, 244))
B = f'{R}/assets/fonts/almarai/Almarai-ExtraBold.ttf'
Rg = f'{R}/assets/fonts/almarai/Almarai-Regular.ttf'
LB = f'{R}/assets/fonts/roboto/Roboto-Bold.ttf'
LR = f'{R}/assets/fonts/roboto/Roboto-Regular.ttf'
files = ['01_home', '02_quiz', '11_daily', '04_exam', '06_practice', '05_stats',
         '07_dark_quiz', '08_dark_home']
import importlib.util as _ilu
_spec = _ilu.spec_from_file_location(
    "set_config", os.path.join(R, "store", "screenshots", "tools", "set_config.py"))
_cfg = _ilu.module_from_spec(_spec)
_spec.loader.exec_module(_cfg)
caps = {k: list(v) for k, v in _cfg.CAPTIONS.items()}


def refuse_claims():
    """Run the fleet's copy gates before drawing anything.

    Refuses rather than skipping when the sheet is not importable: a gate that
    silently skips is how a free claim shipped in another app's art.
    """
    sheet = os.environ.get("SHEET_DIR") or os.path.abspath(
        os.path.join(R, "..", "roidnet-workflows", "store-sheet"))
    if os.path.isdir(os.path.join(sheet, "store-sheet")):
        sheet = os.path.join(sheet, "store-sheet")
    if not os.path.isdir(os.path.join(sheet, "sheet")):
        raise SystemExit("copy gates not importable: set SHEET_DIR to a "
                         "roidnet-workflows checkout (looked in %s)" % sheet)
    sys.path.insert(0, sheet)
    from sheet import gates
    bad = gates.no_price_claims(_cfg.as_frames()) or []
    if bad:
        for x in (bad if isinstance(bad, (list, tuple)) else [bad]):
            print("REFUSED:", x)
        raise SystemExit(1)
    print("copy gates: clean")

refuse_claims()
ft = _cfg.FEATURE

for loc, raw in (('tr-TR', 'tr'), ('en-US', 'en'), ('ar', 'ar')):
    rtl = loc == 'ar'
    od = f'{R}/fastlane/metadata/android/{loc}/images'
    if os.path.isdir(od + '/phoneScreenshots'):
        for f in os.listdir(od + '/phoneScreenshots'):
            if not f[:2].isdigit() or '_' in f:
                os.remove(od + '/phoneScreenshots/' + f)
    os.makedirs(od + '/phoneScreenshots', exist_ok=True)
    S = f'{R}/test/screenshots/{raw}'
    for i, (f, (t, s)) in enumerate(zip(files, caps[loc]), 1):
        frame(f'{S}/{f}.png', t, s, f'{od}/phoneScreenshots/{i:02d}.png', pal,
              B if rtl else LB, Rg if rtl else LR, rtl=rtl,
              lang='ar' if rtl else None, crop_top=0)
    feature(f'{R}/assets/icon/icon.png', ft[loc][0], ft[loc][1],
            [f'{S}/01_home.png', f'{S}/02_quiz.png'],
            f'{od}/featureGraphic.png', pal, B if rtl else LB,
            Rg if rtl else LR, rtl=rtl, lang='ar' if rtl else None)
print('wrote store art for tr-TR, en-US, ar')
