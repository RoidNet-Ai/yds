"""Read-only probe of Play Console report exports for one package.

Only list/get calls: Cloud Storage buckets and objects, BigQuery datasets and tables.
Nothing is written to any Google API, and the credential is never printed.
"""
import json
import os

from google.oauth2 import service_account
from google.cloud import storage, bigquery

PKG = "com.roidnet.nusuk.hajj.omra"
path = os.path.join(os.environ["RUNNER_TEMP"], "sa.json")
info = json.load(open(path))
print("service account :", info.get("client_email"))
print("key project     :", info.get("project_id"))
print("package         :", PKG)

creds = service_account.Credentials.from_service_account_file(
    path,
    scopes=[
        "https://www.googleapis.com/auth/devstorage.read_only",
        "https://www.googleapis.com/auth/bigquery.readonly",
        "https://www.googleapis.com/auth/cloud-platform.read-only",
    ],
)

print("\n=== 1. Cloud Storage buckets visible to this account ===")
names = []
client = None
try:
    client = storage.Client(project=info.get("project_id"), credentials=creds)
    for b in client.list_buckets():
        names.append(b.name)
        print("bucket:", b.name, "| location:", b.location)
    print("bucket count:", len(names))
except Exception as e:
    print("ERROR listing buckets:", type(e).__name__, str(e))

play = [n for n in names if n.startswith("pubsite_prod_rev_")]
print("pubsite_prod_rev_* buckets:", play if play else "NONE")

print("\n=== 2. Play Console report exports ===")
if not play or client is None:
    print("skipped: no pubsite_prod_rev_* bucket is visible, so there is no export to read")
else:
    for bucket_name in play:
        print("\n-- bucket:", bucket_name)
        bucket = client.bucket(bucket_name)
        for prefix in ("stats/installs/", "stats/store_performance/"):
            try:
                blobs = list(client.list_blobs(bucket, prefix=prefix, max_results=3000))
                print("   prefix", prefix, "objects:", len(blobs))
                for bl in blobs[:60]:
                    print("   file:", bl.name, bl.size, "bytes", bl.updated)
            except Exception as e:
                print("   ERROR listing", prefix, ":", type(e).__name__, str(e))
        try:
            mine = [b for b in client.list_blobs(bucket, prefix="stats/installs/") if PKG in b.name]
            print("\n   installs objects for", PKG, ":", len(mine))
            country = sorted([b for b in mine if b.name.endswith("_country.csv")], key=lambda b: b.name)
            for bl in country[-2:]:
                print("\n   --- downloading", bl.name, "---")
                try:
                    text = bl.download_as_bytes().decode("utf-8", "replace").splitlines()
                    for line in text[:15]:
                        print("   |", line)
                    print("   | total lines:", len(text))
                except Exception as e:
                    print("   ERROR downloading:", type(e).__name__, str(e))
            perf = sorted(
                [b for b in client.list_blobs(bucket, prefix="stats/store_performance/") if PKG in b.name],
                key=lambda b: b.name,
            )
            print("\n   store_performance objects for", PKG, ":", len(perf))
            for bl in perf[-1:]:
                print("\n   --- downloading", bl.name, "---")
                try:
                    text = bl.download_as_bytes().decode("utf-8", "replace").splitlines()
                    for line in text[:15]:
                        print("   |", line)
                    print("   | total lines:", len(text))
                except Exception as e:
                    print("   ERROR downloading:", type(e).__name__, str(e))
        except Exception as e:
            print("   ERROR reading bucket", bucket_name + ":", type(e).__name__, str(e))

print("\n=== 3. BigQuery ===")
for project in [info.get("project_id"), "playconsole"]:
    try:
        bq = bigquery.Client(project=project, credentials=creds)
        ds = list(bq.list_datasets())
        print("project", project, "datasets:", [d.dataset_id for d in ds])
        for d in ds:
            try:
                tables = list(bq.list_tables(d))
                print("   dataset", d.dataset_id, "tables:", [t.table_id for t in tables][:40])
            except Exception as e:
                print("   ERROR listing tables in", d.dataset_id, ":", type(e).__name__, str(e))
    except Exception as e:
        print("ERROR listing datasets in project", project + ":", type(e).__name__, str(e))

try:
    bq = bigquery.Client(project=info.get("project_id"), credentials=creds)
    rows = list(bq.query("SELECT 1 AS ok").result())
    print("query test: OK", [dict(r) for r in rows])
except Exception as e:
    print("ERROR running a trivial query:", type(e).__name__, str(e))
