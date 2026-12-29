#!/usr/bin/env bash
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
kmd="${UPSTREAM_REPO:?Set UPSTREAM_REPO to the patched tree}/driver/kmd"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
flags=(-std=c11 -O2 -Wall -Wextra -Werror -DBC250_PS5_VP9_TRIAL=1 -I"$kmd")
python3 "$here/fixture.py" "$tmp/vp9_fixture.h"
"${CC:-cc}" "${flags[@]}" "$kmd/vcn_vp9.c" "$kmd/test/vcn_vp9_test.c" -o "$tmp/header"
"$tmp/header" "$here/first.ivf"
"${CC:-cc}" "${flags[@]}" "$kmd/vcn_hw.c" "$kmd/vcn_vp9.c" "$kmd/vcn_vp9_trial.c" \
    "$kmd/test/vcn_trial_test.c" -o "$tmp/trial"
"$tmp/trial" "$here/first.ivf"
