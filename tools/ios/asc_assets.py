#!/usr/bin/env python3
"""App Store product-page assets: inspect screenshots/header/search placements
and (mode=header) generate + upload product page headers per locale.

Read-only in inspect mode. Header mode uploads creative assets to the app's
Asset Library and tries to place them on the current version localizations;
it never touches the review submission. If Apple refuses placement while the
version is WAITING_FOR_REVIEW, the verbatim error is printed and the assets
stay in the library ready to place after approval.

Credentials come from CI secrets via env only; values are never printed.
"""
import json
import os
import sys
import time

import jwt
import requests

API = "https://api.appstoreconnect.apple.com"
BUNDLE = os.environ.get("BUNDLE_ID", "com.roidnet.yds")
LOCALES = ["tr", "en-US", "ar-SA"]


class Client:
    def __init__(self):
        self._token = None
        self._exp = 0

    def token(self):
        if time.time() > self._exp - 60:
            now = int(time.time())
            self._exp = now + 900
            self._token = jwt.encode(
                {"iss": os.environ["ASC_ISSUER_ID"], "iat": now,
                 "exp": self._exp, "aud": "appstoreconnect-v1"},
                os.environ["ASC_KEY_P8"], algorithm="ES256",
                headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
        return self._token

    def call(self, method, path, body=None, params=None):
        headers = {"Authorization": "Bearer " + self.token()}
        if body is not None:
            headers["Content-Type"] = "application/json"
        r = requests.request(method, API + path, headers=headers,
                             params=params, json=body, timeout=120)
        try:
            data = r.json()
        except ValueError:
            data = {"raw": r.text[:500]}
        return r.status_code, data

    def all(self, path, params=None):
        out, url = [], path
        while url:
            status, data = self.call("GET", url, params=params)
            if status >= 400:
                print("GET", url, status, json.dumps(data)[:400])
                return out
            out.extend(data.get("data", []))
            nxt = (data.get("links") or {}).get("next")
            url = nxt[len(API):] if nxt else None
            params = None
        return out


def find_app(client, bundle):
    status, data = client.call(
        "GET", "/v1/apps", params={"filter[bundleId]": bundle, "limit": 5})
    apps = data.get("data", []) if status < 400 else []
    return apps[0] if apps else None


def versions(client, app_id):
    return client.all(f"/v1/apps/{app_id}/appStoreVersions",
                      params={"limit": 10})


def inspect_app(client, bundle, full=True):
    app = find_app(client, bundle)
    if not app:
        print(f"APP {bundle} NOT FOUND")
        return None
    print(f"APP {app['id']} {bundle} {app['attributes'].get('name')}")
    vers = versions(client, app["id"])
    for v in vers[:3]:
        a = v["attributes"]
        print(f"  VERSION {a.get('versionString')} {a.get('appStoreState')}"
              f" platform={a.get('platform')}")
    if not vers:
        return app
    ver = vers[0]
    locs = client.all(
        f"/v1/appStoreVersions/{ver['id']}/appStoreVersionLocalizations",
        params={"limit": 50})
    for loc in sorted(locs, key=lambda x: x["attributes"].get("locale", "")):
        locale = loc["attributes"].get("locale")
        sets = client.all(
            f"/v1/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets",
            params={"limit": 50})
        parts = []
        for s in sets:
            shots = client.all(
                f"/v1/appScreenshotSets/{s['id']}/appScreenshots",
                params={"limit": 50})
            states = {}
            for sh in shots:
                st = (sh["attributes"].get("assetDeliveryState") or {}).get("state")
                states[st] = states.get(st, 0) + 1
            parts.append(
                f"{s['attributes'].get('screenshotDisplayType')}={len(shots)}{states}")
        placements = client.all(
            f"/v1/appStoreVersionLocalizations/{loc['id']}/placements",
            params={"limit": 200})
        ptypes = {}
        for p in placements:
            t = p["attributes"].get("placementType")
            ptypes[t] = ptypes.get(t, 0) + 1
        print(f"  LOC {locale} screenshots[{'; '.join(parts) or 'NONE'}]"
              f" placements{ptypes}")
    if full:
        status, lib = client.call("GET", f"/v1/apps/{app['id']}/assetLibrary")
        if status < 400 and lib.get("data"):
            lib_id = lib["data"]["id"]
            images = client.all(f"/v1/appAssetLibraries/{lib_id}/images",
                                params={"limit": 200})
            cats = {}
            for im in images:
                key = (im["attributes"].get("category"),
                       im["attributes"].get("state"))
                cats[key] = cats.get(key, 0) + 1
            print(f"  ASSETLIBRARY {lib_id} images={len(images)} {cats}")
            for im in images:
                if im["attributes"].get("category") == "CREATIVE_ASSETS":
                    a = im["attributes"]
                    print(f"    CREATIVE {a.get('referenceName')}"
                          f" file={a.get('fileName')} state={a.get('state')}"
                          f" spec={a.get('specId')}")
        else:
            print(f"  ASSETLIBRARY status={status} {json.dumps(lib)[:300]}")
    return app


def play_feature_graphic():
    raw = os.environ.get("PLAY_SA_JSON")
    if not raw:
        print("PLAY featureGraphic skipped (no PLAY_SA_JSON)")
        return
    from google.auth.transport.requests import AuthorizedSession
    from google.oauth2 import service_account
    pkg = os.environ.get("PACKAGE_NAME", BUNDLE)
    creds = service_account.Credentials.from_service_account_info(
        json.loads(raw),
        scopes=["https://www.googleapis.com/auth/androidpublisher"])
    s = AuthorizedSession(creds)
    base = ("https://androidpublisher.googleapis.com/androidpublisher/v3"
            f"/applications/{pkg}")
    e = s.post(base + "/edits", json={})
    if not e.ok:
        print("PLAY edit", e.status_code, e.text[:300])
        return
    eid = e.json()["id"]
    try:
        r = s.get(f"{base}/edits/{eid}/listings")
        listings = r.json().get("listings", []) if r.ok else []
        for listing in listings:
            lang = listing.get("language")
            for image_type in ("featureGraphic", "phoneScreenshots"):
                ir = s.get(f"{base}/edits/{eid}/listings/{lang}/{image_type}")
                images = ir.json().get("images", []) if ir.ok else []
                print(f"PLAY {lang} {image_type}={len(images)}"
                      f" status={ir.status_code}"
                      + ("" if ir.ok else f" body={ir.text[:250]}"))
    finally:
        s.delete(f"{base}/edits/{eid}")


# --- header generation -------------------------------------------------------
def make_header(locale, out_path):
    """3840x1646 product page header from in-repo brand assets."""
    from PIL import Image, ImageDraw, ImageFilter, ImageFont

    W, H = 3840, 1646
    rtl = locale == "ar-SA"
    # teal gradient background (dark -> brand teal), mirrored for RTL
    top, bottom = (4, 52, 64), (0, 128, 150)
    bg = Image.new("RGB", (1, H))
    for y in range(H):
        t = y / H
        bg.putpixel((0, y), tuple(int(top[i] + (bottom[i] - top[i]) * t)
                                   for i in range(3)))
    img = bg.resize((W, H))
    draw = ImageDraw.Draw(img, "RGBA")
    # yellow accent circle top corner (brand feature-graphic motif)
    cx = 260 if rtl else W - 260
    draw.ellipse([cx - 760, -760, cx + 760, 760], fill=(255, 193, 7, 255))
    draw.ellipse([cx - 1050, -1050, cx + 1050, 1050], outline=(255, 193, 7, 70),
                 width=90)

    def font(size, bold=True, arabic=False):
        candidates = []
        if arabic:
            candidates += ["/usr/share/fonts/truetype/noto/NotoNaskhArabic-Bold.ttf",
                           "/usr/share/fonts/truetype/noto/NotoSansArabic-Bold.ttf"]
        candidates += ["/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
                       if bold else
                       "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"]
        for path in candidates:
            if os.path.exists(path):
                return ImageFont.truetype(path, size)
        return ImageFont.load_default()

    # phone screenshots (framed assets), two overlapping on the visual side
    frame_dir = {"tr": "tr", "en-US": "en", "ar-SA": "ar"}[locale]
    phones = []
    for name in ("01.png", "02.png"):
        p = f"store/frames/apple/{frame_dir}/{name}"
        if os.path.exists(p):
            phones.append(Image.open(p).convert("RGB"))
    phone_h = 1560
    for i, phone in enumerate(phones[:2]):
        pw = int(phone.width * phone_h / phone.height)
        shot = phone.resize((pw, phone_h), Image.LANCZOS)
        # crop the framed shot to the device area (drop caption band)
        shot = shot.crop((int(pw * 0.04), int(phone_h * 0.13),
                          int(pw * 0.96), phone_h))
        mask = Image.new("L", shot.size, 0)
        ImageDraw.Draw(mask).rounded_rectangle(
            [0, 0, shot.width, shot.height], radius=90, fill=255)
        if rtl:
            x = 180 + i * 620
        else:
            x = W - 180 - shot.width - i * 620
        y = 150 + i * 130
        shadow = Image.new("RGBA", (shot.width + 80, shot.height + 80), (0, 0, 0, 0))
        ImageDraw.Draw(shadow).rounded_rectangle(
            [40, 40, shot.width + 40, shot.height + 40], radius=100,
            fill=(0, 0, 0, 120))
        img.paste(shadow.filter(ImageFilter.GaussianBlur(30)), (x - 40, y - 20),
                  shadow.filter(ImageFilter.GaussianBlur(30)))
        img.paste(shot, (x, y), mask)

    # icon + wordmark on the text side, inside the central safe area
    icon = Image.open("store/assets/icon.png").convert("RGB").resize((430, 430),
                                                                     Image.LANCZOS)
    mask = Image.new("L", icon.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, 430, 430], radius=96, fill=255)
    text_x = W - 420 if rtl else 420
    anchor = "ra" if rtl else "la"
    img.paste(icon, (text_x - 430 if rtl else text_x, 300), mask)
    draw = ImageDraw.Draw(img)
    title = "YDS & YÖKDİL" if locale != "ar-SA" else "YDS"
    draw.text((text_x, 800), title, font=font(300), fill=(255, 255, 255),
              anchor=anchor)
    subtitles = {
        "tr": "Kelime ve dil bilgisi, açıklamalı sorular",
        "en-US": "Vocabulary and grammar with explanations",
        "ar-SA": "مفردات وقواعد مع الشرح",
    }
    sub = subtitles[locale]
    if rtl:
        try:
            import arabic_reshaper
            from bidi.algorithm import get_display
            sub = get_display(arabic_reshaper.reshape(sub))
        except Exception:
            pass
    draw.text((text_x, 1180), sub, font=font(118, bold=False, arabic=rtl),
              fill=(214, 240, 244), anchor=anchor)
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    img.save(out_path, "PNG")
    print(f"HEADER generated {out_path} {img.size} {os.path.getsize(out_path)}B")


