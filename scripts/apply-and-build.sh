#!/bin/bash
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
R="${UPSTREAM_REPO:?Set UPSTREAM_REPO to a checked-out D-Ogi/amdgpu-wddm tree at the commit pinned in UPSTREAM.json}"
W="${WDK_DIR:?Set WDK_DIR to unpacked WDK/SDK directory}"
V="${WDK_VERSION:-10.0.28000.0}"
KI="$W/microsoft.windows.wdk.x64/c/Include/$V"
SI="$W/microsoft.windows.sdk.cpp/c/Include/$V"
KL="$W/microsoft.windows.wdk.x64/c/Lib/$V/km/x64"
OUT="${OUT_DIR:-$HERE/out}"
OBJ="$OUT/obj"
PKG_VER="${KMD_PKG_VER:-$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["kmd_driver_version"])' "$HERE/UPSTREAM.json")}"
ACTION="${1:-compile}"

mkdir -p "$OBJ"
LOG="$OUT/build.log"
: > "$LOG"

CC=(clang --driver-mode=cl --target=x86_64-pc-windows-msvc)
PS5_DEFS=()
if [ "${BC250_PS5_ENABLE:-1}" != "0" ]; then
  PS5_DEFS=(/DBC250_PS5=1 /DBC250_PS5_STAGE=5 /DBC250_PS5_MMIO_KEEP=0 /DBC250_PS5_SCALED_MODES=1 /DBC250_PS5_DPAUDIO=1)
fi
if [ "${BC250_PS5_VP9_TRIAL:-0}" = 1 ]; then
  [ "${BC250_PS5_ENABLE:-1}" != 0 ] || { echo "VP9 trial requires PS5" >&2; exit 1; }
  python3 "$HERE/extra/vp9/fixture.py" "$OBJ/vp9_fixture.h"
  PS5_DEFS+=(/DBC250_PS5_VP9_TRIAL=1 /I"$OBJ")
fi
BASE=(/nologo /c /kernel /GS- /W3 /O2 /Zp8 /GF /Gy /Brepro /wd4201 /wd4214
  -Wno-microsoft-anon-tag -Wno-deprecated-declarations -Wno-unused-command-line-argument -Wno-ignored-pragma-intrinsic
  -Wno-pragma-pack -Wno-unknown-pragmas
  /D_AMD64_ /DAMD64 /D_WIN64 /DWINNT=1
  "${PS5_DEFS[@]}"
  /DNTDDI_VERSION=0x0A00000C /D_WIN32_WINNT=0x0A00 /DNDEBUG
  /imsvc "$KI/km" /imsvc "$W/case-shim" /imsvc "$KI/km/crt" /imsvc "$KI/shared" /imsvc "$SI/shared" /imsvc "$SI/um")

SHIM=(/I"$R/driver/shim/include" /I"$R/driver/common/board" /I"$R/driver/amdgpu-import" /I"$R/third_party/linux-amdgpu" /I"$R/third_party/libdrm" /DBC250_SHIM_KERNEL)
C11="dcn_cnvc_color.c dcn_coeff.c dcn_geometry.c dcn_mpc.c dcn_overlay.c dcn_surface_layout.c dcn_surface_write.c bc250_scaler_buffer.c bc250_scaler_geometry.c bc250_scaler_filter.c bc250_scaler_plan.c"

S="$R/driver/shim"
SHIMSRC="$S/shim.c $S/bc250_gmc.c $S/bc250_gart.c $S/bc250_pte.c $S/bc250_psp.c $S/bc250_uma.c $S/bc250_ddc.c $S/bc250_dual_mode.c
 $S/bc250_hdmi_audio.c $S/bc250_atom_image.c $S/bc250_atom_preflight.c $S/bc250_atom.c $S/bc250_atom_firmware.c $S/bc250_hdmi_link.c
 $S/bc250_hpd.c $S/bc250_dp_train.c $S/bc250_dp_pcon.c $S/bc250_dp_dsc.c $S/bc250_dsc_pps.c $S/bc250_dp_cec.c $S/bc250_dp_phy.c $S/bc250_sink.c $S/bc250_optc.c $S/bc250_link_atom.c $S/bc250_dp_stream.c $S/bc250_hdr_packet.c $S/bc250_vrr_packet.c
 $S/bc250_scaler_buffer.c $S/bc250_scaler_geometry.c $S/bc250_scaler_filter.c $S/bc250_scaler_plan.c $S/bc250_link_regs.c
 $S/bc250_dml201.c $S/bc250_dcn201_pipe.c"

