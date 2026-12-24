#!/bin/bash
# verify-clean.sh [--patches-only]
# Clean-room verification of all KMD + UMD patches in nagi-ps5-patches against the exact upstream
# commits pinned in UPSTREAM.json. Fails hard on any leak, patch reject, test failure, or PE gate error.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
UPSTREAM_JSON="$HERE/UPSTREAM.json"
PATCHES_ONLY=0
for arg in "$@"; do
  case "$arg" in
    --patches-only) PATCHES_ONLY=1 ;;
    *) echo "Unknown option: $arg" >&2; exit 2 ;;
  esac
done

eval "$(python3 - "$UPSTREAM_JSON" <<'PY'
import json, shlex, sys
u = json.load(open(sys.argv[1]))
print("BASE_COMMIT=" + shlex.quote(u["commit"]))
print("KMD_VER=" + shlex.quote(u["kmd_driver_version"]))
ur = u["umd_repositories"]
print("VKD3D_COMMIT=" + shlex.quote(ur["vkd3d-proton"]["commit"]))
print("MESA_HOSTED_COMMIT=" + shlex.quote(ur["mesa-amdgpu-wddm"]["commit"]))
print("MESA_VK64_COMMIT=" + shlex.quote(ur["mesa-amdgpu-wddm"]["vulkan_x64_commit"]))
print("MESA_VK86_COMMIT=" + shlex.quote(ur["mesa-amdgpu-wddm"]["vulkan_x86_commit"]))
print("MESA_ZINK_COMMIT=" + shlex.quote(ur["mesa-amdgpu-wddm"]["zink_desktop_commit"]))
print("MESA_GL_COMMIT=" + shlex.quote(ur["mesa-amdgpu-wddm"]["zink_opengl_commit"]))
print("DXVK_COMMIT=" + shlex.quote(ur["dxvk"]["commit"]))
PY
)"

SRC_REPO="${UPSTREAM_REPO:?Set UPSTREAM_REPO to pristine D-Ogi/amdgpu-wddm clone at $BASE_COMMIT}"
VKD3D_REPO="${UPSTREAM_VKD3D_REPO:-}"
MESA_REPO="${UPSTREAM_MESA_REPO:-}"
DXVK_REPO="${UPSTREAM_DXVK_REPO:-}"

TMP="$(mktemp -d /tmp/nagi-ps5-verify.XXXXXX)"
cleanup() {
  git -C "$SRC_REPO" worktree remove --force "$TMP/kmd" >/dev/null 2>&1 || true
  git -C "$SRC_REPO" worktree remove --force "$TMP/umd-amdgpu" >/dev/null 2>&1 || true
  [ -n "$VKD3D_REPO" ] && git -C "$VKD3D_REPO" worktree remove --force "$TMP/umd-vkd3d" >/dev/null 2>&1 || true
  [ -n "$MESA_REPO" ] && for d in mesa-hosted mesa-vk64 mesa-vk86 mesa-zink mesa-gl; do
    git -C "$MESA_REPO" worktree remove --force "$TMP/$d" >/dev/null 2>&1 || true
  done
  [ -n "$DXVK_REPO" ] && git -C "$DXVK_REPO" worktree remove --force "$TMP/umd-dxvk" >/dev/null 2>&1 || true
  rm -rf "$TMP"
}
trap cleanup EXIT

echo "[1/6] Leak scan across nagi-ps5-patches..."
if grep -rnE "/root/|/home/[a-zA-Z0-9._-]+/|\b10\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\b|\b192\.168\.[0-9]{1,3}\.[0-9]{1,3}\b|DESKTOP-[A-Z0-9]{7}" \
    "$HERE/patches" "$HERE/extra" "$HERE/README.md" "$HERE/UPSTREAM.json" "$HERE/VERIFICATION.md" \
    "$HERE/scripts/apply-and-build.sh" "$HERE/scripts/check-upstream.sh"; then
  echo "ERROR: Local path, IP, or host leak detected!" >&2
  exit 1
