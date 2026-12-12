#!/usr/bin/env python3
"""Play dashboard diagnosis + send-for-review via Play Developer API.

Modes:
  inspect  read-only: details, listings, images, tracks (full), validate
  submit   set production release completed + worldwide country targeting
           if missing, validate, commit (changes sent for review), re-read
Credentials come from CI secret env only; values are never printed.
"""
import json
import os
import sys

from google.auth.transport.requests import AuthorizedSession
from google.oauth2 import service_account

PKG = os.environ.get("PACKAGE_NAME", "com.roidnet.yds")
MODE = sys.argv[1] if len(sys.argv) > 1 else "inspect"
B = ("https://androidpublisher.googleapis.com/androidpublisher/v3"
     f"/applications/{PKG}")
IMAGE_TYPES = ["icon", "featureGraphic", "phoneScreenshots",
               "sevenInchScreenshots", "tenInchScreenshots", "tvBanner",
               "tvScreenshots", "wearScreenshots"]


def session():
    creds = service_account.Credentials.from_service_account_info(
        json.loads(os.environ["PLAY_SA_JSON"]),
        scopes=["https://www.googleapis.com/auth/androidpublisher"])
    return AuthorizedSession(creds)


def show(label, r, limit=2500):
    print(label, r.status_code, r.text[:limit].replace("\n", " "))
    return r


def inspect(s, eid):
    show("DETAILS", s.get(f"{B}/edits/{eid}/details"))
    r = show("LISTINGS", s.get(f"{B}/edits/{eid}/listings"), 1200)
    langs = []
    if r.ok:
        langs = [x.get("language") for x in r.json().get("listings", [])]
    print("LISTING_LANGS", langs)
    for lang in langs:
        for t in IMAGE_TYPES:
            r = s.get(f"{B}/edits/{eid}/listings/{lang}/{t}")
            n = len(r.json().get("images", [])) if r.ok else -1
            print("IMAGES", lang, t, r.status_code, n)
    r = s.get(f"{B}/edits/{eid}/tracks")
    print("TRACKS", r.status_code)
    if r.ok:
        for tr in r.json().get("tracks", []):
            print("TRACK_FULL", json.dumps(tr)[:2500])
    show("BUNDLES", s.get(f"{B}/edits/{eid}/bundles"), 1200)
    show("VALIDATE", s.post(f"{B}/edits/{eid}:validate", json={}), 4000)


def submit(s, eid):
    r = s.get(f"{B}/edits/{eid}/tracks/production")
    print("PROD_BEFORE", r.status_code, r.text[:2500].replace("\n", " "))
    if not r.ok:
        return 1
    track = r.json()
    releases = track.get("releases", [])
    if not releases:
        print("SUBMIT_ABORT no production release")
        return 1
    for rel in releases:
        print("RELEASE_BEFORE", json.dumps(rel)[:1500])
        # First production release of a draft app must stay status=draft;
        # sending for review is the commit flag below, not the status.
        ct = rel.get("countryTargeting") or {}
        if not ct.get("countries") and not ct.get("includeRestOfWorld"):
            rel["countryTargeting"] = {"countries": [],
                                        "includeRestOfWorld": True}
            print("COUNTRY_TARGETING set includeRestOfWorld=true")
    r = s.put(f"{B}/edits/{eid}/tracks/production", json=track)
    show("TRACK_PUT", r)
    if not r.ok:
        return 1
    r = s.post(f"{B}/edits/{eid}:validate", json={})
    show("VALIDATE", r, 4000)
    if not r.ok:
        print("SUBMIT_ABORT validate failed; edit left uncommitted")
        return 1
    r = s.post(f"{B}/edits/{eid}:commit?changesNotSentForReview=false", json={})
    show("COMMIT", r, 4000)
    return 0 if r.ok else 1


def main():
    s = session()
    # App-level endpoints that may expose declaration state.
    for path in ["/dataSafety", "/appDetails"]:
        try:
            show("APP" + path, s.get(B + path), 800)
        except Exception as exc:  # noqa: BLE001
            print("APP" + path, "EXC", type(exc).__name__)
    e = s.post(B + "/edits", json={})
    print("EDIT", e.status_code)
    if not e.ok:
        print(e.text[:1000])
        return 1
    eid = e.json()["id"]
    try:
        if MODE == "inspect":
            inspect(s, eid)
            return 0
        rc = submit(s, eid)
    finally:
        if MODE == "inspect":
            s.delete(f"{B}/edits/{eid}")
    # Independent re-read after submit attempt.
    e2 = s.post(B + "/edits", json={})
    print("EDIT2", e2.status_code)
    if e2.ok:
        eid2 = e2.json()["id"]
        r = s.get(f"{B}/edits/{eid2}/tracks")
        print("TRACKS_AFTER", r.status_code)
        if r.ok:
            for tr in r.json().get("tracks", []):
                print("TRACK_AFTER", tr.get("track"),
                      [(x.get("status"), x.get("versionCodes"),
                        x.get("name"), x.get("userFraction"))
                       for x in tr.get("releases", [])])
                if tr.get("track") == "production":
                    print("PROD_AFTER_FULL", json.dumps(tr)[:2500])
        s.delete(f"{B}/edits/{eid2}")
    return rc


if __name__ == "__main__":
    raise SystemExit(main())
