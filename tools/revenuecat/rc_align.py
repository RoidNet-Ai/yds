#!/usr/bin/env python3
"""Inspect or align RevenueCat project configuration for yds.

Modes: inspect (read-only) | apply (idempotent writes).
Auth and store credentials come from CI secrets via env only; no secret
value is ever printed. Pushes the App Store Connect API key and the
In-App Purchase (subscription) key from CI secrets into the RevenueCat
iOS app, the Play service account if missing, creates any missing iOS
products, attaches them to the `pro` entitlement and to the matching
`welcome` offering packages, then re-reads and reports the flags.
Never submits anything for review.
"""
import json
import os
import sys
import urllib.error
import urllib.request

API = "https://api.revenuecat.com/v2"
PROJECT = os.environ.get("RC_PROJECT_ID", "projcc0dfba4")
BUNDLE = os.environ.get("BUNDLE_ID", "com.roidnet.yds")
PACKAGE = os.environ.get("PACKAGE_NAME", "com.roidnet.yds")
MODE = sys.argv[1] if len(sys.argv) > 1 else "inspect"

# Apple product ids are bundle-prefixed (tools/ios/asc_iap_align.py);
# Play ids are the bare names. Types mirror the stores.
IOS_PRODUCTS = {
    BUNDLE + ".pro_weekly": "subscription",
    BUNDLE + ".pro_monthly": "subscription",
    BUNDLE + ".pro_yearly": "subscription",
    BUNDLE + ".pro_yrdisc": "subscription",
    BUNDLE + ".pro_lifetime": "non_consumable",
    BUNDLE + ".pro_lifetime_discount": "non_consumable",
}
WELCOME_IOS = {
    "pro_yrdisc": BUNDLE + ".pro_yrdisc",
    "pro_lifetime_discount": BUNDLE + ".pro_lifetime_discount",
}

FAILURES = []


def call(method, path, body=None):
    url = path if path.startswith("http") else API + path
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, method=method, headers={
        "Authorization": "Bearer " + os.environ["REVENUECAT_DEV_KEY"],
        "Content-Type": "application/json",
        "Accept": "application/json",
    })
    try:
        with urllib.request.urlopen(req, timeout=60) as resp:
            raw = resp.read().decode("utf-8", "replace")
            return resp.status, (json.loads(raw) if raw else {})
    except urllib.error.HTTPError as e:
        raw = e.read().decode("utf-8", "replace")
        try:
            parsed = json.loads(raw)
        except json.JSONDecodeError:
            parsed = {"raw": raw[:500]}
        return e.code, parsed


def list_all(path):
    items, url = [], path + ("&" if "?" in path else "?") + "limit=100"
    while url:
        status, data = call("GET", url)
        if status >= 300:
            print("GET", url, "->", status, json.dumps(data)[:500])
            FAILURES.append(f"GET {path} {status}")
            break
        items += data.get("items", [])
        nxt = data.get("next_page")
        url = ("https://api.revenuecat.com" + nxt) if nxt else None
    return items


def flag_summary(app):
    """Only *_configured booleans and vendor presence; never values."""
    out = {}
    for section in ("app_store", "play_store"):
        sub = app.get(section) or {}
        for k, v in sub.items():
            if k.endswith("_configured"):
                out[f"{section}.{k}"] = v
            if "vendor" in k:
                out[f"{section}.{k}_present"] = bool(v)
    return out


