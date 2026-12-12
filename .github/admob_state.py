# Read-only AdMob state check: verifies OAuth scopes and lists account inventory.
# Secrets come from environment variables only and are never printed.
import json
import os
import sys
import urllib.error
import urllib.parse
import urllib.request

PACKAGE = sys.argv[1] if len(sys.argv) > 1 else "com.roidnet.yds"
READONLY_SCOPE = "https://www.googleapis.com/auth/admob.readonly"
MONETIZATION_SCOPE = "https://www.googleapis.com/auth/admob.monetization"


def http(method, url, data=None, headers=None):
    body = urllib.parse.urlencode(data).encode() if data else None
    req = urllib.request.Request(url, data=body, method=method, headers=headers or {})
    try:
        with urllib.request.urlopen(req, timeout=60) as resp:
            return resp.status, json.loads(resp.read().decode() or "{}")
    except urllib.error.HTTPError as exc:
        raw = exc.read().decode(errors="replace")
        try:
            payload = json.loads(raw or "{}")
        except json.JSONDecodeError:
            payload = {"raw": raw[:300]}
        return exc.code, payload


def main():
    missing = [n for n in ("ADMOB_CLIENT_ID", "ADMOB_CLIENT_SECRET", "ADMOB_REFRESH_TOKEN")
               if not os.environ.get(n, "").strip()]
    if missing:
        print("RESULT missing_secrets", ",".join(missing))
        return 1
    print("SECRETS present ADMOB_CLIENT_ID,ADMOB_CLIENT_SECRET,ADMOB_REFRESH_TOKEN")

    # Exchange the refresh token for a short-lived access token.
    status, token = http("POST", "https://oauth2.googleapis.com/token", data={
        "client_id": os.environ["ADMOB_CLIENT_ID"].strip(),
        "client_secret": os.environ["ADMOB_CLIENT_SECRET"].strip(),
        "refresh_token": os.environ["ADMOB_REFRESH_TOKEN"].strip(),
        "grant_type": "refresh_token",
    })
    print("TOKEN_EXCHANGE", status)
    if status != 200 or "access_token" not in token:
        print("RESULT token_exchange_failed", token.get("error", "unknown"),
              str(token.get("error_description", ""))[:200])
        return 1
    access = token["access_token"]
    granted = token.get("scope", "")

    # Confirm granted scopes through tokeninfo (never prints the token itself).
    q = urllib.parse.urlencode({"access_token": access})
    status, info = http("GET", f"https://oauth2.googleapis.com/tokeninfo?{q}")
    print("TOKENINFO", status)
    if status == 200 and info.get("scope"):
        granted = info["scope"]
    scopes = granted.split()
    print("SCOPES", " ".join(scopes) if scopes else "(none reported)")
    print("SCOPE_READONLY", READONLY_SCOPE in scopes)
    print("SCOPE_MONETIZATION", MONETIZATION_SCOPE in scopes)

    auth = {"Authorization": f"Bearer {access}"}
    status, accounts = http("GET", "https://admob.googleapis.com/v1/accounts", headers=auth)
    print("ACCOUNTS", status)
    if status != 200:
        print("RESULT accounts_failed", json.dumps(accounts)[:300])
        return 1
    accts = accounts.get("account", [])
    print("ACCOUNTS_COUNT", len(accts))
    if not accts:
        print("RESULT no_accounts")
        return 1

    for acct in accts:
        name = acct.get("name", "")
        print("ACCOUNT", name, "publisherId=" + str(acct.get("publisherId", "")),
              "currency=" + str(acct.get("currencyCode", "")),
              "timezone=" + str(acct.get("reportingTimeZone", "")))

        def list_all(resource, key):
            items, page = [], None
            for _ in range(50):
                params = {"pageSize": "100"}
                if page:
                    params["pageToken"] = page
                url = (f"https://admob.googleapis.com/v1/{name}/{resource}?"
                       + urllib.parse.urlencode(params))
                st, payload = http("GET", url, headers=auth)
                if st != 200:
                    print(resource.upper(), st, json.dumps(payload)[:300])
                    return None
                items.extend(payload.get(key, []))
                page = payload.get("nextPageToken")
                if not page:
                    break
            return items

        apps = list_all("apps", "apps")
        if apps is None:
            return 1
        print("APPS_COUNT", len(apps))
        for app in apps:
            linked = app.get("linkedAppInfo", {}) or {}
            manual = app.get("manualAppInfo", {}) or {}
            print("APP", app.get("appId", ""), app.get("platform", ""),
                  repr(app.get("displayName", "") or manual.get("displayName", "")),
                  "linked=" + str(linked.get("platformAppId", "")))

        units = list_all("adUnits", "adUnits")
        if units is None:
            return 1
        print("ADUNITS_COUNT", len(units))
        for unit in units[:10]:
            print("ADUNIT", unit.get("adUnitId", ""), unit.get("adFormat", ""),
                  repr(unit.get("displayName", "")), "appId=" + str(unit.get("appId", "")))

        # Locate the requested app by package id or display name (all platforms).
        matches = []
        for app in apps:
            linked = app.get("linkedAppInfo", {}) or {}
            manual = app.get("manualAppInfo", {}) or {}
            hay = " ".join(str(x) for x in (linked.get("platformAppId", ""),
                                            app.get("displayName", ""),
                                            linked.get("displayName", ""),
                                            manual.get("displayName", "")))
            if PACKAGE in hay or PACKAGE.rsplit(".", 1)[-1] in hay.lower():
                matches.append(app)
        print("TARGET_PACKAGE", PACKAGE)
        print("TARGET_FOUND", bool(matches), "matches=" + str(len(matches)))
        for match in matches:
            linked = match.get("linkedAppInfo", {}) or {}
            manual = match.get("manualAppInfo", {}) or {}
            print("TARGET_APP", match.get("appId", ""), match.get("platform", ""),
                  repr(match.get("displayName", "") or manual.get("displayName", "")),
                  "linked=" + str(linked.get("platformAppId", "")),
                  "name=" + str(match.get("name", "")))
            own = [u for u in units if u.get("appId") == match.get("appId")]
            print("TARGET_ADUNITS_COUNT", match.get("platform", ""), len(own))
            for unit in own:
                print("TARGET_ADUNIT", match.get("platform", ""), unit.get("adUnitId", ""),
                      unit.get("adFormat", ""), repr(unit.get("displayName", "")),
                      "types=" + ",".join(unit.get("adTypes", []) or []))
    # Match the unit/app ids this repo builds with (CI secrets) against the
    # live AdMob inventory, without printing the secret values themselves.
    unit_ids = {u.get("adUnitId", "") for u in units}
    app_ids = {a.get("appId", "") for a in apps}
    for name in ("ADMOB_APP_ID_ANDROID", "ADMOB_APP_ID_IOS"):
        value = os.environ.get(name, "").strip()
        print("SECRET_MATCH", name, bool(value) and value in app_ids)
    for name in ("ADMOB_BANNER_ANDROID", "ADMOB_BANNER_IOS",
                 "ADMOB_INTERSTITIAL_ANDROID", "ADMOB_INTERSTITIAL_IOS",
                 "ADMOB_APPOPEN_ANDROID", "ADMOB_APPOPEN_IOS",
                 "ADMOB_REWARDED_ANDROID", "ADMOB_REWARDED_IOS",
                 "ADMOB_NATIVE_ANDROID", "ADMOB_NATIVE_IOS"):
        value = os.environ.get(name, "").strip()
        print("SECRET_MATCH", name, bool(value) and value in unit_ids)
    print("RESULT ok")
    return 0


if __name__ == "__main__":
    sys.exit(main())
