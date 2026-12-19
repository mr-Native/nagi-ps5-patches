#!/bin/bash
# check-upstream.sh — Mandatory NAGi (D-Ogi/amdgpu-wddm) stable release & clean-tree check.
# Fails hard if a newer non-draft, non-prerelease upstream tag exists on GitHub than UPSTREAM.json,
# if local changes in nagi-ps5-patches are uncommitted, or if origin remote has unpushed commits.
# Usage: check-upstream.sh [--push] [--require-remote] [--offline]
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
UPSTREAM_JSON="$HERE/UPSTREAM.json"
DO_PUSH=0
REQUIRE_REMOTE=0
OFFLINE=0
for arg in "$@"; do
  case "$arg" in
    --push)           DO_PUSH=1 ;;
    --require-remote) REQUIRE_REMOTE=1 ;;
    --offline)        OFFLINE=1 ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done

[ -f "$UPSTREAM_JSON" ] || { echo "MISSING $UPSTREAM_JSON" >&2; exit 1; }

# 1. Clean working tree check inside nagi-ps5-patches
if [ -n "$(git -C "$HERE" status --porcelain)" ]; then
  echo "NAGI GATE FAILED: $HERE has uncommitted changes — commit & push cleanly first!" >&2
  git -C "$HERE" status --short >&2
  exit 1
fi

# 2. Internal remote push sync (auto-push when --push is requested)
if git -C "$HERE" remote get-url origin >/dev/null 2>&1; then
  if [ "$DO_PUSH" = "1" ]; then
    git -C "$HERE" push -u origin "$(git -C "$HERE" branch --show-current)"
  fi
  if [ "$OFFLINE" = "0" ]; then
    git -C "$HERE" fetch origin --quiet 2>/dev/null || true
    BR="$(git -C "$HERE" branch --show-current)"
    if git -C "$HERE" rev-parse --verify "origin/$BR" >/dev/null 2>&1; then
      AHEAD="$(git -C "$HERE" rev-list --count "origin/$BR..HEAD")"
      if [ "$AHEAD" -gt 0 ]; then
        echo "NAGI GATE FAILED: $HERE has $AHEAD unpushed commit(s) ahead of origin/$BR — push internally first!" >&2
        exit 1
      fi
    else
      echo "NOTE    $HERE origin/$BR branch not yet pushed; run: git -C $HERE push -u origin $BR" >&2
      [ "$REQUIRE_REMOTE" = "1" ] && exit 1
    fi
  fi
else
  echo "NOTE    $HERE has no 'origin' remote configured yet (create internal repo & run: git -C $HERE remote add origin <url> && git -C $HERE push -u origin main)" >&2
  [ "$REQUIRE_REMOTE" = "1" ] && exit 1
fi

# 3. Upstream D-Ogi/amdgpu-wddm latest stable (non-draft, non-prerelease) check
if [ "$OFFLINE" = "1" ]; then
  echo "SKIP    NAGi online upstream check (--offline)"
  exit 0
fi

python3 - "$UPSTREAM_JSON" <<'PYCHK'
import json, re, sys, urllib.request

up = json.loads(open(sys.argv[1]).read())
repo = up["repository"].rstrip("/").split("github.com/")[-1]
cur_tag = up["tag"]

req = urllib.request.Request(
    f"https://api.github.com/repos/{repo}/releases?per_page=10",
    headers={"Accept": "application/vnd.github+json", "User-Agent": "pswloader-release-gate"}
)
with urllib.request.urlopen(req, timeout=15) as resp:
    rels = json.loads(resp.read().decode("utf-8"))

def parse_nagi(tag):
    m = re.match(r"^v?(\d+\.\d+\.\d+\.\d+)(?:-(.+))?$", tag.strip())
    if not m:
        return None
    nums = [int(x) for x in m.group(1).split(".")]
    sfx = m.group(2) or ""
    ms = re.search(r"(\d+)(?:v(\d+))?$", sfx)
    sub = (int(ms.group(1)), int(ms.group(2) or 0)) if ms else (0, 0)
    return (nums, sub)

stable = [r for r in rels if not r.get("draft") and not r.get("prerelease")]
if not stable:
    raise SystemExit(f"NAGI GATE FAILED: no non-draft/non-prerelease releases returned for {repo}")

best = max(stable, key=lambda r: parse_nagi(r.get("tag_name", "")) or ([0, 0, 0, 0], (0, 0)))
latest_tag = best["tag_name"]
cur_k = parse_nagi(cur_tag)
lat_k = parse_nagi(latest_tag)
if cur_k is None or lat_k is None:
    raise SystemExit(f"NAGI GATE FAILED: cannot parse tag version cur={cur_tag!r} latest={latest_tag!r}")

if cur_k < lat_k:
    print(
        f"NAGI UPSTREAM UPDATE REQUIRED: local nagi-ps5-patches={cur_tag} < latest stable {latest_tag} ({best.get('published_at','')})\n"
        f"  -> Update KMD + UMD from https://github.com/{repo}/releases/tag/{latest_tag}, re-generate patches, run scripts/verify-clean.sh, commit & push nagi-ps5-patches!",
        file=sys.stderr,
    )
    sys.exit(1)

print(f"OK      NAGi upstream current: {cur_tag} (latest stable {repo}: {latest_tag})")
PYCHK