def upload_image(client, lib_id, path, reference):
    data = open(path, "rb").read()
    status, body = client.call("POST", "/v1/appAssetLibraryImages", {
        "data": {"type": "appAssetLibraryImages",
                 "attributes": {"fileName": os.path.basename(path),
                                "fileSize": len(data),
                                "category": "CREATIVE_ASSETS",
                                "referenceName": reference},
                 "relationships": {"assetLibrary": {
                     "data": {"type": "appAssetLibraries", "id": lib_id}}}}})
    print(f"UPLOAD reserve {reference} status={status}")
    if status >= 400:
        print(json.dumps(body)[:800])
        return None
    image = body["data"]
    for op in image["attributes"].get("uploadOperations", []):
        headers = {h["name"]: h["value"] for h in op.get("requestHeaders", [])}
        part = data[op["offset"]:op["offset"] + op["length"]]
        r = requests.request(op["method"], op["url"], headers=headers,
                             data=part, timeout=300)
        print(f"UPLOAD part status={r.status_code} len={len(part)}")
        if r.status_code >= 400:
            print(r.text[:400])
            return None
    status, body = client.call("PATCH", f"/v1/appAssetLibraryImages/{image['id']}", {
        "data": {"type": "appAssetLibraryImages", "id": image["id"],
                 "attributes": {"uploaded": True}}})
    print(f"UPLOAD commit {reference} status={status}")
    if status >= 400:
        print(json.dumps(body)[:800])
        return None
    for _ in range(30):
        status, body = client.call("GET", f"/v1/appAssetLibraryImages/{image['id']}")
        state = body.get("data", {}).get("attributes", {}).get("state")
        print(f"UPLOAD state {reference} {state}")
        if state in ("PREPARE_FOR_SUBMISSION", "FAILED", "APPROVED"):
            a = body["data"]["attributes"]
            print(f"UPLOAD done {reference} id={image['id']} spec={a.get('specId')}"
                  f" details={a.get('stateDetails')}")
            return image["id"] if state != "FAILED" else None
        time.sleep(10)
    return image["id"]


