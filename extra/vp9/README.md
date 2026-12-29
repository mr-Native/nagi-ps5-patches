# One VP9 keyframe on Oberon

Patch 0038 adds a diagnostic for PCI 1002:13FC. It is off by default.
No hardware result yet. The DEC queue, surface layout, firmware feedback and
timeout recovery still need testing on a console. An incorrect submission
could hang the display. Keep this out of release builds.

## Check the packets without a GPU

Apply the KMD series to the pinned upstream tree first. With Python 3, FFmpeg
and a C11 compiler available, run this from the patch repo.

    UPSTREAM_REPO=/path/to/patched-amdgpu-wddm bash extra/vp9/test.sh

The tests cover the VP9 header, buffer layout, command order, queue wrap,
busy queue, timeouts and NV12 row padding. A mock advances the fence.
The synthetic pixels only test the readback code.

## Build the diagnostic

Use the usual PS5 build with the extra flag below. This also needs FFmpeg.

    UPSTREAM_REPO=/path/to/patched-amdgpu-wddm WDK_DIR=/path/to/wdk \
      BC250_PS5_VP9_TRIAL=1 bash scripts/apply-and-build.sh link

The sample is one 640x360 Profile 0 frame from FFmpeg testsrc2 encoded with
libvpx-vp9. fixture.py checks the IVF and decoded NV12 hashes before generating
the header in the object directory. No firmware or signing material is included.

Build the Windows probe with MinGW-w64 and the patched KMD headers.

    g++ -std=c++17 -O2 -I/path/to/patched-amdgpu-wddm/driver/kmd extra/vp9/probe.cpp -ldxgi -ldxguid -o probe.exe

Running probe.exe alone only queries the adapter. On a test system with a
trusted diagnostic build loaded, --first-frame requests the test after checking
the PCI ID, capability bit and marker. Exit 6 means the request was skipped.
The driver requires an administrator, an idle encoder and a fresh VCN instance.
It accepts one trial per device start. No user-provided stream or GPU addresses
are accepted. A pass requires all 345600 visible NV12 bytes to match FFmpeg.

The message layout and probability tables come from AMD Mesa
[ac_vcn_dec](https://github.com/D-Ogi/mesa-amdgpu-wddm/tree/ba70f69dac90fb746323ef04ab5467458d201b3d/src/amd/common).
The packet sequence follows [Linux v6.18 VCN 2.0](https://github.com/torvalds/linux/blob/v6.18/drivers/gpu/drm/amd/amdgpu/vcn_v2_0.c).