GFXSRC=""
for f in bc250_ring bc250_gfx bc250_wave bc250_sdma bc250_sdma_copy bc250_sdma_paging bc250_sdma_virtual_ptes bc250_nbio \
  bc250_irq bc250_ih bc250_dispatch bc250_clock bc250_smu bc250_cu_mode bc250_dpm bc250_dpm_ss bc250_hwmon bc250_fan bc250_cpu bc250_smu_metrics bc250_oc; do
  GFXSRC="$GFXSRC $S/$f.c"
done

IMPSRC=""
for f in gfxhub_v2_0 mmhub_v2_0 cyan_skillfish_reg_init psp_v11_0_8; do
  IMPSRC="$IMPSRC $R/driver/amdgpu-import/$f.c"
done

ok=0; bad=0
comp() {
  local f=$1; shift
  local o="$OBJ/$(basename "${f%.c}").obj"
  if "${CC[@]}" "${BASE[@]}" "$@" /Fo"$o" "$f" >>"$LOG" 2>&1; then
    ok=$((ok+1))
  else
    bad=$((bad+1))
    echo "FAIL $f" | tee -a "$LOG"
  fi
}

rm -rf "$OBJ"/*.obj "$OBJ"/*.res "$OBJ/rcinc"
for f in $(ls "$R"/driver/kmd/*.c | LC_ALL=C sort) "$R/driver/common/board/board_identity.c" $SHIMSRC; do
  n=$(basename "$f")
  if [[ " $C11 " == *" $n "* ]]; then
    comp "$f" "${SHIM[@]}" /std:c11
  else
    comp "$f" "${SHIM[@]}"
  fi
done
for f in $GFXSRC; do comp "$f" "${SHIM[@]}" /I"$S" /TC /wd4245; done
for f in $IMPSRC; do comp "$f" "${SHIM[@]}" /TC /wd4244 /wd4701 /wd4100; done

comp "$R/driver/kmd/ps5lab/gfx10-ucode.c" /TC /wd4244 /wd4701 /wd4100
comp "$R/driver/kmd/ps5lab/gfx-cp-ucode.c" /I"$R/driver/kmd/ps5lab" /TC /wd4244 /wd4701 /wd4100
comp "$R/driver/kmd/ps5lab/ps5lab-glue.c" /I"$R/driver/kmd/ps5lab" /TC /wd4244 /wd4701 /wd4100
comp "$HERE/extra/clang-intrin-shim.c"
for f in dcn201-test-pattern dcn201-timing dcn201-stream ps5-display-mode; do
  comp "$R/driver/kmd/ps5hp/$f.c" /I"$R/driver/kmd/ps5hp" /TC /wd4244 /wd4701 /wd4100
done
comp "$R/driver/kmd/ps5hp/dcn201-generic.c" "${SHIM[@]}" /I"$R/driver/kmd/ps5hp" /I"$R/driver/shim" /TC /wd4244 /wd4701 /wd4100

echo "compiled ok=$ok failed=$bad"
[ "$bad" -eq 0 ]

if [ "$ACTION" = link ]; then
  rm -f "$OUT/bc250kmd.sys"
  RES_ARG=""
  if command -v llvm-rc >/dev/null 2>&1 && [ -f "$R/driver/kmd/bc250kmd.rc" ]; then
    mkdir -p "$OBJ/rcinc"
    ln -sf "$SI/shared/specstrings.h" "$OBJ/rcinc/SpecStrings.h"
    python3 -B "$R/tools/build/versionstamp.py" rc-header --version "$PKG_VER" --inf "$R/driver/kmd/bc250kmd.inf" --name bc250kmd.sys --out "$OBJ/version-stamp.h" --flavour release >>"$LOG" 2>&1
    if llvm-rc -I "$OBJ" -I "$OBJ/rcinc" -I "$SI/um" -I "$SI/shared" -FO "$OBJ/bc250kmd.res" "$R/driver/kmd/bc250kmd.rc" >>"$LOG" 2>&1; then
      RES_ARG="$OBJ/bc250kmd.res"
    fi
  fi
  lld-link /nologo /driver /subsystem:native,10.00 /entry:DriverEntry /nodefaultlib /release /opt:ref /opt:icf /machine:x64 \
    /tsaware:no /integritycheck:no /Brepro /merge:.retplne=.rdata /libpath:"$KL" aux_klib.lib displib.lib ntoskrnl.lib hal.lib bufferoverflowfastfailk.lib \
    libcntpr.lib ntstrsafe.lib cng.lib /out:"$OUT/bc250kmd.sys" /map:"$OUT/bc250kmd.map" $(ls "$OBJ"/*.obj | LC_ALL=C sort) $RES_ARG 2>&1 | tee -a "$LOG" | tail -20
  ls -la "$OUT/bc250kmd.sys"
fi