def header_mode(client):
    app = inspect_app(client, BUNDLE)
    if not app:
        return 1
    status, lib = client.call("GET", f"/v1/apps/{app['id']}/assetLibrary")
    lib_id = lib["data"]["id"]
    vers = versions(client, app["id"])
    ver = vers[0]
    print(f"HEADER target version {ver['attributes'].get('versionString')}"
          f" {ver['attributes'].get('appStoreState')}")
    locs = {loc["attributes"].get("locale"): loc for loc in client.all(
        f"/v1/appStoreVersions/{ver['id']}/appStoreVersionLocalizations",
        params={"limit": 50})}
    for locale in LOCALES:
        path = f"store/ios/header/{locale}.png"
        make_header(locale, path)
        image_id = upload_image(client, lib_id, path, f"yds header {locale}")
        if not image_id or locale not in locs:
            continue
        status, body = client.call("POST", "/v1/appAssetLibraryPlacements", {
            "data": {"type": "appAssetLibraryPlacements",
                     "attributes": {"placementType": "PRODUCT_PAGE_HEADER_ASSET"},
                     "relationships": {
                         "image": {"data": {"type": "appAssetLibraryImages",
                                            "id": image_id}},
                         "appStoreVersionLocalization": {
                             "data": {"type": "appStoreVersionLocalizations",
                                      "id": locs[locale]["id"]}}}}})
        print(f"PLACE header {locale} status={status}")
        print(json.dumps(body)[:1000])
    print("HEADER final state:")
    inspect_app(client, BUNDLE)
    return 0