def state():
    apps = list_all(f"/projects/{PROJECT}/apps")
    products = list_all(f"/projects/{PROJECT}/products")
    entitlements = list_all(f"/projects/{PROJECT}/entitlements")
    offerings = list_all(f"/projects/{PROJECT}/offerings")
    app_type = {a["id"]: a.get("type") for a in apps}
    prod_by_id = {p["id"]: p for p in products}
    print("APPS")
    for a in apps:
        ident = ((a.get("app_store") or {}).get("bundle_id")
                 or (a.get("play_store") or {}).get("package_name") or "")
        print(" ", a["id"], a.get("type"), a.get("name"), ident,
              json.dumps(flag_summary(a)))
    print("PRODUCTS", len(products))
    for p in sorted(products, key=lambda x: (str(app_type.get(x.get("app_id"))),
                                             x.get("store_identifier", ""))):
        print(" ", app_type.get(p.get("app_id")), p.get("store_identifier"),
              p.get("type"), p.get("state"), p["id"])
    print("ENTITLEMENTS")
    ent_products = {}
    for e in entitlements:
        attached = list_all(f"/projects/{PROJECT}/entitlements/{e['id']}/products")
        ids = [x.get("id") or x.get("product_id") for x in attached]
        ent_products[e.get("lookup_key")] = ids
        print(" ", e.get("lookup_key"), e["id"], "products:",
              sorted(f"{app_type.get(prod_by_id[i].get('app_id'))}:"
                     f"{prod_by_id[i].get('store_identifier')}"
                     for i in ids if i in prod_by_id))
    print("OFFERINGS")
    offering_packages = {}
    for o in offerings:
        pkgs = list_all(f"/projects/{PROJECT}/offerings/{o['id']}/packages")
        offering_packages[o.get("lookup_key")] = (o, pkgs)
        print(" ", o.get("lookup_key"), o["id"], "current=", o.get("is_current"))
        for pkg in pkgs:
            attached = list_all(f"/projects/{PROJECT}/packages/{pkg['id']}/products")
            desc = []
            for x in attached:
                pid = (x.get("product_id") or x.get("id")
                       or (x.get("product") or {}).get("id"))
                p = prod_by_id.get(pid, {})
                desc.append(f"{app_type.get(p.get('app_id'))}:"
                            f"{p.get('store_identifier')}"
                            f"[{x.get('eligibility_criteria')}]")
            print("    pkg", pkg.get("lookup_key"), pkg["id"], sorted(desc))
    return apps, products, entitlements, offerings, offering_packages


def normalize_pem(value):
    v = (value or "").strip().strip('"').strip("'")
    v = v.replace("\\n", "\n").strip()
    if "BEGIN" not in v:
        body = "".join(v.split())
        lines = [body[i:i + 64] for i in range(0, len(body), 64)]
        v = "-----BEGIN PRIVATE KEY-----\n" + "\n".join(lines) \
            + "\n-----END PRIVATE KEY-----"
    return v + "\n"


def write(label, method, path, body):
    status, data = call(method, path, body)
    print(label, "->", status)
    if status >= 300:
        print("  ERROR", json.dumps(data)[:600])
        FAILURES.append(f"{label} {status}")
    return status, data


