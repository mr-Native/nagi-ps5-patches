# nagi-ps5-patches

Reproducible kernel-mode and user-mode patch series to run [`D-Ogi/amdgpu-wddm`](https://github.com/D-Ogi/amdgpu-wddm) (NAGi) on PlayStation 5 (Oberon: `1002:13FC`/`13DB`/`13F9`/`13FA`/`13FB`) and PlayStation 5 Pro (Viola: `1002:13DA`/`13DC`).

Everything PS5-specific in the KMD is gated behind `BC250_PS5` so stock BC-250 behavior stays untouched. All UMD patches are split per upstream repo so they can be applied directly via `git am` or cherry-picked individually.

## Pinned Upstream Base (`UPSTREAM.json`)

| Component | Upstream Repo | Base Tag / Commit | Patches |
| --- | --- | --- | --- |
| KMD (`bc250kmd.sys`) | `D-Ogi/amdgpu-wddm` | `v0.7.216.122-tester.39v10` (`e5210d3a93f6`) | `patches/kmd/0001`–`0038` |
| D3D12 shell, ADL & H.264 MFT | `D-Ogi/amdgpu-wddm` | `v0.7.216.122-tester.39v10` (`e5210d3a93f6`) | `patches/umd/amdgpu-wddm/0001`–`0003` |
| VKD3D-Proton (ABI 1.16) | `D-Ogi/vkd3d-proton` | `edc5fc2b7b5c` | `patches/umd/vkd3d-proton/0001`–`0003` |
| Mesa RADV & Zink | `D-Ogi/mesa-amdgpu-wddm` | Unified RADV / System VK x64+x86 `ba70f69dac90`, Zink `761bc638b2d2` / GL `8ed290efc7e4` | `patches/umd/mesa-amdgpu-wddm/` (`0001`–`0003` + `system-vulkan-{x64,x86}/0001`) |
| DXVK (D3D11 engine) | `D-Ogi/dxvk` | `f24e49d1fa5a` | `patches/umd/dxvk/0001` *(standalone upstream-ready)*, `optional/0002` *(PSWloader HUD)* |

Corresponding PSWloader release: **`PSWloader v1.4`** (tag `pswloader-v1.4`).

## What's Inside

### KMD (`patches/kmd/`)
- **Hardware bring-up (`0001`, `0004`, `0006`, `0008`, `0009`, `0011`, `0013`)**: Direct GFX/CP/RLC/SDMA microcode loading, VBIOS ATOM POST, Viola `viola_*.bin` & 30-WGP (60 CU) unlock, golden registers in `g_MmioGfxAllow`, and RLC/SMU warm-restart preservation.
- **Display & HDMI (`0002`, `0003`, `0007`, `0010`, `0012`, `0014`–`0038`)**: DCN 2.0.1 split-pipe (`HUBP0`/`HUBP3`) mirror & dual-pipe HW cursor, `ps5pwr` HDMI bridge + hotplug EDID/real-mode switching, Viola DCN 2.01 caps & zero-`CLK4` refclk fallback, DENTIST `0x7f` guard, stepped `DISPCLK` ladder, 600 MHz `DPREFCLK` FRL pixel `DP_DTO0_MODULO` for 4K100/120 Hz (`0021`), FLAVA3 post-`DpAudioStart` stages 12+13 audio refresh (`0020`), RGB 4:4:4 / MSA reset on stop, and VERDE native HDMI 2.1 FRL 4K100/120 for PS5 Slim (`0038`).
- **Memory budget (`0005`)**: `BC250_BUDGET_DISCRETE_SPLIT` (`NonLocalBudgetGroup = 1`) for Oberon and Viola so `NonLocalBudget` does not collapse to 0 under `EnableSharedResidency = 1`.

### UMD (`patches/umd/`)
- **`amdgpu-wddm/`**: D3D12 shell (`DENY_L0_DEMOTION`, linear shared tiled fallback, emulated VRS Tier 2 alongside `39v8` software VRS Tier 1 & SM 6.10 baseline), ADL `RadeonSoftwareVersion` / `ReleaseVersion` reporting, and `mft-h264` multi-slice parallel CAVLC + 64-bit BitWriter + zero-copy mapped readback + low-latency deblock-off.
- **`vkd3d-proton/`**: Generic VRS Tier 2 1x1 emulation, batched threadless disk-cache flush, and GTT spillover headroom guard.
- **`mesa-amdgpu-wddm/`**: Separate LOCAL/NON_LOCAL VRAM heaps + OS budget on `>= 2 GiB` Windows APUs (`0001` + `system-vulkan-{x64,x86}/0001`), DirectMesh preset for PS5 Oberon PCI IDs (`13FC`/`13DB`/`13F9`–`13FB`, excluding PS5 Pro Viola `13DA`/`13DC` where `CHIP_GFX1013` fallback is used, `0002`), and Zink clock-overflow wait fix (`0003`).
- **`dxvk/`**: Device-local-only VRAM budget, Pass 6 age-gated host-swap eviction, and async CS worker with backpressure (`0001`). `optional/0002` adds the PSWloader FPS overlay compositor (skip it for upstream NAGi integration).

## Quick Start

```bash
# Check UPSTREAM.json against the latest stable D-Ogi/amdgpu-wddm release
./scripts/check-upstream.sh

# Clean-room verify: leak scan, git am across all repos, host unit tests, full KMD build + PE/flavour gates
UPSTREAM_REPO=/path/to/amdgpu-wddm \
UPSTREAM_VKD3D_REPO=/path/to/vkd3d-proton \
UPSTREAM_MESA_REPO=/path/to/mesa-amdgpu-wddm \
UPSTREAM_DXVK_REPO=/path/to/dxvk \
WDK_DIR=/path/to/wdk \
./scripts/verify-clean.sh

# Build bc250kmd.sys only on an already-patched tree (set BC250_PS5_ENABLE=0 for stock BC-250 flavour)
UPSTREAM_REPO=/path/to/patched-amdgpu-wddm WDK_DIR=/path/to/wdk ./scripts/apply-and-build.sh link
```

## Notes for Upstream NAGi Integration & Unified EV Signing

- **UMD (`patches/umd/`) — Already Single-Binary Generic**: Every patch under `amdgpu-wddm/`, `vkd3d-proton/`, `mesa-amdgpu-wddm/`, and `dxvk/0001` uses runtime PCI DeviceID / WDDM capability checks (skip `dxvk/optional/0002`, which is the PSWloader HUD overlay). One EV/Authenticode-signed UMD package serves ASRock BC-250 (`13F8`/`13FE`), PS5 Oberon (`13FC`/`13DB`/`13F9`–`13FB`), and PS5 Pro Viola (`13DA`/`13DC`) simultaneously.
- **KMD (`patches/kmd/0001`–`0038`) — Clean Dual-Flavour Today & Straightforward Single-Binary Unification**:
  - `BC250_PS5_ENABLE=1` builds the PS5/PS5 Pro KMD (`bc250kmd.sys`), and `BC250_PS5_ENABLE=0` builds the unmodified stock BC-250 KMD path (both verified in `scripts/verify-clean.sh` including `flavour_gate.py` and `kmd_pe.py`).
  - Most PS5 KMD additions already dispatch at runtime on `Device->Profile` (`BC250_DISPLAY_EXTERNAL_BRIDGE`, `Ps5SplitMirror`, and Viola PCI IDs `13DA`/`13DC`). To merge both flavours into **one single EV-signed `bc250kmd.sys`** without `#ifdef BC250_PS5`, only the remaining compile-time `#if defined(BC250_PS5)` `#else` branches in `psp.c` (direct ucode load vs. PSP ring/TMR), `smu.c` (EMC-managed SMU clock report), `dpaudio_seq.c` (FLAVA3 `DP_SEC_STREAM_ENABLE`), `guard.c` (`g_Ps5Gate` defaults), and `ps5_platform.c` / `dcn_cursor.c` need to key off `Device->Profile->DisplayRoute == BC250_DISPLAY_EXTERNAL_BRIDGE` at runtime.

See [`VERIFICATION.md`](VERIFICATION.md) for the full clean-room and live PS5 hardware test results.
