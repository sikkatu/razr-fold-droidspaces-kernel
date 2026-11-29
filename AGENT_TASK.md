# Task for the coding agent: build a Droidspaces-capable kernel for Motorola razr fold (blanc_g)

Owner: sikkatu. Repo: `sikkatu/razr-fold-droidspaces-kernel` (public).
Target phone build: `W3WBS36.36-123-2-1`, SM8845 "canoe", Android 16, GKI 6.12.38, unlocked bootloader, APatch root.
Stock kernel string on the phone: `6.12.38-android16-5-gc11e7c3c844a-ab16026945-4k`.

Goal: a kernel that has the options Droidspaces needs (`configs/droidspaces.fragment`) and still works with the
phone's STOCK vendor modules, built from Motorola's published source tag `MMI-W3WBS36.36-123-2-1`, reproducibly
and with evidence anyone can check. This repo is a scaffold: **nothing in it has been run yet.** Expect to fix it.

## How we work (IMPORTANT: you have NO shell)
You can only read and write this GitHub repo. The OWNER runs every command on a Linux VM and `git push`es the results.
- Everything you write must be runnable as-is by a human: exact commands, one per line, in order, with the expected result.
- The owner runs commands through `scripts/run-logged.sh <name> <command...>`, which saves output to `logs/<name>.txt`
  and then does `git add logs && git commit && git push`. Read those logs from the repo; do not ask for pasted text unless a log is missing.
- Large or proprietary files (`stock/`, build output, images) stay on the VM and are never in git (`.gitignore`).
- Work in small steps: each reply = (1) what the last log shows, (2) the next exact commands for the owner, (3) any script fixes already committed.
- `scripts/check-modules.py` already exists and was tested on a synthetic ELF only; check it against a real module first.

## Hard rules
1. Never tell the owner to run a command that writes to the phone before Phase 6, and never without a stock-boot rollback line next to it.
2. Never publish an image as "working" before phases 0-4 pass. Unverified output is labelled `UNTESTED` in the release title.
3. Do not commit sources, `.repo`, build output, or images to git. Releases only.
4. No secrets in the repo or logs.
5. Keep a `BUILD-LOG.md` (dated, what was run, what failed, what you changed and why). Fix scripts in the repo, not only locally.
6. If a phase fails twice for the same reason, stop and report: what you tried, exact error, your hypothesis.

## Phase 0 - environment (report, don't fix silently)
- Native x86-64 Linux; >=32 GB RAM (swap ok), >=200 GB free; `repo`, `git`, `python3`, `patch`, `curl`, `pahole` (dwarves).
- Reach `github.com/MotorolaMobilityLLC` and `android.googlesource.com` (the latter may be blocked on some networks).
- Output: `docs/ENV.md` with the real numbers.

## Phase 1 - tags and sources
1. `scripts/verify-tags.sh` -> commit `TAGS.lock` (repo -> commit SHA). All 40 must resolve.
2. `scripts/bootstrap.sh ~/kp-canoe` (resumable `repo sync`, ~60 GB).
3. Record in `BUILD-LOG.md`: SHA of `common/` HEAD (expect `49d57031b25ce1587c0bc107ab5afd6a35b9f834`),
   `soc-repo` (`6832605117e7cdaa7750fded0d89fcc6cabcbb7b`), devicetree (`7f20a316baa8dc569f7b2237e44a885d058dd46f`).
- Known open point: `kernel_platform-build-kernel` has no tag for this build; it is pinned at `MMI-W3WB36.36-48-5`.
  If the build breaks because of this, check Motorola's branches for a newer commit and report; do not guess.

## Phase 2 - pristine baseline build (no Droidspaces)
`DROIDSPACES=0 scripts/build.sh perf ~/kp-canoe`
- Expected build problems and their fixes are already commented in `scripts/build.sh` (they came from the 48-5 build; some may not apply).
- Output: `out/msm-kernel-canoe-perf/dist/` (Image, dtbs, modules, vendor_dlkm). Save `Module.symvers`, `.config`, `vmlinux` (keep, don't publish vmlinux).

## Phase 3 - does the pristine build match the phone's stock modules? (decides everything)
The owner supplies `stock/modules/` = `adb pull /vendor_dlkm/lib/modules` and `/vendor/lib/modules`, plus
`stock/btf-vmlinux.bin` = `/sys/kernel/btf/vmlinux` (root needed).
Use `scripts/check-modules.py` (already written; it does):
- parse each stock `.ko` ELF section `__versions` (entries: `unsigned long crc` + `char name[56]`, 64 bytes each on arm64),
- compare every symbol CRC with the built `Module.symvers` (vmlinux + module exports),
- print a table: modules fully matching / modules with mismatches (list symbols) / symbols missing.
Also run `scripts/check-abi.sh stock/btf-vmlinux.bin <vmlinux>` (task_struct layout vs stock).
Result A: all match -> go on. Result B: mismatches in the pristine build -> STOP, report the symbol list;
the cause is a different kernel-common than the one Motorola shipped, and the plan changes.

## Phase 4 - Droidspaces build
1. `scripts/build.sh perf ~/kp-canoe` (applies fragment, IPC exports, `task_struct` relocation patch).
2. `scripts/check-config.sh`: every option in `configs/required-options.txt` must be `=y`. A missing one = Kconfig dependency problem; find which dependency.
3. Re-run `check-modules.py` and `check-abi.sh` against this build.
   - Pass condition: task_struct identical to stock; no new CRC mismatches in stock modules compared with Phase 3.
   - If CRCs of core symbols changed because of the namespace options, report which symbols and which structs. Do NOT enable `FORCE_LOAD_MODULES=1` on your own; the owner decides.
   - Fallback to evaluate and report (not to apply silently): rebuilding Motorola's vendor modules from the same tree and shipping them (they are in the dist), instead of keeping the stock ones.

## Phase 5 - boot image
GKI `boot.img` = stock header + kernel only. Write `scripts/make-boot.sh`:
- input: stock `boot.img` of build W3WBS36.36-123-2-1 (owner supplies), built `Image`
- unpack with AOSP `unpack_bootimg` (or magiskboot), keep every header field (os_version, patch level, cmdline, header_version, page size),
  replace the kernel, repack with `mkbootimg`, same compression as stock;
- output `boot-droidspaces-unpatched.img` + SHA256. The owner patches it with APatch and tests with `fastboot boot`.
- Do not touch vbmeta, init_boot, vendor_boot.

## Phase 6 - publish
- Release `vYYYYMMDD-W3WBS36.36-123-2-1` on `sikkatu/razr-fold-droidspaces-kernel`, assets: `boot-droidspaces-unpatched.img`,
  `SHA256SUMS`, `.config`, `TAGS.lock`, `check-config.txt`, `check-modules.txt`, `check-abi.txt`, `BUILD-LOG.md`, the exact patch/fragment.
- Title ends with `UNTESTED ON DEVICE` until the owner confirms a boot.
- README (English): what it is, which exact phone build it fits, how to verify the hashes, how to rebuild it yourself, bold warning "wrong build = bootloop".
- After a successful publish and only after the owner says so: delete `~/kp-canoe` and `.repo` caches.

## Report format (after every phase, short)
Phase, pass/fail, evidence (command + key output lines), next step, anything you need from the owner.
