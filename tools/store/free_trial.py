#!/usr/bin/env python3
"""7-day free trial on the yearly subscription, both stores, via API.

Play: an acquisition offer (free P7D phase) on the yearly base plan of
com.roidnet.yds.pro_yearly, available to new subscribers in every region
the base plan sells in. Apple: a FREE_TRIAL introductory offer (ONE_WEEK)
on com.roidnet.yds.pro_yearly in every territory.

Idempotent: existing trial offers are detected and left alone; missing
ones are created (and, on Play, activated). Mode `check` writes nothing.

Credentials come from CI secrets via env only; values are never printed.
RevenueCat needs no change: the Play offer becomes the package's default
option (longest free trial) and the Apple introductory offer rides on the
same product, so the existing yearly package carries the trial.
"""
import datetime
import json
import os
import sys
import time

import jwt
import requests
from google.auth.transport.requests import AuthorizedSession
from google.oauth2 import service_account

PKG = os.environ.get("PACKAGE_NAME", "com.roidnet.yds")
BUNDLE = os.environ.get("BUNDLE_ID", "com.roidnet.yds")
PRODUCT = "pro_yearly"
OFFER_ID = "free-trial-7d"
APPLY = len(sys.argv) > 1 and sys.argv[1] == "apply"
FAILURES = []


def play():
    creds = service_account.Credentials.from_service_account_info(
        json.loads(os.environ["PLAY_SA_JSON"]),
        scopes=["https://www.googleapis.com/auth/androidpublisher"])
    s = AuthorizedSession(creds)
    root = ("https://androidpublisher.googleapis.com/androidpublisher/v3"
            f"/applications/{PKG}")
    # Subscriptions (and their base-plan offers) live on this path;
    # monetization/ is only for one-time products. Verified by 404s.
    base = f"{root}/subscriptions/{PKG}.{PRODUCT}"
    r = s.get(base)
    print("PLAY subscription", r.status_code)
    if not r.ok:
        FAILURES.append(f"play subscription read {r.status_code}")
        return
    plans = r.json().get("basePlans", [])
    plan = next((p for p in plans if p.get("state") == "ACTIVE"), plans[0])
    bp = plan["basePlanId"]
    regions = [rc["regionCode"] for rc in plan.get("regionalConfigs", [])]
    print("PLAY basePlan", bp, plan.get("state"), "regions", len(regions))

    def list_offers():
        rr = s.get(f"{base}/basePlans/{bp}/offers")
        print("PLAY offers list", rr.status_code, "bytes", len(rr.text))
        if not rr.ok or not rr.text.strip():
            return []
        return rr.json().get("subscriptionOffers", [])

    def is_trial(offer):
        return any(ph.get("duration") == "P7D" and any(
            "free" in rc for rc in ph.get("regionalConfigs", []))
            for ph in offer.get("phases", []))

    offers = list_offers()
    for o in offers:
        print("PLAY offer", o.get("offerId"), o.get("state"),
              "trial" if is_trial(o) else "")
    trial = next((o for o in offers if is_trial(o)), None)
    if trial and trial.get("state") == "ACTIVE":
        print("PLAY trial already ACTIVE:", trial["offerId"])
        return
    if not APPLY:
        print("PLAY trial missing/inactive; check mode, no write")
        return
    if trial is None:
        body = {
            "packageName": PKG,
            "productId": f"{PKG}.{PRODUCT}",
            "basePlanId": bp,
            "offerId": OFFER_ID,
            "phases": [{
                "recurrenceCount": 1,
                "duration": "P7D",
                "regionalConfigs": [{"regionCode": rc, "free": {}}
                                    for rc in regions],
                "otherRegionsConfig": {"free": {}},
            }],
            "targeting": {"acquisitionRule": {"scope": {
                "anySubscriptionInApp": {}}}},
            "regionalConfigs": [{"regionCode": rc,
                                 "newSubscriberAvailability": True}
                                for rc in regions],
            "otherRegionsConfig": {
                "otherRegionsNewSubscriberAvailability": True},
        }
        url = f"{base}/basePlans/{bp}/offers"
        r = s.post(url, params={"offerId": OFFER_ID}, json=body)
        if not r.ok:
            print("PLAY offer create retry with regionsVersion:",
                  r.status_code, r.text[:300])
            r = s.post(url, params={"offerId": OFFER_ID,
                                        "regionsVersion.version": "2026/01"},
                       json=body)
        print("PLAY offer create", r.status_code,
              "" if r.ok else r.text[:500])
        if not r.ok:
            FAILURES.append(f"play offer create {r.status_code}")
            return
        trial = r.json()
    if trial.get("state") != "ACTIVE":
        r = s.post(f"{base}/basePlans/{bp}/offers/{trial['offerId']}:activate",
                   json={})
        print("PLAY offer activate", r.status_code,
              "" if r.ok else r.text[:500])
        if not r.ok:
            FAILURES.append(f"play offer activate {r.status_code}")
            return
    offers = list_offers()
    trial = next((o for o in offers if is_trial(o)), None)
    print("PLAY trial verify", trial and (trial["offerId"], trial["state"],
          len(trial.get("regionalConfigs", []))))
    if not trial or trial.get("state") != "ACTIVE":
        FAILURES.append("play trial not ACTIVE after apply")