fi
echo "OK: Zero leaks."

echo "[2/6] Verifying clean-room KMD git am on $BASE_COMMIT..."
git -C "$SRC_REPO" worktree add --detach "$TMP/kmd" "$BASE_COMMIT" >/dev/null
git -C "$TMP/kmd" -c user.name="PSWloader Build" -c user.email="build@localhost" am "$HERE"/patches/kmd/*.patch
echo "OK: $(ls -1 "$HERE"/patches/kmd/*.patch | wc -l) KMD patches applied cleanly."

echo "[3/6] Running KMD host unit test (device_profile_test.c)..."
gcc -std=c11 -Wall -Wextra -Werror -I"$TMP/kmd/driver/kmd" "$TMP/kmd/driver/kmd/test/device_profile_test.c" -o "$TMP/device_profile_test"
"$TMP/device_profile_test"

echo "[4/6] Verifying clean-room UMD patches per upstream repository..."
# 4a. amdgpu-wddm UMD (D3D12 shell + ADL)
git -C "$SRC_REPO" worktree add --detach "$TMP/umd-amdgpu" "$BASE_COMMIT" >/dev/null
git -C "$TMP/umd-amdgpu" -c user.name="PSWloader Build" -c user.email="build@localhost" am "$HERE"/patches/umd/amdgpu-wddm/*.patch
echo "OK: amdgpu-wddm UMD patches applied cleanly."

# 4b. vkd3d-proton
if [ -n "$VKD3D_REPO" ] && [ -d "$VKD3D_REPO/.git" ]; then
  git -C "$VKD3D_REPO" worktree add --detach "$TMP/umd-vkd3d" "$VKD3D_COMMIT" >/dev/null
  git -C "$TMP/umd-vkd3d" -c user.name="PSWloader Build" -c user.email="build@localhost" am "$HERE"/patches/umd/vkd3d-proton/*.patch
  echo "OK: vkd3d-proton UMD patches applied cleanly on $VKD3D_COMMIT."
else
  echo "SKIP: UPSTREAM_VKD3D_REPO not set (set to verify patches/umd/vkd3d-proton on $VKD3D_COMMIT)"
fi

# 4c. mesa-amdgpu-wddm (hosted RADV, system Vulkan x64/x86, desktop Zink, OpenGL ICD)
if [ -n "$MESA_REPO" ] && [ -d "$MESA_REPO/.git" ]; then
  git -C "$MESA_REPO" worktree add --detach "$TMP/mesa-hosted" "$MESA_HOSTED_COMMIT" >/dev/null
  git -C "$TMP/mesa-hosted" -c user.name="PSWloader Build" -c user.email="build@localhost" am "$HERE"/patches/umd/mesa-amdgpu-wddm/*.patch
  echo "OK: mesa-amdgpu-wddm (hosted RADV + Zink) patches applied cleanly on $MESA_HOSTED_COMMIT."

  for pair in "mesa-vk64:$MESA_VK64_COMMIT:system-vulkan-x64" "mesa-vk86:$MESA_VK86_COMMIT:system-vulkan-x86"; do
    IFS=: read -r name sha sub <<< "$pair"
    if git -C "$MESA_REPO" cat-file -e "$sha^{commit}" 2>/dev/null; then
      git -C "$MESA_REPO" worktree add --detach "$TMP/$name" "$sha" >/dev/null
      git -C "$TMP/$name" -c user.name="PSWloader Build" -c user.email="build@localhost" am \
        "$HERE"/patches/umd/mesa-amdgpu-wddm/"$sub"/*.patch
      echo "OK: mesa-amdgpu-wddm ($name / $sub) RADV patch applied cleanly on $sha."
    fi
  done
  for pair in "mesa-zink:$MESA_ZINK_COMMIT" "mesa-gl:$MESA_GL_COMMIT"; do
    name="${pair%%:*}"; sha="${pair#*:}"
    if git -C "$MESA_REPO" cat-file -e "$sha^{commit}" 2>/dev/null; then
      git -C "$MESA_REPO" worktree add --detach "$TMP/$name" "$sha" >/dev/null
      git -C "$TMP/$name" -c user.name="PSWloader Build" -c user.email="build@localhost" am \
        "$HERE"/patches/umd/mesa-amdgpu-wddm/000[34]-*.patch
      echo "OK: mesa-amdgpu-wddm ($name) Zink patch applied cleanly on $sha."
    fi
  done
else
  echo "SKIP: UPSTREAM_MESA_REPO not set (set to verify patches/umd/mesa-amdgpu-wddm on $MESA_HOSTED_COMMIT)"
fi

# 4d. dxvk (generic upstream patches + optional PSWloader FPS overlay)
if [ -n "$DXVK_REPO" ] && [ -d "$DXVK_REPO/.git" ]; then
  git -C "$DXVK_REPO" worktree add --detach "$TMP/umd-dxvk" "$DXVK_COMMIT" >/dev/null
  git -C "$TMP/umd-dxvk" -c user.name="PSWloader Build" -c user.email="build@localhost" am "$HERE"/patches/umd/dxvk/*.patch
  echo "OK: dxvk generic upstream patches applied cleanly on $DXVK_COMMIT."
  if ls "$HERE"/patches/umd/dxvk/optional/*.patch >/dev/null 2>&1; then
    git -C "$TMP/umd-dxvk" -c user.name="PSWloader Build" -c user.email="build@localhost" am "$HERE"/patches/umd/dxvk/optional/*.patch
    echo "OK: dxvk optional PSWloader overlay patch applied cleanly on top."
  fi
else
  echo "SKIP: UPSTREAM_DXVK_REPO not set (set to verify patches/umd/dxvk on $DXVK_COMMIT)"
fi

if [ "$PATCHES_ONLY" = "1" ]; then
  echo "ALL CLEAN-ROOM PATCH & UNIT-TEST CHECKS PASSED (--patches-only)."
  exit 0
fi

echo "[5/6] Building clean bc250kmd.sys ($KMD_VER) [PS5 + stock BC-250 modes]..."
UPSTREAM_REPO="$TMP/kmd" OUT_DIR="$TMP/out" KMD_PKG_VER="$KMD_VER" BC250_PS5_ENABLE=1 "$HERE/scripts/apply-and-build.sh" link
UPSTREAM_REPO="$TMP/kmd" OUT_DIR="$TMP/out-stock" KMD_PKG_VER="$KMD_VER" BC250_PS5_ENABLE=0 "$HERE/scripts/apply-and-build.sh" link

echo "[6/6] Checking guard.obj, versionstamp, flavour_gate, and kmd_pe gates (PS5 + stock BC-250)..."
if strings -el "$TMP/out/obj/guard.obj" | grep -q EnableDpAudio; then
  echo "ERROR: EnableDpAudio found in guard.obj!" >&2
  exit 1
fi
echo "OK: guard.obj clean."
python3 -B "$TMP/kmd/tools/build/versionstamp.py" show "$TMP/out/bc250kmd.sys"
python3 "$TMP/kmd/tools/quality/flavour_gate.py" --flavour release --kmd "$TMP/out/bc250kmd.sys" --kmd-only
python3 "$TMP/kmd/tools/quality/kmd_pe.py" "$TMP/out/bc250kmd.sys" --out "$TMP/out/kmd-pe.json"
python3 "$TMP/kmd/tools/quality/flavour_gate.py" --flavour release --kmd "$TMP/out-stock/bc250kmd.sys" --kmd-only
python3 "$TMP/kmd/tools/quality/kmd_pe.py" "$TMP/out-stock/bc250kmd.sys" --out "$TMP/out-stock/kmd-pe.json"
echo "ALL CLEAN-ROOM CHECKS PASSED."