def search_mode(client):
    """Upload prepared search-result assets and place them per locale."""
    app = inspect_app(client, BUNDLE)
    if not app:
        return 1
    status, lib = client.call("GET", f"/v1/apps/{app['id']}/assetLibrary")
    lib_id = lib["data"]["id"]
    vers = versions(client, app["id"])
    ver = vers[0]
    print(f"SEARCH target version {ver['attributes'].get('versionString')}"
          f" {ver['attributes'].get('appStoreState')}")
    locs = {loc["attributes"].get("locale"): loc for loc in client.all(
        f"/v1/appStoreVersions/{ver['id']}/appStoreVersionLocalizations",
        params={"limit": 50})}
    for locale in LOCALES:
        path = f"store/ios/search/{locale}.png"
        image_id = upload_image(client, lib_id, path, f"yds search {locale}")
        if not image_id or locale not in locs:
            continue
        status, body = client.call("POST", "/v1/appAssetLibraryPlacements", {
            "data": {"type": "appAssetLibraryPlacements",
                     "attributes": {
                         "placementType": "APP_STORE_SEARCH_RESULTS_ASSET"},
                     "relationships": {
                         "image": {"data": {"type": "appAssetLibraryImages",
                                            "id": image_id}},
                         "appStoreVersionLocalization": {
                             "data": {"type": "appStoreVersionLocalizations",
                                      "id": locs[locale]["id"]}}}}})
        print(f"PLACE search {locale} status={status}")
        print(json.dumps(body)[:1000])
    print("SEARCH final state:")
    inspect_app(client, BUNDLE)
    return 0


