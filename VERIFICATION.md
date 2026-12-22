# Verification Record

- **PSWloader Release**: `PSWloader v1.4` (tag `pswloader-v1.4`)
- **Upstream Base**: `D-Ogi/amdgpu-wddm` (`v0.7.216.122-tester.39v10`, commit `e5210d3a93f61b0c64e2f0c20817f640b3ab3b44`)
- **KMD Target Version**: `0.7.216.1323` (`FileVersion: 40.7.216.1323`, `ProductVersion: 40.7.216.1323`, `CatalogId: 10a842d7bc8cc70f80a65bbb4583ea2dc60e72395444b997d1eae76e85688e3c`)
- **UMD Stack Version**: `40.7.216.122` (19 verified x64/WoW64 UMD DLLs built & stamped against `39v10` base + M14C v3 PE Authenticode SHA-256 config rebind; patched Zink OpenGL ICD preserved)
- **Status**: Clean-room KMD + UMD patch series, host unit tests, dual-flavour PE/flavour gates (`BC250_PS5_ENABLE=1` + stock `BC250_PS5_ENABLE=0`), reproducible `bc250kmd.sys` build (`180/180` TUs), and all x64 + WoW64 x86 UMD DLL builds passed. Live PS5 hardware verification pending for `39v10` (prior baseline below).

## Clean-Room Build & Verification (`scripts/verify-clean.sh`)

- `[1/6]` **Leak Scan**: `0` personal/lab leaks across all patches, scripts, and metadata.
- `[2/6]` **KMD Patch Series (`patches/kmd/0001`-`0021`)**: All 21 patches apply cleanly via `git am` onto `D-Ogi/amdgpu-wddm` `e5210d3a93f61b0c64e2f0c20817f640b3ab3b44`.
- `[3/6]` **KMD Host Unit Test (`device_profile_test.c`)**: `223 checks, 0 failures` (including PS5 Pro Viola `1002:13DA`/`13DC` DCN 2.01 caps & discrete split aperture policy).
- `[4/6]` **UMD Clean-Room `git am` Across All 4 Upstream Repositories**:
  - `D-Ogi/amdgpu-wddm` (`e5210d3a93f6...`): `0001` (D3D12 shell) + `0002` (ADL) - clean `git am` + x64/x86 build passed.
  - `D-Ogi/vkd3d-proton` (`edc5fc2b7b5c...`, ABI `1.16`): `0001`-`0003` - clean `git am` + x64/x86 build passed.
  - `D-Ogi/mesa-amdgpu-wddm`:
    - Unified RADV / System Vulkan x64+x86 (`ba70f69dac90...`): `0001`-`0003` + `system-vulkan-{x64,x86}/0001` - clean `git am` + x64/x86 build passed.
    - Zink Desktop (`761bc638b2d2...`) & OpenGL ICD (`8ed290efc7e4...`): `0003` - clean `git am` passed.
  - `D-Ogi/dxvk` (`f24e49d1fa5a...`): `0001` (standalone upstream-ready generic VRAM budget / Pass 6 / async CS worker) + `optional/0002` (PSWloader FPS HUD compositor) - clean `git am` + x64/x86 build passed.
- `[5/6]` **Reproducible Clean-Room KMD Builds (`bc250kmd.sys`, PS5 + Stock BC-250)**:
  - `BC250_PS5_ENABLE=1`: `compiled ok=180 failed=0`, clean link, `flavour_gate.py` & `kmd_pe.py` pass.
  - `BC250_PS5_ENABLE=0` (stock BC-250 non-PS5 build): `compiled ok=180 failed=0`, clean link, `flavour_gate.py` & `kmd_pe.py` pass.
- `[6/6]` **Quality Gates**:
  - `guard.obj`: clean (`EnableDpAudio` absent).
  - `versionstamp.py`: `FILEVERSION 40.7.216.1323`, `PRODUCTVERSION 40.7.216.1323`, `ProductVersion 0.7.216.1323`.
  - `flavour_gate.py --flavour release --kmd-only`: `PASS, 1 file(s), 0 failure(s)`.
  - `kmd_pe.py`: `"status": "pass"`, 4096-byte section alignment, W^X compliant.
- **UMD Package Integrity (`40.7.216.122`)**:
  - All 19 verified x64 + WoW64 UMD DLLs (`d3d12`, `vkd3d`, `radv_d3d12`, `radv_d3d11`, `vulkan_radeon`, `dxvk`, `d3d11`, `bc250d3d_router`, `atiadlxx`/`atiadlxy`, `amdgpu_wddm_gl`) verified at `VS_VERSION_INFO 40.7.216.122` with OS-only PE imports (static CRT/zlib, zero stray runtime DLL dependencies).
  - Required patch markers verified in built binaries (`falling back to tiled allocation` in `amdgpu_wddm_d3d12{,32}.dll`, `Map(WRITE_DISCARD) OOM fallback` in `amdgpu_wddm_dxvk{,32}.dll`, `ReleaseVersion` + `RadeonSoftwareVersion` in `atiadl{xx,xy}.dll`, `GFX1013`/`RADV` in `vulkan_radeon{,32}.dll`).
  - `opengl/amdgpu_wddm_gl.dll` preserved from the patched `0003` Zink build (`8ed290efc7e4...` unchanged upstream) and re-stamped to `40.7.216.122`.
  - Both `d3d11/amdgpu_wddm_d3d11.config` and `wow64/d3d11/amdgpu_wddm_d3d1132.config` rebound & verified at M14C v3 (`M14C\x03\x00\x00\x00`) with matching PE Authenticode SHA-256 digests (`CryptCATAdminCalcHashFromFileHandle2`) during `build-release.sh`.

## Live PlayStation 5 Hardware Verification (Prior `39v7` Baseline — Windows 11 26H2, Oberon)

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
