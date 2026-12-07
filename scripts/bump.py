#!/usr/bin/env python3
"""Bump the pinned versions in the Dockerfile, with a soak period.

A release is only picked up once it has been public for at least
SOAK_DAYS days (default 7), so a broken or compromised upstream release has
time to be noticed and pulled before it reaches this image.

Tracked:
  BASE_IMAGE        docker/sandbox-templates:opencode-X.Y.Z@sha256:...  (Docker Hub)
  OPENCODE_VERSION  opencode-ai on npm
  HERDR_VERSION     herdrdev/herdr GitHub releases (+ per-arch SHA-256)

Only moves forward, never downgrades. Writes the Dockerfile in place and, when
run in GitHub Actions, sets `changed` and `message` step outputs.

Usage: scripts/bump.py [--dry-run] [--dockerfile PATH]
"""

import argparse
import datetime as dt
import hashlib
import json
import os
import re
import sys
import urllib.request

SOAK_DAYS = int(os.environ.get("SOAK_DAYS", "7"))
NOW = dt.datetime.now(dt.timezone.utc)
CUTOFF = NOW - dt.timedelta(days=SOAK_DAYS)

BASE_REPO = "docker/sandbox-templates"
BASE_TAG_RE = re.compile(r"^opencode-(\d+)\.(\d+)\.(\d+)$")
SEMVER_RE = re.compile(r"^v?(\d+)\.(\d+)\.(\d+)$")
HERDR_ARCHES = {"X86_64": "herdr-linux-x86_64", "AARCH64": "herdr-linux-aarch64"}


def get(url, headers=None):
    req = urllib.request.Request(url, headers={"User-Agent": "sbx-herdr-bump", **(headers or {})})
    with urllib.request.urlopen(req, timeout=120) as r:
        return r.read()


def get_json(url, headers=None):
    return json.loads(get(url, headers))


def ts(s):
    return dt.datetime.fromisoformat(s.replace("Z", "+00:00"))


def semver(s, rx=SEMVER_RE):
    m = rx.match(s)
    return tuple(int(x) for x in m.groups()) if m else None


def log(msg):
    print(msg, file=sys.stderr)


# --- sources -----------------------------------------------------------------

def latest_base():
    """Highest opencode-X.Y.Z tag pushed before the cutoff, with its digest."""
    url = f"https://hub.docker.com/v2/repositories/{BASE_REPO}/tags?page_size=100&name=opencode-"
    best = None
    while url:
        page = get_json(url)
        for t in page["results"]:
            v = semver(t["name"], BASE_TAG_RE)
            pushed = t.get("tag_last_pushed") or t.get("last_updated")
            if not v or not pushed or not t.get("digest"):
                continue
            if ts(pushed) > CUTOFF:
                log(f"base: {t['name']} pushed {pushed}, still soaking")
                continue
            if best is None or v > best[0]:
                best = (v, t["name"], t["digest"])
        url = page.get("next")
    if not best:
        raise SystemExit("base: no eligible tag found")
    return f"{BASE_REPO}:{best[1]}@{best[2]}", best[0]


def latest_opencode():
    doc = get_json("https://registry.npmjs.org/opencode-ai")
    best = None
    for ver, published in doc["time"].items():
        v = semver(ver)
        if not v or ver not in doc.get("versions", {}):
            continue
        if doc["versions"][ver].get("deprecated"):
            continue
        if ts(published) > CUTOFF:
            log(f"opencode: {ver} published {published}, still soaking")
            continue
        if best is None or v > best[0]:
            best = (v, ver)
    if not best:
        raise SystemExit("opencode: no eligible version found")
    return best[1], best[0]


def latest_herdr():
    headers = {"Accept": "application/vnd.github+json"}
    if os.environ.get("GITHUB_TOKEN"):
        headers["Authorization"] = f"Bearer {os.environ['GITHUB_TOKEN']}"
    best = None
    for rel in get_json("https://api.github.com/repos/herdrdev/herdr/releases?per_page=50", headers):
        v = semver(rel["tag_name"])
        if not v or rel["draft"] or rel["prerelease"] or not rel.get("published_at"):
            continue
        if ts(rel["published_at"]) > CUTOFF:
            log(f"herdr: {rel['tag_name']} published {rel['published_at']}, still soaking")
            continue
        assets = {a["name"]: a for a in rel["assets"]}
        if not all(name in assets for name in HERDR_ARCHES.values()):
            log(f"herdr: {rel['tag_name']} is missing linux assets, skipping")
            continue
        if best is None or v > best[0]:
            best = (v, rel, assets)
    if not best:
        raise SystemExit("herdr: no eligible release found")
    return best


def herdr_checksums(assets):
    sums = {}
    for arch, name in HERDR_ARCHES.items():
        a = assets[name]
        sha = hashlib.sha256(get(a["browser_download_url"])).hexdigest()
        published = (a.get("digest") or "").removeprefix("sha256:")
        if published and published != sha:
            raise SystemExit(f"herdr: {name} checksum mismatch: GitHub says {published}, downloaded {sha}")
        sums[arch] = sha
    return sums


# --- Dockerfile --------------------------------------------------------------

def read_arg(text, name):
    m = re.search(rf"^ARG {name}=(\S+)$", text, re.M)
    if not m:
        raise SystemExit(f"Dockerfile has no ARG {name}=")
    return m.group(1)


def set_arg(text, name, value):
    return re.sub(rf"^ARG {name}=\S+$", f"ARG {name}={value}", text, count=1, flags=re.M)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dockerfile", default="Dockerfile")
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()

    text = open(args.dockerfile).read()
    changes = []

    cur_base = read_arg(text, "BASE_IMAGE")
    new_base, new_base_v = latest_base()
    cur_base_v = semver(cur_base.split(":", 1)[1].split("@")[0], BASE_TAG_RE)
    if new_base != cur_base and (cur_base_v is None or new_base_v >= cur_base_v):
        text = set_arg(text, "BASE_IMAGE", new_base)
        changes.append(f"base image {cur_base.split('@')[0].split(':')[1]} -> {new_base.split('@')[0].split(':')[1]}")

    cur_oc = read_arg(text, "OPENCODE_VERSION")
    new_oc, new_oc_v = latest_opencode()
    if new_oc_v > semver(cur_oc):
        text = set_arg(text, "OPENCODE_VERSION", new_oc)
        changes.append(f"opencode {cur_oc} -> {new_oc}")

    cur_herdr = read_arg(text, "HERDR_VERSION")
    v, rel, assets = latest_herdr()
    if v > semver(cur_herdr):
        new_herdr = rel["tag_name"].lstrip("v")
        sums = herdr_checksums(assets)
        text = set_arg(text, "HERDR_VERSION", new_herdr)
        for arch, sha in sums.items():
            text = set_arg(text, f"HERDR_SHA256_{arch}", sha)
        changes.append(f"herdr {cur_herdr} -> {new_herdr}")

    message = "chore: bump " + ", ".join(changes) if changes else ""
    print(message or f"Everything is current (soak period: {SOAK_DAYS} days).")

    if changes and not args.dry_run:
        with open(args.dockerfile, "w") as f:
            f.write(text)

    if os.environ.get("GITHUB_OUTPUT"):
        with open(os.environ["GITHUB_OUTPUT"], "a") as f:
            f.write(f"changed={'true' if changes else 'false'}\n")
            f.write(f"message={message}\n")


if __name__ == "__main__":
    main()