ASC = "https://api.appstoreconnect.apple.com"


def asc_token():
    now = int(time.time())
    return jwt.encode(
        {"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 900,
         "aud": "appstoreconnect-v1"},
        os.environ["ASC_KEY_P8"], algorithm="ES256",
        headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def asc(method, path, body=None, **params):
    for attempt in range(6):
        r = requests.request(
            method, ASC + path, params=params or None,
            headers={"Authorization": "Bearer " + asc_token(),
                     "Content-Type": "application/json"},
            data=None if body is None else json.dumps(body), timeout=60)
        if r.status_code != 429:
            return r.status_code, (r.json() if r.text else {})
        wait = min(60, 5 * (attempt + 1))
        print("ASC 429, backing off", wait, "s")
        time.sleep(wait)
    return r.status_code, {}


def asc_all(path, **params):
    out, url, p = [], path, dict(params, limit=200)
    while url:
        s, d = asc("GET", url, **p)
        if s >= 300:
            print("ASC GET", url, s, json.dumps(d)[:300])
            break
        out += d.get("data", [])
        nxt = (d.get("links") or {}).get("next")
        url = nxt.replace(ASC, "") if nxt else None
        p = {}
    return out


def apple():
    apps = asc_all("/v1/apps", **{"filter[bundleId]": BUNDLE})
    if not apps:
        FAILURES.append("apple app not found")
        return
    app = apps[0]["id"]
    sub = None
    for g in asc_all(f"/v1/apps/{app}/subscriptionGroups"):
        for cand in asc_all(f"/v1/subscriptionGroups/{g['id']}/subscriptions"):
            if cand["attributes"]["productId"] == f"{BUNDLE}.{PRODUCT}":
                sub = cand
    if not sub:
        FAILURES.append("apple yearly subscription not found")
        return
    print("APPLE subscription", sub["id"], sub["attributes"].get("state"))

    def existing():
        rows = asc_all(f"/v1/subscriptions/{sub['id']}/introductoryOffers",
                       include="territory")
        terr = set()
        for row in rows:
            a = row["attributes"]
            tid = (row.get("relationships", {}).get("territory", {})
                   .get("data", {}).get("id"))
            if a.get("offerMode") == "FREE_TRIAL" and \
                    a.get("duration") == "ONE_WEEK":
                terr.add(tid)
        return rows, terr

    rows, have = existing()
    print("APPLE intro offers", len(rows), "free-trial territories", len(have))
    territories = [t["id"] for t in asc_all("/v1/territories")]
    print("APPLE territories", len(territories))
    missing = [t for t in territories if t not in have]
    if not missing:
        print("APPLE trial already present in every territory")
        return
    if not APPLY:
        print("APPLE trial missing in", len(missing),
              "territories; check mode, no write")
        return
    today = datetime.datetime.now(datetime.timezone.utc).date().isoformat()
    created, failed = 0, []
    for terr in missing:
        body = {"data": {
            "type": "subscriptionIntroductoryOffers",
            "attributes": {"duration": "ONE_WEEK", "offerMode": "FREE_TRIAL",
                           "numberOfPeriods": 1, "startDate": today},
            "relationships": {
                "subscription": {"data": {"type": "subscriptions",
                                          "id": sub["id"]}},
                "territory": {"data": {"type": "territories", "id": terr}}}}}
        s, d = asc("POST", "/v1/subscriptionIntroductoryOffers", body)
        if s < 300:
            created += 1
        else:
            failed.append((terr, s, json.dumps(d)[:200]))
        time.sleep(0.35)  # pace under ASC rate limits
    print("APPLE trial created", created, "failed", len(failed))
    for f in failed[:10]:
        print("APPLE trial fail", f)
    rows, have = existing()
    print("APPLE trial verify: free-trial territories", len(have),
          "of", len(territories))
    # A handful of territories may reject offers (subscription not sold
    # there); the trial must at least cover the storefronts that matter.
    for must in ("USA", "TUR"):
        if must not in have:
            FAILURES.append(f"apple trial missing in {must}")
    if len(have) < 150:
        FAILURES.append(f"apple trial only in {len(have)} territories")


if __name__ == "__main__":
    print("MODE", "apply" if APPLY else "check")
    play()
    apple()
    if FAILURES:
        print("FAILURES", FAILURES)
        sys.exit(1)
    print("OK")