def combine_mode(client):
    """Add the withdrawn version to the existing 7-item draft submission
    (2 IAP + 4 subscriptions + subscription group) and submit it as one."""
    app = find_app(client, BUNDLE)
    vers = versions(client, app["id"])
    ver = vers[0]
    print(f"COMBINE version {ver['attributes'].get('versionString')}"
          f" {ver['attributes'].get('appStoreState')} id={ver['id']}")
    subs = client.all(f"/v1/apps/{app['id']}/reviewSubmissions",
                      params={"limit": 50})
    draft = None
    for s in subs:
        items = client.all(f"/v1/reviewSubmissions/{s['id']}/items",
                           params={"limit": 50})
        print(f"COMBINE submission {s['id']}"
              f" state={s['attributes'].get('state')} items={len(items)}")
        if s["attributes"].get("state") == "READY_FOR_REVIEW" and len(items) >= 7:
            draft = s
    if not draft:
        print("COMBINE no 7-item draft found; aborting")
        return 1
    existing = client.all(f"/v1/reviewSubmissions/{draft['id']}/items",
                          params={"limit": 50})
    if len(existing) >= 8:
        print(f"COMBINE draft already has {len(existing)} items"
              " (version already added); submitting as-is")
        status, body = 201, {}
    else:
        status, body = client.call("POST", "/v1/reviewSubmissionItems", {
            "data": {"type": "reviewSubmissionItems",
                     "relationships": {
                         "reviewSubmission": {"data": {
                             "type": "reviewSubmissions", "id": draft["id"]}},
                         "appStoreVersion": {"data": {
                             "type": "appStoreVersions", "id": ver["id"]}}}}})
    print(f"COMBINE add version item status={status}")
    print(json.dumps(body)[:1000])
    if status >= 400:
        return 1
    items = client.all(f"/v1/reviewSubmissions/{draft['id']}/items",
                       params={"limit": 50})
    print(f"COMBINE draft items now {len(items)}")
    status, body = client.call("PATCH", f"/v1/reviewSubmissions/{draft['id']}", {
        "data": {"type": "reviewSubmissions", "id": draft["id"],
                 "attributes": {"submitted": True}}})
    print(f"COMBINE submit status={status}")
    print(json.dumps(body)[:1500])
    if status >= 400:
        return 1
    for _ in range(12):
        time.sleep(15)
        status, vbody = client.call("GET", f"/v1/appStoreVersions/{ver['id']}")
        vstate = vbody["data"]["attributes"].get("appStoreState")
        status, sbody = client.call("GET", f"/v1/reviewSubmissions/{draft['id']}")
        sattr = sbody.get("data", {}).get("attributes", {})
        print(f"COMBINE poll version={vstate} submission={sattr.get('state')}"
              f" submittedDate={sattr.get('submittedDate')}")
        if vstate in ("WAITING_FOR_REVIEW", "IN_REVIEW"):
            break
    for iap in client.all(f"/v1/apps/{app['id']}/inAppPurchasesV2",
                          params={"limit": 50}):
        print(f"COMBINE iap {iap['attributes'].get('productId')}"
              f" {iap['attributes'].get('state')}")
    for group in client.all(f"/v1/apps/{app['id']}/subscriptionGroups",
                            params={"limit": 50}):
        print(f"COMBINE group {group['id']}"
              f" {group['attributes'].get('referenceName')}")
        for sub in client.all(
                f"/v1/subscriptionGroups/{group['id']}/subscriptions",
                params={"limit": 50}):
            print(f"COMBINE sub {sub['attributes'].get('productId')}"
                  f" {sub['attributes'].get('state')}")
    inspect_app(client, BUNDLE)
    return 0


