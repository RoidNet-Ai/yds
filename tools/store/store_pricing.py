#!/usr/bin/env python3
"""Apply competitor-study prices to Play + Apple (idempotent-ish).

Targets (Muhammad pricing rule, YDS competitor study 2026-12-12):
competitors with 4,500-7,500 questions charge TRY 99.99-199.99/mo and
TRY 399.99-999.99/yr; we have 560 questions, 196 free, tr/en/ar UI.
Price at/below market median, TRY set manually (Turkish audience).

  weekly            USD 0.99   TRY 49.99
  monthly           USD 1.99   TRY 99.99
  yearly            USD 9.99   TRY 499.99
  yearly discount   USD 6.99   TRY 349.99
  lifetime          USD 19.99  TRY 899.99
  lifetime discount USD 14.99  TRY 649.99

Play: scale every regional price by target/current USD ratio, then set
US and TR exactly. Apple subscriptions: new price per territory from
the USA point's equalizations, TUR overridden to the TRY target,
startDate two days out (Apple rejects same-day price changes).
Apple IAP: new price schedule, base USA + manual TUR.
Never submits for review. Credentials from CI secrets; never printed.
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
TARGETS = {  # name: (USD, TRY)
    "pro_weekly": (0.99, 49.99),
    "pro_monthly": (1.99, 99.99),
    "pro_yearly": (9.99, 499.99),
    "pro_yrdisc": (6.99, 349.99),
    "pro_lifetime": (19.99, 899.99),
    "pro_lifetime_discount": (14.99, 649.99),
}
SUBS = ["pro_weekly", "pro_monthly", "pro_yearly", "pro_yrdisc"]
FAILURES = []


def price_value(p):
    return int(p.get("units", "0")) + p.get("nanos", 0) / 1e9


def make_price(currency, value):
    units = int(value)
    nanos = int(round((value - units) * 1e9))
    if nanos == 1000000000:
        units, nanos = units + 1, 0
    out = {"currencyCode": currency, "units": str(units)}
    if nanos:
        out["nanos"] = nanos
    return out


def scaled(p, factor):
    cur = p["currencyCode"]
    v = price_value(p) * factor
    if cur in ("USD", "EUR"):
        v = round(v) - 0.01 if v >= 10 else round(v, 2)
    elif p.get("nanos"):
        v = round(v, 2)
    else:
        v = round(v)
    return make_price(cur, max(v, 0.01 if p.get("nanos") or cur in ("USD", "EUR") else 1))


def play_session():
    creds = service_account.Credentials.from_service_account_info(
        json.loads(os.environ["PLAY_SA_JSON"]),
        scopes=["https://www.googleapis.com/auth/androidpublisher"])
    return AuthorizedSession(creds)


def play_apply():
    s = play_session()
    base = ("https://androidpublisher.googleapis.com/androidpublisher/v3"
            f"/applications/{PKG}")
    for name in SUBS:
        usd, try_ = TARGETS[name]
        pid = f"{PKG}.{name}"
        r = s.get(f"{base}/subscriptions/{pid}")
        if not r.ok:
            print("PLAY sub read fail", name, r.status_code, r.text[:300])
            FAILURES.append(f"play {name} read")
            continue
        sub = r.json()
        bp = sub["basePlans"][0]
        us = next(rc for rc in bp["regionalConfigs"] if rc["regionCode"] == "US")
        factor = usd / price_value(us["price"])
        for rc in bp["regionalConfigs"]:
            if rc["regionCode"] == "US":
                rc["price"] = make_price("USD", usd)
            elif rc["regionCode"] == "TR":
                rc["price"] = make_price("TRY", try_)
            else:
                rc["price"] = scaled(rc["price"], factor)
        other = bp.get("otherRegionsConfig")
        if other:
            other["usdPrice"] = make_price("USD", usd)
            if other.get("eurPrice"):
                other["eurPrice"] = scaled(other["eurPrice"], factor)
        r = s.patch(f"{base}/subscriptions/{pid}",
                    params={"updateMask": "basePlans",
                            "regionsVersion.version": "2026/01"},
                    json=sub)
        print("PLAY sub patch", name, "factor", round(factor, 3), "->",
              r.status_code, "" if r.ok else r.text[:400])
        if not r.ok:
            FAILURES.append(f"play {name} patch {r.status_code}")
    for name in ("pro_lifetime", "pro_lifetime_discount"):
        usd, try_ = TARGETS[name]
        pid = f"{PKG}.{name}"
        r = s.get(f"{base}/oneTimeProducts/{pid}")
        if not r.ok:
            print("PLAY otp read fail", name, r.status_code, r.text[:300])
            FAILURES.append(f"play {name} read")
            continue
        otp = r.json()
        po = otp["purchaseOptions"][0]
        us = next(rc for rc in po["regionalPricingAndAvailabilityConfigs"]
                  if rc["regionCode"] == "US")
        factor = usd / price_value(us["price"])
        for rc in po["regionalPricingAndAvailabilityConfigs"]:
            if rc["regionCode"] == "US":
                rc["price"] = make_price("USD", usd)
            elif rc["regionCode"] == "TR":
                rc["price"] = make_price("TRY", try_)
            else:
                rc["price"] = scaled(rc["price"], factor)
        new = po.get("newRegionsConfig")
        if new:
            new["usdPrice"] = make_price("USD", usd)
            if new.get("eurPrice"):
                new["eurPrice"] = scaled(new["eurPrice"], factor)
        rv = otp.get("regionsVersion", {}).get("version", "2026/01")
        r = s.post(f"{base}/oneTimeProducts:batchUpdate", json={"requests": [{
            "oneTimeProduct": otp, "updateMask": "purchaseOptions",
            "regionsVersion": {"version": rv},
            "latencyTolerance": "PRODUCT_UPDATE_LATENCY_TOLERANCE_LATENCY_TOLERANT"}]})
        print("PLAY otp update", name, "factor", round(factor, 3), "->",
              r.status_code, "" if r.ok else r.text[:400])
        if not r.ok:
            FAILURES.append(f"play {name} update {r.status_code}")


ASC = "https://api.appstoreconnect.apple.com"


def asc_token():
    now = int(time.time())
    return jwt.encode(
        {"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 900,
         "aud": "appstoreconnect-v1"},
        os.environ["ASC_KEY_P8"], algorithm="ES256",
        headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def asc(method, path, body=None, **params):
    # ASC rate-limits bursts (429 on the first pricing run); back off.
    for attempt in range(6):
        r = requests.request(method, ASC + path, params=params or None,
                             json=body,
                             headers={"Authorization": "Bearer " + asc_token()},
                             timeout=60)
        if r.status_code != 429:
            break
        wait = 20 * (attempt + 1)
        print("ASC 429, waiting", wait, "s")
        time.sleep(wait)
    try:
        data = r.json() if r.text else {}
    except ValueError:
        data = {"raw": r.text[:400]}
    return r.status_code, data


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


def nearest(points, target):
    best = None
    for pp in points:
        price = float(pp["attributes"]["customerPrice"])
        if best is None or abs(price - target) < abs(best[1] - target):
            best = (pp, price)
    return best


def ter_of(e):
    t = (e["attributes"].get("territory")
         or e.get("relationships", {}).get("territory", {})
         .get("data", {}).get("id"))
    if not t:
        import base64
        try:
            pad = "=" * (-len(e["id"]) % 4)
            t = json.loads(base64.urlsafe_b64decode(e["id"] + pad)).get("t")
        except Exception:
            t = None
    return t


def apple_apply():
    apps = asc_all("/v1/apps", **{"filter[bundleId]": BUNDLE})
    if not apps:
        print("APPLE app not found")
        FAILURES.append("apple app missing")
        return
    app = apps[0]
    subs = {}
    for g in asc_all(f"/v1/apps/{app['id']}/subscriptionGroups"):
        for sub in asc_all(f"/v1/subscriptionGroups/{g['id']}/subscriptions"):
            subs[sub["attributes"]["productId"]] = sub
    iaps = {i["attributes"]["productId"]: i
            for i in asc_all(f"/v1/apps/{app['id']}/inAppPurchasesV2")}
    start = (datetime.date.today() + datetime.timedelta(days=2)).isoformat()
    print("APPLE price startDate", start)
    for name in SUBS:
        usd, try_ = TARGETS[name]
        sub = subs.get(f"{BUNDLE}.{name}")
        if not sub:
            print("APPLE sub missing", name)
            FAILURES.append(f"apple {name} missing")
            continue
        pts = asc_all(f"/v1/subscriptions/{sub['id']}/pricePoints",
                      **{"filter[territory]": "USA"})
        pp, price = nearest(pts, usd)
        eq = asc_all(f"/v1/subscriptionPricePoints/{pp['id']}/equalizations")
        targets = [(pp, "USA")]
        for e in eq:
            ter = ter_of(e)
            if ter and ter != "USA":
                targets.append((e, ter))
        # Override TUR with the manual TRY target point.
        tur_pts = asc_all(f"/v1/subscriptions/{sub['id']}/pricePoints",
                          **{"filter[territory]": "TUR"})
        tur_pp, tur_price = nearest(tur_pts, try_)
        targets = [(p, t) for p, t in targets if t != "TUR"] + [(tur_pp, "TUR")]
        ok = conflict = other = 0
        for epp, ter in targets:
            time.sleep(0.35)
            s, d = asc("POST", "/v1/subscriptionPrices", {"data": {
                "type": "subscriptionPrices",
                "attributes": {"startDate": start,
                               "preserveCurrentPrice": False},
                "relationships": {
                    "subscription": {"data": {"type": "subscriptions",
                                              "id": sub["id"]}},
                    "subscriptionPricePoint": {"data": {
                        "type": "subscriptionPricePoints", "id": epp["id"]}},
                    "territory": {"data": {"type": "territories",
                                           "id": ter}}}}})
            if s < 300:
                ok += 1
            elif s == 409:
                conflict += 1
            else:
                other += 1
                if other <= 2:
                    print("  price fail", name, ter, s, json.dumps(d)[:300])
        print("APPLE sub prices", name, "USA", price, "TUR", tur_price,
              "created", ok, "conflict", conflict, "other", other,
              "/", len(targets))
        if other:
            FAILURES.append(f"apple {name} prices {other} failed")
    for name in ("pro_lifetime", "pro_lifetime_discount"):
        usd, try_ = TARGETS[name]
        iap = iaps.get(f"{BUNDLE}.{name}")
        if not iap:
            print("APPLE iap missing", name)
            FAILURES.append(f"apple {name} missing")
            continue
        pts = asc_all(f"/v2/inAppPurchases/{iap['id']}/pricePoints",
                      **{"filter[territory]": "USA"})
        pp, price = nearest(pts, usd)
        tur_pts = asc_all(f"/v2/inAppPurchases/{iap['id']}/pricePoints",
                          **{"filter[territory]": "TUR"})
        tur_pp, tur_price = nearest(tur_pts, try_)
        included = []
        manual = []
        for idx, point in enumerate((pp, tur_pp), 1):
            key = f"${{price{idx}}}"
            manual.append({"type": "inAppPurchasePrices", "id": key})
            included.append({
                "type": "inAppPurchasePrices", "id": key,
                "attributes": {"startDate": None},
                "relationships": {"inAppPurchasePricePoint": {"data": {
                    "type": "inAppPurchasePricePoints", "id": point["id"]}}}})
        s, d = asc("POST", "/v1/inAppPurchasePriceSchedules", {
            "data": {"type": "inAppPurchasePriceSchedules",
                     "relationships": {
                         "inAppPurchase": {"data": {
                             "type": "inAppPurchases", "id": iap["id"]}},
                         "baseTerritory": {"data": {
                             "type": "territories", "id": "USA"}},
                         "manualPrices": {"data": manual}}},
            "included": included})
        print("APPLE iap schedule", name, "USA", price, "TUR", tur_price,
              "->", s, "" if s < 300 else json.dumps(d)[:400])
        if s >= 300:
            FAILURES.append(f"apple {name} schedule {s}")


if __name__ == "__main__":
    play_apply()
    apple_apply()
    if FAILURES:
        print("FAILURES:", FAILURES)
        sys.exit(1)
    print("OK")
