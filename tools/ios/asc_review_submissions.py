#!/usr/bin/env python3
"""Inspect / clean up App Store Connect review submissions for this app.

Modes:
  inspect  (default) read-only: list every reviewSubmission, its state and
           items, plus version and product states. Writes nothing.
  cleanup  delete erroneous DRAFT submissions only. Hard safety rules:
             * a submission containing an appStoreVersion item is NEVER
               touched (that is the live version submission);
             * a submission whose state is not READY_FOR_REVIEW (Apple's
               draft state) is NEVER touched;
             * the expected app id and the protected version string/state
               are verified before and after; cleanup aborts if the
               protected version is not WAITING_FOR_REVIEW before.

Auth comes from the environment only (ASC_KEY_P8 / ASC_KEY_ID /
ASC_ISSUER_ID). No secret value is ever printed.
"""
import argparse
import json
import os
import sys
import time

import jwt
import requests

API = "https://api.appstoreconnect.apple.com"
BUNDLE_ID = os.environ.get("BUNDLE_ID", "com.roidnet.yds")
EXPECTED_APP_ID = os.environ.get("EXPECTED_APP_ID", "6844229083")
PROTECTED_VERSION = os.environ.get("PROTECTED_VERSION", "1.0.5")
DRAFT_STATE = "READY_FOR_REVIEW"


def token():
    now = int(time.time())
    return jwt.encode(
        {"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 900,
         "aud": "appstoreconnect-v1"},
        os.environ["ASC_KEY_P8"], algorithm="ES256",
        headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})


def call(method, path, body=None, **params):
    r = requests.request(
        method, API + path,
        headers={"Authorization": "Bearer " + token(),
                 "Content-Type": "application/json"},
        params=params or None,
        data=json.dumps(body) if body is not None else None,
        timeout=60)
    print("%s %s -> %s" % (method, path, r.status_code))
    if r.status_code >= 300:
        print("ERROR BODY:", r.text[:1500])
        return r.status_code, None
    if r.status_code == 204 or not r.text:
        return r.status_code, {}
    return r.status_code, r.json()


def get_all(path, **params):
    """Follow pagination; returns (status, data list, included list)."""
    params.setdefault("limit", 200)
    data, included, url, first = [], [], API + path, True
    while url:
        r = requests.get(url, headers={"Authorization": "Bearer " + token()},
                         params=params if first else None, timeout=60)
        print("GET %s -> %s" % (path if first else url, r.status_code))
        if r.status_code >= 300:
            print("ERROR BODY:", r.text[:1500])
            return r.status_code, data, included
        body = r.json()
        data.extend(body.get("data", []))
        included.extend(body.get("included", []))
        url = body.get("links", {}).get("next")
        first = False
    return 200, data, included


def find_app():
    _, apps, _ = get_all("/v1/apps", **{"filter[bundleId]": BUNDLE_ID})
    if not apps:
        print("APP NOT FOUND for bundle", BUNDLE_ID)
        sys.exit(1)
    app = apps[0]
    print("APP", app["id"], app["attributes"].get("bundleId"),
          app["attributes"].get("name"))
    if EXPECTED_APP_ID and app["id"] != EXPECTED_APP_ID:
        print("ABORT: app id %s != expected %s" % (app["id"], EXPECTED_APP_ID))
        sys.exit(1)
    return app["id"]


def versions(app_id):
    _, vers, _ = get_all("/v1/apps/%s/appStoreVersions" % app_id)
    out = {}
    for v in vers:
        a = v["attributes"]
        out[v["id"]] = a
        print("VERSION id=%s version=%s state=%s releaseType=%s platform=%s"
              % (v["id"], a.get("versionString"), a.get("appStoreState"),
                 a.get("releaseType"), a.get("platform")))
    return out


def products(app_id):
    rows = []
    _, iaps, _ = get_all("/v1/apps/%s/inAppPurchasesV2" % app_id)
    for iap in iaps:
        a = iap["attributes"]
        rows.append((iap["id"], a.get("productId")))
        print("IAP id=%s productId=%s state=%s type=%s"
              % (iap["id"], a.get("productId"), a.get("state"),
                 a.get("inAppPurchaseType")))
    _, groups, _ = get_all("/v1/apps/%s/subscriptionGroups" % app_id)
    for g in groups:
        _, subs, _ = get_all("/v1/subscriptionGroups/%s/subscriptions" % g["id"])
        for sub in subs:
            a = sub["attributes"]
            rows.append((sub["id"], a.get("productId")))
            print("SUB id=%s productId=%s state=%s period=%s"
                  % (sub["id"], a.get("productId"), a.get("state"),
                     a.get("subscriptionPeriod")))
    return rows


ITEM_RELATIONSHIPS = ("appStoreVersion", "subscription", "inAppPurchaseV2",
                      "inAppPurchase", "appCustomProductPageVersion", "appEvent")
# Only these are valid include names on the items endpoint (Apple 400s on
# 'subscription' / 'inAppPurchaseV2'); product refs are labelled from the
# product id map instead.
ITEM_INCLUDE = "appStoreVersion,appCustomProductPageVersion,appEvent"


