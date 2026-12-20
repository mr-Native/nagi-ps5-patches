# Verification Record

- **PSWloader Release**: `PSWloader v1.4-PRE2.2` (tag `pswloader-v1.4-PRE2.2`)
- **Upstream Base**: `D-Ogi/amdgpu-wddm` (`v0.7.216.120-tester.39v8`, commit `00f1620a724196cf3bcd5407df071fb417ea6fc7`)
- **KMD Target Version**: `0.7.216.1319` (`FileVersion: 40.7.216.1319`, `ProductVersion: 40.7.216.1319`)
- **UMD Stack Version**: `40.7.216.120` (all 24 DriverStore UMD DLLs built & stamped against `39v8` base + M14C v3 PE Authenticode SHA-256 config rebind)
- **Status**: Clean-room KMD + UMD patch series, host unit tests, PE/flavour gates, reproducible `bc250kmd.sys` build, and live PlayStation 5 hardware/gaming tests passed.

## Clean-Room Build & Verification (`scripts/verify-clean.sh`)

- `[1/6]` **Leak Scan**: `0` personal/lab leaks across all patches, scripts, and metadata.
- `[2/6]` **KMD Patch Series (`patches/kmd/0001`-`0019`)**: All 19 patches apply cleanly via `git am` onto `D-Ogi/amdgpu-wddm` `00f1620a724196cf3bcd5407df071fb417ea6fc7`.
- `[3/6]` **KMD Host Unit Test (`device_profile_test.c`)**: `223 checks, 0 failures` (including PS5 Pro Viola `1002:13DA`/`13DC` DCN 2.01 caps & discrete split aperture policy).
- `[4/6]` **UMD Clean-Room `git am` Across All 4 Upstream Repositories**:
  - `D-Ogi/amdgpu-wddm` (`00f1620a7241...`): `0001` (D3D12 shell) + `0002` (ADL) - clean `git am` + x64/x86 build passed.
  - `D-Ogi/vkd3d-proton` (`673ea53721d6...`, ABI `1.15`): `0001`-`0003` - clean `git am` + x64/x86 build passed.
  - `D-Ogi/mesa-amdgpu-wddm`:
    - Hosted RADV (`7f06809aa5fb...`): `0001`-`0003` - clean `git am` + x64/x86 build passed.
    - System Vulkan x64 (`735969fe5b3e...`): `system-vulkan-x64/0001` - clean `git am` + x64 build passed.
    - System Vulkan x86 (`22ca648dc0fd...`): `system-vulkan-x86/0001` - clean `git am` + x86 build passed.
    - Zink Desktop (`761bc638b2d2...`) & OpenGL ICD (`8ed290efc7e4...`): `0003` - clean `git am` passed.
  - `D-Ogi/dxvk` (`f6f4d60a6735...`): `0001` (standalone upstream-ready generic VRAM budget / Pass 6 / async CS worker) + `optional/0002` (PSWloader FPS HUD compositor) - clean `git am` + x64/x86 build passed.
- `[5/6]` **Reproducible Clean-Room KMD Builds (`bc250kmd.sys`, PS5 + Stock BC-250)**:
  - `BC250_PS5_ENABLE=1`: `compiled ok=173 failed=0`, bit-for-bit reproducible SHA-256 `8fdbeda7dce867db3078f62653e975b27711078ed95d933c33cd4456ec7a94a1` (`1,484,800` bytes).
  - `BC250_PS5_ENABLE=0` (stock BC-250 non-PS5 build): `compiled ok=173 failed=0`, bit-for-bit reproducible SHA-256 `b0e2a4887d34ff232c6bfc406add01a2147bbbbee2c625c32ea7a96f5c35a87c` (`1,380,864` bytes), clean `flavour_gate.py` & `kmd_pe.py` pass.
