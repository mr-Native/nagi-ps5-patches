#!/bin/bash
# check-upstream.sh — Mandatory NAGi (D-Ogi/amdgpu-wddm) stable release, clean-tree & PSWloader release-link gate.
# Fails hard if:
#   1. local changes in nagi-ps5-patches are uncommitted,
#   2. origin remote is missing or has unpushed commits,
#   3. --psw-release <VER> is requested and UPSTREAM.json / HEAD commit message / pushed origin tag pswloader-<VER>
#      do not all explicitly reference <VER> at current HEAD,
#   4. a newer non-draft, non-prerelease upstream tag exists on GitHub than UPSTREAM.json.
# Usage: check-upstream.sh [--push] [--require-remote] [--psw-release <VER>] [--offline]
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
UPSTREAM_JSON="$HERE/UPSTREAM.json"
DO_PUSH=0
REQUIRE_REMOTE=0
OFFLINE=0
PSW_RELEASE=""
while [ $# -gt 0 ]; do
  case "$1" in
    --push)           DO_PUSH=1; shift ;;
    --require-remote) REQUIRE_REMOTE=1; shift ;;
    --offline)        OFFLINE=1; shift ;;
    --psw-release)
      [ $# -ge 2 ] || { echo "Missing argument for --psw-release" >&2; exit 2; }
      PSW_RELEASE="$2"; REQUIRE_REMOTE=1; shift 2 ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
done

if [ -n "$PSW_RELEASE" ] && [ "$OFFLINE" = "1" ]; then
  echo "NAGI GATE FAILED: --offline is forbidden when building a PSWloader release (--psw-release $PSW_RELEASE)!" >&2
  exit 1
fi

[ -f "$UPSTREAM_JSON" ] || { echo "MISSING $UPSTREAM_JSON" >&2; exit 1; }

# 1. Clean working tree check inside nagi-ps5-patches
if [ -n "$(git -C "$HERE" status --porcelain)" ]; then
  echo "NAGI GATE FAILED: $HERE has uncommitted changes — commit & push cleanly first!" >&2
  git -C "$HERE" status --short >&2
  exit 1
fi

HEAD_SHA="$(git -C "$HERE" rev-parse HEAD)"

# 2. Remote push & tag sync check
if git -C "$HERE" remote get-url origin >/dev/null 2>&1; then
  if [ "$DO_PUSH" = "1" ]; then
    git -C "$HERE" push -u origin "$(git -C "$HERE" branch --show-current)" --follow-tags
  fi
  if [ "$OFFLINE" = "0" ]; then
    git -C "$HERE" fetch origin --tags --quiet 2>/dev/null || {
      echo "NAGI GATE FAILED: could not fetch origin remote for $HERE!" >&2
      exit 1
    }
    BR="$(git -C "$HERE" branch --show-current)"
    if git -C "$HERE" rev-parse --verify "origin/$BR" >/dev/null 2>&1; then
      AHEAD="$(git -C "$HERE" rev-list --count "origin/$BR..HEAD")"
      if [ "$AHEAD" -gt 0 ] && [ "${ALLOW_UNPUSHED_NAGI:-0}" != "1" ]; then
        echo "NAGI GATE FAILED: $HERE has $AHEAD unpushed commit(s) ahead of origin/$BR — push first!" >&2
        exit 1
      fi
    else
      echo "NAGI GATE FAILED: $HERE origin/$BR branch not yet pushed!" >&2
      exit 1
    fi
  fi
else
  echo "NOTE    $HERE has no 'origin' remote configured" >&2
  [ "$REQUIRE_REMOTE" = "1" ] && exit 1
fi

# 3. Mandatory PSWloader release commit & pushed tag verification
if [ -n "$PSW_RELEASE" ]; then
  JSON_REL="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("pswloader_release",""))' "$UPSTREAM_JSON")"
  if [ "$JSON_REL" != "$PSW_RELEASE" ]; then
    echo "NAGI RELEASE-LINK GATE FAILED: UPSTREAM.json pswloader_release='$JSON_REL' != '$PSW_RELEASE'!" >&2
    exit 1
  fi
  HEAD_MSG="$(git -C "$HERE" log -1 --format=%B HEAD | sed '/^[[:space:]]*$/d')"
  if [ "$HEAD_MSG" != "PSWloader ${PSW_RELEASE}" ]; then
    echo "NAGI RELEASE-LINK GATE FAILED: HEAD commit ($HEAD_SHA) message in $HERE must be exactly 'PSWloader ${PSW_RELEASE}' (got: '$HEAD_MSG')!" >&2
    exit 1
  fi
  TAG_NAME="pswloader-${PSW_RELEASE}"
  if ! git -C "$HERE" rev-parse --verify "refs/tags/${TAG_NAME}^{commit}" >/dev/null 2>&1; then
    echo "NAGI RELEASE-LINK GATE FAILED: missing git tag '$TAG_NAME' on HEAD ($HEAD_SHA) in $HERE!" >&2
    exit 1
  fi
  TAG_COMMIT="$(git -C "$HERE" rev-parse "refs/tags/${TAG_NAME}^{commit}")"
  if [ "$TAG_COMMIT" != "$HEAD_SHA" ]; then
    echo "NAGI RELEASE-LINK GATE FAILED: tag '$TAG_NAME' points to $TAG_COMMIT != HEAD $HEAD_SHA!" >&2
    exit 1
  fi
  REMOTE_TAG_LINES="$(git -C "$HERE" ls-remote --tags origin "refs/tags/${TAG_NAME}" "refs/tags/${TAG_NAME}^{}")"
  if [ "${ALLOW_UNPUSHED_NAGI:-0}" != "1" ] && ! printf '%s\n' "$REMOTE_TAG_LINES" | awk '{print $1}' | grep -Fxq "$HEAD_SHA"; then
    echo "NAGI RELEASE-LINK GATE FAILED: tag '$TAG_NAME' ($HEAD_SHA) is NOT pushed to origin!" >&2
    exit 1
  fi
  echo "OK      nagi-ps5-patches linked & pushed for $PSW_RELEASE (commit ${HEAD_SHA:0:12}, tag $TAG_NAME)"
fi

# 4. Upstream D-Ogi/amdgpu-wddm latest stable (non-draft, non-prerelease) check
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
        f"  -> Update KMD + UMD from https://github.com/{repo}/releases/tag/{latest_tag}, re-generate patches, run scripts/verify-clean.sh, commit, tag & push nagi-ps5-patches!",
        file=sys.stderr,
    )
    sys.exit(1)

print(f"OK      NAGi upstream current: {cur_tag} (latest stable {repo}: {latest_tag})")
PYCHK