def submissions(app_id, version_map, product_map=None):
    """Return list of dicts: id, state, submittedDate, items[(item_id, rel, ref_id, label)]."""
    _, subs, _ = get_all("/v1/apps/%s/reviewSubmissions" % app_id)
    result = []
    for sub in subs:
        a = sub["attributes"]
        status, items, included = get_all(
            "/v1/reviewSubmissions/%s/items" % sub["id"], include=ITEM_INCLUDE)
        items_ok = status < 300
        inc = {(i["type"], i["id"]): i.get("attributes", {}) for i in included}
        rows = []
        for item in items:
            rels = item.get("relationships", {})
            found = []
            for rel in ITEM_RELATIONSHIPS:
                ref = (rels.get(rel) or {}).get("data")
                if ref:
                    attrs = inc.get((ref["type"], ref["id"]), {})
                    label = (attrs.get("versionString")
                             or attrs.get("productId")
                             or attrs.get("name") or "")
                    if rel == "appStoreVersion" and ref["id"] in version_map:
                        label = version_map[ref["id"]].get("versionString", label)
                    if product_map and ref["id"] in product_map:
                        label = product_map[ref["id"]]
                    found.append((rel, ref["type"], ref["id"], label))
            state = item.get("attributes", {}).get("state")
            rows.append({"item_id": item["id"], "state": state, "refs": found,
                         "raw_rels": {k: (v or {}).get("data")
                                      for k, v in rels.items()}})
        entry = {"id": sub["id"], "state": a.get("state"), "items_ok": items_ok,
                 "platform": a.get("platform"),
                 "submittedDate": a.get("submittedDate"), "items": rows}
        result.append(entry)
        print("SUBMISSION id=%s state=%s platform=%s submittedDate=%s items=%d"
              % (entry["id"], entry["state"], entry["platform"],
                 entry["submittedDate"], len(rows)))
        for row in rows:
            if not any(rel == "appStoreVersion" for rel, _, _, _ in row["refs"]):
                # Product identity is not in the items relationships; fetch
                # the single item to document what a draft actually holds.
                _, single = call("GET", "/v1/reviewSubmissionItems/%s"
                                 % row["item_id"])
                if single:
                    print("  ITEM-DETAIL", json.dumps(single.get("data", {}))[:900])
            for rel, rtype, rid, label in row["refs"]:
                print("  ITEM id=%s state=%s rel=%s type=%s ref=%s label=%s"
                      % (row["item_id"], row["state"], rel, rtype, rid, label))
            if not row["refs"]:
                print("  ITEM id=%s state=%s (no known relationship) raw=%s"
                      % (row["item_id"], row["state"],
                         json.dumps(row.get("raw_rels", {}))[:600]))
    print("TOTAL SUBMISSIONS:", len(result))
    return result


def snapshot(app_id, title):
    print("=" * 20, title, "=" * 20)
    version_map = versions(app_id)
    prods = products(app_id)
    product_map = {pid: label for pid, label in prods}
    subs = submissions(app_id, version_map, product_map)
    return version_map, subs, prods


def protected_version_state(version_map):
    for vid, a in version_map.items():
        if a.get("versionString") == PROTECTED_VERSION:
            return vid, a.get("appStoreState")
    return None, None


def cleanup(app_id):
    version_map, subs, _ = snapshot(app_id, "BEFORE")
    vid, vstate = protected_version_state(version_map)
    print("PROTECTED VERSION %s id=%s state=%s" % (PROTECTED_VERSION, vid, vstate))
    if vstate != "WAITING_FOR_REVIEW":
        print("ABORT: protected version is not WAITING_FOR_REVIEW; "
              "refusing to delete anything.")
        return 1

    if any(not s["items_ok"] for s in subs):
        print("ABORT: could not list items of every submission; "
              "refusing to delete blind.")
        return 1
    deleted, kept, failed = [], [], []
    for sub in subs:
        has_version = any(rel == "appStoreVersion"
                          for row in sub["items"] for rel, _, _, _ in row["refs"])
        if has_version:
            print("KEEP (contains appStoreVersion, never touched):", sub["id"],
                  sub["state"])
            kept.append(sub["id"])
            continue
        if sub["state"] != DRAFT_STATE:
            print("KEEP (state %s is not draft %s):" % (sub["state"], DRAFT_STATE),
                  sub["id"])
            kept.append(sub["id"])
            continue
        print("DELETING draft submission", sub["id"], "items:", len(sub["items"]))
        status, _ = call("DELETE", "/v1/reviewSubmissions/%s" % sub["id"])
        if status >= 300:
            # Apple forbids DELETE on reviewSubmissions (403: CREATE,
            # GET_COLLECTION, GET_INSTANCE, UPDATE only). Remove the items,
            # then cancel the now-empty draft via UPDATE.
            print("Direct delete refused; removing items, then cancelling draft.")
            for row in sub["items"]:
                call("DELETE", "/v1/reviewSubmissionItems/%s" % row["item_id"])
            status, body = call(
                "PATCH", "/v1/reviewSubmissions/%s" % sub["id"],
                {"data": {"type": "reviewSubmissions", "id": sub["id"],
                          "attributes": {"canceled": True}}})
            if body:
                print("CANCEL RESULT", sub["id"],
                      body.get("data", {}).get("attributes"))
        if status < 300:
            deleted.append(sub["id"])
        else:
            failed.append((sub["id"], status))

    print("DELETED:", deleted)
    print("KEPT:", kept)
    print("FAILED:", failed)

    version_map2, subs2, _ = snapshot(app_id, "AFTER")
    vid2, vstate2 = protected_version_state(version_map2)
    print("PROTECTED VERSION AFTER %s id=%s state=%s"
          % (PROTECTED_VERSION, vid2, vstate2))
    remaining_drafts = [s["id"] for s in subs2 if s["state"] == DRAFT_STATE]
    print("REMAINING DRAFTS:", remaining_drafts)
    if vstate2 != "WAITING_FOR_REVIEW":
        print("ALARM: protected version state changed!")
        return 1
    return 1 if failed else 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--mode", choices=("inspect", "cleanup"), default="inspect")
    args = ap.parse_args()
    app_id = find_app()
    if args.mode == "inspect":
        snapshot(app_id, "INSPECT (read-only)")
        return 0
    return cleanup(app_id)


if __name__ == "__main__":
    raise SystemExit(main())