def apply(apps, products, entitlements, offering_packages):
    ios = next((a for a in apps if a.get("type") == "app_store"
                and (a.get("app_store") or {}).get("bundle_id") == BUNDLE), None)
    play = next((a for a in apps if a.get("type") == "play_store"
                 and (a.get("play_store") or {}).get("package_name") == PACKAGE), None)
    if not ios:
        print("iOS app not found in RevenueCat project"); FAILURES.append("ios app missing")
        return
    present = {k: bool(os.environ.get(k)) for k in (
        "ASC_KEY_P8", "ASC_SUBSCRIPTION_KEY_P8", "ASC_SUBSCRIPTION_KEY_ID",
        "ASC_SUBSCRIPTION_ISSUER_ID", "GOOGLE_PLAY_SERVICE_ACCOUNT_JSON",
        "ASC_VENDOR_NUMBER")}
    print("secret presence (names only):", json.dumps(present))

    app_store = {"bundle_id": BUNDLE}
    if present["ASC_KEY_P8"]:
        app_store["app_store_connect_api_key"] = normalize_pem(os.environ["ASC_KEY_P8"])
        app_store["app_store_connect_api_key_id"] = os.environ["ASC_KEY_ID"]
        app_store["app_store_connect_api_key_issuer"] = os.environ["ASC_ISSUER_ID"]
    if present["ASC_SUBSCRIPTION_KEY_P8"]:
        app_store["subscription_private_key"] = normalize_pem(
            os.environ["ASC_SUBSCRIPTION_KEY_P8"])
        app_store["subscription_key_id"] = os.environ["ASC_SUBSCRIPTION_KEY_ID"]
        app_store["subscription_key_issuer"] = os.environ["ASC_SUBSCRIPTION_ISSUER_ID"]
    if present["ASC_VENDOR_NUMBER"]:
        app_store["app_store_connect_vendor_number"] = os.environ["ASC_VENDOR_NUMBER"]
    write("update iOS app credentials", "POST",
          f"/projects/{PROJECT}/apps/{ios['id']}", {"app_store": app_store})

    if play:
        flags = flag_summary(play)
        sa_ok = any(v for k, v in flags.items() if "service_account" in k)
        if sa_ok:
            print("Play service account already configured; not rewriting")
        elif present["GOOGLE_PLAY_SERVICE_ACCOUNT_JSON"]:
            write("update Play app service account", "POST",
                  f"/projects/{PROJECT}/apps/{play['id']}",
                  {"play_store": {"package_name": PACKAGE,
                                  "play_service_account_credentials_json":
                                      os.environ["GOOGLE_PLAY_SERVICE_ACCOUNT_JSON"]}})
        else:
            print("Play SA missing and no JSON secret present")
            FAILURES.append("play sa missing")

    # Create any missing iOS products.
    by_key = {(p.get("app_id"), p.get("store_identifier")): p for p in products}
    ios_product_ids = {}
    for store_id, ptype in IOS_PRODUCTS.items():
        existing = by_key.get((ios["id"], store_id))
        if existing:
            ios_product_ids[store_id] = existing["id"]
            print("product exists", store_id, existing["id"])
        else:
            status, data = write(f"create product {store_id}", "POST",
                                 f"/projects/{PROJECT}/products",
                                 {"store_identifier": store_id,
                                  "app_id": ios["id"], "type": ptype,
                                  "display_name": store_id.rsplit(".", 1)[-1]})
            if status < 300 and data.get("id"):
                ios_product_ids[store_id] = data["id"]

    # Attach all iOS products to the pro entitlement (idempotent).
    pro = next((e for e in entitlements if e.get("lookup_key") == "pro"), None)
    if pro and ios_product_ids:
        write("attach iOS products to entitlement pro", "POST",
              f"/projects/{PROJECT}/entitlements/{pro['id']}/actions/attach_products",
              {"product_ids": sorted(ios_product_ids.values())})
    elif not pro:
        print("entitlement pro not found"); FAILURES.append("entitlement pro missing")

    # Attach welcome iOS products to the welcome packages that already
    # carry the matching Play product.
    welcome = offering_packages.get("welcome")
    if welcome:
        _, pkgs = welcome
        prod_by_id = {p["id"]: p for p in products}
        for pkg in pkgs:
            attached = list_all(f"/projects/{PROJECT}/packages/{pkg['id']}/products")
            attached_ids = {(x.get("product_id") or x.get("id")
                             or (x.get("product") or {}).get("id"))
                            for x in attached}
            play_store_ids = {prod_by_id[i].get("store_identifier", "")
                              for i in attached_ids if i in prod_by_id}
            for bare, ios_store_id in WELCOME_IOS.items():
                if not any(s == bare or s.startswith(bare + ":")
                           or ("." + bare) in s
                           for s in play_store_ids):
                    continue
                pid = ios_product_ids.get(ios_store_id)
                if not pid:
                    print("welcome: iOS product id unknown for", ios_store_id)
                    FAILURES.append(f"welcome {ios_store_id} unknown")
                elif pid in attached_ids:
                    print("welcome pkg", pkg.get("lookup_key"),
                          "already has", ios_store_id)
                else:
                    write(f"attach {ios_store_id} to welcome pkg "
                          f"{pkg.get('lookup_key')}", "POST",
                          f"/projects/{PROJECT}/packages/{pkg['id']}"
                          "/actions/attach_products",
                          {"products": [{"product_id": pid,
                                         "eligibility_criteria": "all"}]})
    else:
        print("welcome offering not found"); FAILURES.append("welcome missing")


def main():
    if not os.environ.get("REVENUECAT_DEV_KEY"):
        print("REVENUECAT_DEV_KEY secret is empty/missing")
        return 1
    print(f"mode={MODE} project={PROJECT}")
    print("== BEFORE ==")
    apps, products, entitlements, offerings, offering_packages = state()
    if MODE == "apply":
        print("== APPLY ==")
        apply(apps, products, entitlements, offering_packages)
        print("== AFTER ==")
        state()
    if FAILURES:
        print("FAILURES:", FAILURES)
        return 1
    print("OK")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