- `[6/6]` **Quality Gates**:
  - `guard.obj`: clean (`EnableDpAudio` absent).
  - `versionstamp.py`: `FILEVERSION 40.7.216.1319`, `PRODUCTVERSION 40.7.216.1319`, `ProductVersion 0.7.216.1319`.
  - `flavour_gate.py --flavour release --kmd-only`: `PASS, 1 file(s), 0 failure(s)`.
  - `kmd_pe.py`: `"status": "pass"`, 4096-byte section alignment, W^X compliant.
- **UMD Package Integrity (`40.7.216.120`)**:
  - All 24 DriverStore UMD DLLs verified at `VS_VERSION_INFO 40.7.216.120` with OS-only PE imports (static zlib, zero stray runtime DLL dependencies).
  - Both `d3d11/amdgpu_wddm_d3d11.config` and `wow64/d3d11/amdgpu_wddm_d3d1132.config` verified at M14C v3 (`M14C\x03\x00\x00\x00`) with matching PE Authenticode SHA-256 digests (`CryptCATAdminCalcHashFromFileHandle2`).

## Live PlayStation 5 Hardware Verification (Windows 11 26H2, Oberon)

- **Driver & Security State**: `bc250kmd.sys 40.7.216.1318` (`Status=OK`, `CM_PROB_NONE`), `24/24` UMD DLLs at `40.7.216.119` (`Load=OK`, `Sig=Valid`), `ps5pwr 1.36.20.0`, `ps5btx 0.10.7.0`, Secure Boot + TPM 2.0 + CKS active, `3440x1440 @ 99 Hz` native output.
- **Graphics API & DirectMesh Conformance**:
  - Direct3D 11 (`DXVK` + M14C v3): `0x00000000`, `FL=0xC100`.
  - Direct3D 12 (`VKD3D-Proton` ABI 1.14): `12_0` & `12_1` `0x00000000`, `HighestShaderModel=6_8`, `MeshShaderTier=10`.
  - Vulkan (`RADV` system ICD): `VK_SUCCESS`, `1` hardware device.
  - OpenGL (`Zink`): `OPENGL_DRV_VALIDATE_2=1`.
  - Official `39v7` `mesh-probe --adapter hw --probe` (Issue `#134`): `CONFORMANCE mesh-ms PASS (0/4096)`, `CONFORMANCE mesh-as PASS (0/4096)`, `CONFORMANCE overall PASS`.
- **Live Gaming Test (Counter-Strike 2, `de_dust2`)**:
  - All 6 `40.7.216.119` UMD DLLs loaded live (`amdgpu_wddm_dxvk.dll`, `amdgpu_wddm_radv_d3d11.dll`, `amdgpu_wddm_d3d11.dll`, `amdgpu_wddm_vkd3d.dll`, `amdgpu_wddm_radv_d3d12.dll`, `bc250d3d_router.dll`).
  - Clean mode switch `3440x1440 @ 99 Hz` -> `1920x1080 @ 120 Hz` and back, average `105 FPS` (max `184 FPS`), steady `3.6-4.04 GB / 5.9 GB` local VRAM, `2219 MHz` GPU clock, `0` GPU/TDR/DWM/app errors.
- **Post-Game Warm Reboot**: Clean Windows restart back to `3440x1440`, `bc250kmd 40.7.216.1318 (OK)`, `ps5pwr 1.36.20.0`, `ps5btx 0.10.7.0`, `0` system GPU/driver errors.

## Companion Platform Driver Unit Tests (`ps5pwr 1.36.20.0`, Issue #132)

- `test_flava3_frl`: `PASS (0 failures)` (verifies gated per-ICC `icc_lock` acquisition/release so `FAST_MUTEX` at `APC_LEVEL` is never held across 1000 ms HDMI link settles or 3000 ms `0x7019` polls).
- `run-hotplug-tests.sh` (regular + ASan/UBSan): `1394 checks, 0 failures`.
- `test_ps5pwr.py`: `Ran 8 tests ... OK`.
