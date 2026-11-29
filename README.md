# Droidspaces kernel for Motorola razr fold (blanc_g), build W3WBS36.36-123-2-1

**Status: the kernel builds and the pristine build is ABI-identical to the phone. The Droidspaces build is
still being checked. Nothing here has been booted on a phone yet.** Do not flash anything built from this
until every check below passes.

Source: Motorola's published tag `MMI-W3WBS36.36-123-2-1` (kernel-msm issue #906).
Build helpers derive from https://github.com/zorrobyte/razr-fold-2026-kernel-build (credit to that author).

## What it does
Builds Motorola's own kernel tree for this exact build with the options Droidspaces needs, and keeps the
stock `vendor_dlkm` / `system_dlkm` modules loadable, so only the boot image is replaced.

- `configs/droidspaces.fragment`: the option list Droidspaces itself documents as ABI-safe for GKI kernels
  (Droidspaces `Documentation/Kernel-Configuration.md`, "GKI kernels"). Keep it short. A first attempt that also
  enabled `CONFIG_CGROUP_DEVICE` grew `css_set` from 456 to 480 bytes and made 394 of 431 stock modules fail the
  symbol-CRC check (`logs/phase4-crc.txt`, `logs/phase6-structs.txt`).
- `patches/droidspaces/droidspaces-upstream-6.12-sysvipc.patch`: Droidspaces' own patch for GKI 6.12. It moves
  `sysvsem` / `sysvshm` into the existing 28-byte hole in `task_struct` and marks them `__kabi_ignored`.
  The other two patches in that folder are alternatives (`DS_KABI=reloc` or `use`) and are not the default.
- Nothing disables `CONFIG_MODVERSIONS` and nothing force-loads modules.

## Measured so far (see `logs/`)
- Pristine build (no Droidspaces change): all 431 stock modules have the same symbol CRCs as the phone.
- Droidspaces build with `CONFIG_CGROUP_DEVICE`: 394 of 431 modules mismatch.
- Droidspaces build without `CONFIG_CGROUP_DEVICE`: see `logs/phase7-*.txt` (this is the current test).

## Steps (native x86-64 Linux, 32 GB RAM, ~200 GB free disk)
1. `scripts/verify-tags.sh`      – every manifest revision resolves; writes `TAGS.lock`
2. `scripts/bootstrap.sh`        – `repo sync` of AOSP base + Motorola overlay (~60 GB)
3. `DROIDSPACES=0 scripts/build.sh perf` – pristine build first; proves the toolchain and tree work
4. `scripts/build.sh perf`       – Droidspaces build
5. `scripts/check-config.sh <Image>` – all required options are really `=y` in the final config
6. `scripts/phase3-crc.sh`       – symbol CRCs of every stock module against the build (needs `stock/`)
7. `scripts/phase3b.sh`          – `task_struct` layout and config against the phone's stock
8. Only then: test with `fastboot boot` (not `flash`) from the bootloader; keep stock boot.img ready.

## Known open points
- `kernel_platform-build-kernel` has no tag for this build; it stays at `MMI-W3WB36.36-48-5`.
- The stock `vendor_dlkm` has about 148 modules that `canoe_perf_dist` does not produce, so this project does not
  rebuild or flash `vendor_dlkm` / `system_dlkm`. For about 16 of them the source repositories exist in Motorola's
  GitHub organisation but carry no tag for this build (mm-drivers, mmrm-driver, video-driver, datarmnet,
  datarmnet-ext).
- The manifest does not yet include `vendor-qcom-opensource-data-kernel`, which Motorola did tag for this build.
- Whether Docker/systemd then run well on 6.12 under APatch is unverified.
