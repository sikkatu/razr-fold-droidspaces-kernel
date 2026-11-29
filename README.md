# Droidspaces kernel for Motorola razr fold (blanc_g), build W3WBS36.36-123-2-1

**Status: scaffold, NOT yet built or booted.** Nothing here has been run on a phone.
Do not flash anything built from it until all three checks below pass.

Source: Motorola's published tag `MMI-W3WBS36.36-123-2-1` (kernel-msm issue #906).
Build helpers derive from https://github.com/zorrobyte/razr-fold-2026-kernel-build (credit to that author).

## What it does
Builds Motorola's own kernel tree for this exact build with the options Droidspaces needs
(`configs/droidspaces.fragment`) and keeps the `task_struct` layout identical to the
SYSVIPC=off stock layout (`patches/droidspaces/task_struct-sysvipc-kabi.patch`), so the stock
vendor modules keep working.

## Steps (native x86-64 Linux, 32 GB RAM, ~200 GB free disk)
1. `scripts/verify-tags.sh`      – every manifest revision resolves; writes `TAGS.lock`
2. `scripts/bootstrap.sh`        – `repo sync` of AOSP base + Motorola overlay (~60 GB)
3. `DROIDSPACES=0 scripts/build.sh perf` – pristine build first; proves the toolchain and tree work
4. `scripts/build.sh perf`       – real build
5. `scripts/check-config.sh`     – all required options are really `=y` in the final .config
6. `scripts/check-abi.sh stock-btf.bin <vmlinux>` – task_struct offsets equal the phone's stock
7. Only then: test with `fastboot boot` (not `flash`) from the bootloader; keep stock boot.img ready.

## Known open points
- `kernel_platform-build-kernel` has no tag for this build; it stays at `MMI-W3WB36.36-48-5`.
- kernel-common at the new tag is a Motorola merge commit ("GKI android16-6.12-2025-09_r37") while
  `kernel-msm/android/ACK_SHA` still says r15; whether module CRCs match the stock vendor_dlkm is unverified.
- Droidspaces' own kABI patch is NOT used: it inserts 24 bytes before `se`. Not tested either way.
- Whether Docker/systemd then run well on 6.12 under APatch is unverified.
