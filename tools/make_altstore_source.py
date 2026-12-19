#!/usr/bin/env python3
"""Builds the AltStore source JSON from the GitHub releases list.

usage: make_altstore_source.py releases.json out/altstore-source.json
env:   GITHUB_REPOSITORY=owner/repo (used for the icon / website URLs)

Every release whose tag looks like v1.0.N and which has an .ipa asset becomes one
entry in apps[0].versions, newest first, so older builds stay installable.
"""
import json, os, re, sys, pathlib

releases = json.load(open(sys.argv[1]))
out_path = pathlib.Path(sys.argv[2])
repo = os.environ.get("GITHUB_REPOSITORY", "krisuu24/yomiko")
raw = f"https://raw.githubusercontent.com/{repo}/altstore"

root = pathlib.Path(__file__).resolve().parent.parent
tpl = (root / "altstore-source.template.json").read_text()
tpl = tpl.replace("{{RAW}}", raw).replace("{{REPO}}", repo)
src = json.loads(tpl)

versions = []
for r in releases:
    if r.get("draft") or r.get("prerelease"):
        continue
    tag = r.get("tag_name", "")
    if not re.fullmatch(r"v\d+(\.\d+)*", tag):
        continue
    asset = next((a for a in r.get("assets", []) if a.get("name", "").endswith(".ipa")), None)
    if not asset:
        continue
    version = tag[1:]
    body = (r.get("body") or "").strip()
    versions.append({
        "version": version,
        "buildVersion": version.split(".")[-1],
        "date": r.get("published_at") or r.get("created_at"),
        "localizedDescription": (body[:500] if body else f"Yomiko {version}"),
        "downloadURL": asset["browser_download_url"],
        "size": asset.get("size", 0),
        "minOSVersion": "16.0",
    })

versions.sort(key=lambda v: v["date"] or "", reverse=True)
app = src["apps"][0]
app["versions"] = versions
if versions:                       # pola dla starszych wersji AltStore
    v = versions[0]
    app["version"] = v["version"]
    app["versionDate"] = (v["date"] or "")[:10]
    app["versionDescription"] = v["localizedDescription"]
    app["downloadURL"] = v["downloadURL"]
    app["size"] = v["size"]

out_path.parent.mkdir(parents=True, exist_ok=True)
out_path.write_text(json.dumps(src, indent=2, ensure_ascii=False))
print(f"{len(versions)} version(s) written to {out_path}")