def _font(size, bold=True, arabic=False):
    from PIL import ImageFont
    candidates = []
    if arabic:
        candidates += ["/usr/share/fonts/truetype/noto/NotoNaskhArabic-Bold.ttf",
                       "/usr/share/fonts/truetype/noto/NotoSansArabic-Bold.ttf"]
    candidates += ["/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
                   if bold else
                   "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"]
    for path in candidates:
        if os.path.exists(path):
            return ImageFont.truetype(path, size)
    return ImageFont.load_default()


def _shape(text, rtl):
    if not rtl:
        return text
    try:
        import arabic_reshaper
        from bidi.algorithm import get_display
        return get_display(arabic_reshaper.reshape(text))
    except Exception:
        return text


def make_frame(locale, raw_name, title, subtitle, out_path):
    """1290x2796 framed screenshot matching store/frames/apple style."""
    from PIL import Image, ImageDraw
    W, H = 1290, 2796
    rtl = locale == "ar-SA"
    top, bottom = (4, 52, 64), (0, 128, 150)
    bg = Image.new("RGB", (1, H))
    for y in range(H):
        t = y / H
        bg.putpixel((0, y), tuple(int(top[i] + (bottom[i] - top[i]) * t)
                                   for i in range(3)))
    img = bg.resize((W, H))
    draw = ImageDraw.Draw(img, "RGBA")
    cx = 120 if rtl else W - 120
    draw.ellipse([cx - 430, -430, cx + 430, 430], fill=(255, 193, 7, 90))
    x = W - 70 if rtl else 70
    anchor = "ra" if rtl else "la"
    draw.text((x, 110), _shape(title, rtl), font=_font(84, arabic=rtl),
              fill=(255, 255, 255), anchor=anchor)
    draw.text((x, 225), _shape(subtitle, rtl),
              font=_font(46, bold=False, arabic=rtl),
              fill=(214, 240, 244), anchor=anchor)
    draw.rounded_rectangle([x - 120 if rtl else x, 310,
                            x if rtl else x + 120, 322],
                           radius=6, fill=(255, 193, 7))
    loc_dir = {"tr": "tr", "en-US": "en", "ar-SA": "ar"}[locale]
    raw = Image.open(f"test/screenshots/{loc_dir}/{raw_name}").convert("RGB")
    phone_w = 1050
    phone_h = int(raw.height * phone_w / raw.width)
    shot = raw.resize((phone_w, phone_h), Image.LANCZOS)
    mask = Image.new("L", shot.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, phone_w, phone_h],
                                           radius=70, fill=255)
    border = Image.new("RGB", (phone_w + 24, phone_h + 24), (10, 18, 20))
    bmask = Image.new("L", border.size, 0)
    ImageDraw.Draw(bmask).rounded_rectangle([0, 0, border.width, border.height],
                                            radius=82, fill=255)
    img.paste(border, ((W - border.width) // 2, 380), bmask)
    img.paste(shot, ((W - phone_w) // 2, 392), mask)
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    img.save(out_path, "PNG")
    print(f"PREPARE frame {out_path} {img.size} {os.path.getsize(out_path)}B")


def make_search(locale, out_path):
    """3840x2560 search-results creative asset (3:2)."""
    from PIL import Image, ImageDraw, ImageFilter
    W, H = 3840, 2560
    rtl = locale == "ar-SA"
    top, bottom = (4, 52, 64), (0, 128, 150)
    bg = Image.new("RGB", (1, H))
    for y in range(H):
        t = y / H
        bg.putpixel((0, y), tuple(int(top[i] + (bottom[i] - top[i]) * t)
                                   for i in range(3)))
    img = bg.resize((W, H))
    draw = ImageDraw.Draw(img, "RGBA")
    cx = 260 if rtl else W - 260
    draw.ellipse([cx - 760, -760, cx + 760, 760], fill=(255, 193, 7, 255))
    frame_dir = {"tr": "tr", "en-US": "en", "ar-SA": "ar"}[locale]
    for i, name in enumerate(("01.png", "02.png")):
        phone = Image.open(f"store/frames/apple/{frame_dir}/{name}").convert("RGB")
        phone_h = 2300
        pw = int(phone.width * phone_h / phone.height)
        shot = phone.resize((pw, phone_h), Image.LANCZOS)
        shot = shot.crop((int(pw * 0.04), int(phone_h * 0.13),
                          int(pw * 0.96), phone_h))
        mask = Image.new("L", shot.size, 0)
        ImageDraw.Draw(mask).rounded_rectangle([0, 0, shot.width, shot.height],
                                               radius=90, fill=255)
        x = 220 + i * 680 if rtl else W - 220 - shot.width - i * 680
        y = 260 + i * 180
        img.paste(shot, (x, y), mask)
    icon = Image.open("store/assets/icon.png").convert("RGB").resize((520, 520),
                                                                     Image.LANCZOS)
    mask = Image.new("L", icon.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, 520, 520], radius=116, fill=255)
    text_x = W - 460 if rtl else 460
    anchor = "ra" if rtl else "la"
    img.paste(icon, (text_x - 520 if rtl else text_x, 520), mask)
    draw = ImageDraw.Draw(img)
    title = "YDS & YÖKDİL" if locale != "ar-SA" else "YDS"
    draw.text((text_x, 1180), title, font=_font(330), fill=(255, 255, 255),
              anchor=anchor)
    subtitles = {
        "tr": "Kelime ve dil bilgisi, açıklamalı sorular",
        "en-US": "Vocabulary and grammar with explanations",
        "ar-SA": "مفردات وقواعد مع الشرح",
    }
    draw.text((text_x, 1600), _shape(subtitles[locale], rtl),
              font=_font(128, bold=False, arabic=rtl),
              fill=(214, 240, 244), anchor=anchor)
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    img.save(out_path, "PNG")
    print(f"PREPARE search {out_path} {img.size} {os.path.getsize(out_path)}B")


def prepare_mode():
    """Generate remaining assets into the repo tree; no store writes.
    Used while a version is in review: files are committed and uploaded
    after approval instead of risking the submission."""
    captions = {
        "tr": [("Her gün bir soru", "Açıklamasıyla birlikte öğren"),
               ("Sana göre ayarlar", "Tema, dil ve günlük hedef")],
        "en-US": [("A question a day", "Learn with explanations"),
                  ("Settings your way", "Theme, language and daily goal")],
        "ar-SA": [("سؤال كل يوم", "تعلّم مع الشرح"),
                  ("إعدادات على ذوقك", "المظهر واللغة والهدف اليومي")],
    }
    for locale in LOCALES:
        loc_dir = {"tr": "tr", "en-US": "en", "ar-SA": "ar"}[locale]
        make_frame(locale, "11_daily.png", *captions[locale][0],
                   f"store/frames/apple/{loc_dir}/09.png")
        make_frame(locale, "10_settings.png", *captions[locale][1],
                   f"store/frames/apple/{loc_dir}/10.png")
        make_search(locale, f"store/ios/search/{locale}.png")
    return 0


def main():
    mode = sys.argv[1] if len(sys.argv) > 1 else "inspect"
    client = Client()
    if mode == "header":
        return header_mode(client)
    if mode == "search":
        return search_mode(client)
    if mode == "combine":
        return combine_mode(client)
    if mode == "prepare":
        return prepare_mode()
    bundles = [b.strip() for b in
               os.environ.get("BUNDLES", BUNDLE).split(",") if b.strip()]
    for bundle in bundles:
        inspect_app(client, bundle, full=(bundle == BUNDLE))
    play_feature_graphic()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
