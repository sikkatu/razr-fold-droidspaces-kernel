<p align="center">
  <img src="docs/images/banner.png" alt="Droidspaces: Linux container with systemd on Motorola RAZR Fold" width="100%">
</p>

<p align="center">
  <b>English</b> · <a href="README.ru.md">Русский</a> · <a href="README.zh-CN.md">中文</a>
</p>

# Droidspaces kernel for Motorola razr fold (blanc_g)

A reproducible build of a [Droidspaces](https://github.com/ravindu644/Droidspaces-OSS)-capable GKI 6.12 kernel for the
**Motorola razr fold 2026** (`blanc_g`, Snapdragon SM8845 "canoe", Android 16), built from Motorola's own published
source tag, with step-by-step instructions to build it, test it, root it and install it.

> **Fits exactly one phone build: `W3WBS36.36-123-2-1`** (stock kernel
> `6.12.38-android16-5-gc11e7c3c844a-ab16026945-4k`). On any other build the stock modules will not match.
> **A wrong build means a bootloop.** Never flash before the checks in Part C pass, and always keep a backup of your
> current `boot` partition (Part A).

The picture above is an illustration of the goal. What works today is listed right below.

**Just want to use it?** You do not have to build anything: see [Quick install](#quick-install).

## Status

| | |
|---|---|
| ✅ | Builds from Motorola's tag `MMI-W3WBS36.36-123-2-1` (kernel-msm issue #906); every source revision is pinned in `TAGS.lock`. |
| ✅ | The pristine build (no Droidspaces change) has the same symbol CRCs as the phone: **431 of 431** stock modules match. |
| ✅ | The Droidspaces build keeps that: **431 of 431** match, `rust_binder.ko` 231 of 231 imports match, 0 differences in Rust symbol CRCs. |
| ✅ | Boots on the phone with `fastboot boot`: the same **535 modules** load as on the stock kernel. APatch root works on it. |
| ✅ | `droidspaces check` finds every MUST HAVE and RECOMMENDED feature. |
| ✅ | Flashed permanently on the author's phone: after a normal reboot, a Debian 13 container and its terminal run from the Droidspaces app. **Install the kernel permanently and reboot before the first container start** (see [section 12](#12-if-the-container-exits-right-after-start)). |
| ✅ | Checked inside the Debian 13 container: `systemctl is-system-running` = `running` with no failed units, SysV shared memory and semaphores can be created and removed, overlayfs and cgroup v2 are present. |
| ✅ | Docker 26.1.5 (`docker.io` from Debian 13) runs inside the container with the `overlay2` storage driver on cgroup v2, and `docker run hello-world` works. Docker warns that memory, CPU and IO limits are unavailable: the cgroup controllers are not delegated into the container, so `--memory` and `--cpus` do not limit anything. |

<a id="quick-install"></a>
## Quick install: use the prebuilt kernel (no building)

For anyone who only wants Droidspaces on this phone. The `boot.img` in the [latest release](https://github.com/sikkatu/razr-fold-droidspaces-kernel/releases/latest) is the kernel built
by this repository, so you can skip the build machine and Parts B and C.

**You need:** a razr fold on build `W3WBS36.36-123-2-1` with an unlocked bootloader (unlocking wipes the phone),
[APatch](https://github.com/bmax121/APatch) root, a USB cable, `adb` + `fastboot` on a computer, and the [Droidspaces app](https://github.com/ravindu644/Droidspaces-OSS/releases).
On any other build do not flash: the stock modules will not match and the phone will bootloop.

**1. Check the build and back up `boot`.** The backup is your rollback.

```bash
adb devices                                         # the phone must be listed as "device"
adb shell getprop | grep -F W3WBS36.36-123-2-1      # must print at least one line
S=$(adb shell getprop ro.boot.slot_suffix | tr -d '\r'); echo "active slot suffix: $S"      # _a or _b
adb shell "su -c 'dd if=/dev/block/by-name/boot$S of=/sdcard/Download/boot${S}_backup.img bs=4M'"
adb pull /sdcard/Download/boot${S}_backup.img ~/boot${S}_backup.img && sha256sum ~/boot${S}_backup.img
```

**2. Download the image.** Get the `.img` and its `.sha256` from the [latest release](https://github.com/sikkatu/razr-fold-droidspaces-kernel/releases/latest), then verify it and copy it
to the phone. This is the **unpatched** image; it has no root yet.

```bash
F=boot-blanc_g-W3WBS36.36-123-2-1-droidspaces.img    # the name of the file you downloaded
cd ~/Downloads && sha256sum -c $F.sha256              # must print: OK
adb push ~/Downloads/$F /sdcard/Download/boot_ds.img
```

**3. Patch it with APatch.** On the phone open the APatch manager, tap **Install** (patch icon), choose `boot_ds.img`,
enter your SuperKey and wait for "success". (The manager shows "not installed" while the phone runs another kernel; that
is normal.) Then pull the result:

```bash
P=$(adb shell 'ls -t /sdcard/Download/apatch_patched_*.img | head -1' | tr -d '\r'); echo "$P"
adb pull "$P" ~/boot_ds_apatch.img
```

**4. Flash it to the active slot and reboot.** Flash only `boot`. To test first without writing anything, run
`fastboot boot ~/boot_ds_apatch.img` instead of the flash line; the next reboot returns to your old kernel.

```bash
adb reboot bootloader
fastboot getvar current-slot                          # prints: current-slot: a   (or b)
fastboot flash boot_a ~/boot_ds_apatch.img            # use the slot printed above
fastboot reboot
```

**5. Install Droidspaces.** Install the APK from the [Droidspaces releases](https://github.com/ravindu644/Droidspaces-OSS/releases), grant root and let the app install its
backend. The app then asks for a reboot: **do it, it is required**, otherwise containers exit right after start. After the
reboot check the kernel and the features:

```bash
adb shell 'su -c "uname -r; /data/local/Droidspaces/bin/droidspaces check"'
```

Expected: `6.12.38-android16-5-maybe-dirty-4k` and every MUST HAVE and RECOMMENDED item found (Macvlan and Process limit
are missing on purpose). Then create a container in the app, for example Debian 13.

**If the phone does not boot or you want the stock kernel back,** flash your backup from step 1:
see [Part F](#9-part-f-make-it-permanent-and-roll-back). After an OTA update this kernel no longer matches the phone:
do not flash it over a different build. The full build guide below is only for people who want to build the kernel
themselves.

## Contents

1. [What this is and how it works](#1-what-this-is-and-how-it-works)
2. [Requirements](#2-requirements)
3. [Overview of the steps](#3-overview-of-the-steps)
4. [Part A: prepare the phone and collect the stock files](#4-part-a-prepare-the-phone-and-collect-the-stock-files)
5. [Part B: set up the build machine and fetch the sources](#5-part-b-set-up-the-build-machine-and-fetch-the-sources)
6. [Part C: build and verify](#6-part-c-build-and-verify)
7. [Part D: test on the phone and get root](#7-part-d-test-on-the-phone-and-get-root)
8. [Part E: install and check Droidspaces](#8-part-e-install-and-check-droidspaces)
9. [Part F: make it permanent, and roll back](#9-part-f-make-it-permanent-and-roll-back)
10. [Build options](#10-build-options)
11. [What the verification scripts check](#11-what-the-verification-scripts-check)
12. [If the container exits right after start](#12-if-the-container-exits-right-after-start)
13. [Troubleshooting](#13-troubleshooting)
14. [Repository layout](#14-repository-layout)
15. [Open points](#15-open-points)
16. [Credits](#16-credits)

## 1. What this is and how it works

Droidspaces runs full Linux distributions (with systemd) in containers on Android. It needs kernel options that the
stock phone kernel does not have: SysV IPC, IPC and PID namespaces, devtmpfs, POSIX message queues, and a few netfilter
modules (the full list is `configs/droidspaces.fragment`).

The difficulty is that the phone loads about 430 **stock vendor modules** (`vendor_dlkm`, `system_dlkm`). With
`CONFIG_MODVERSIONS` every module carries the CRC of each kernel symbol it uses. If your kernel computes a different CRC
for even one of them, that module is refused, and the phone bootloops. Changing kernel options changes struct layouts,
and struct layouts change CRCs. So this project does three things:

1. **Builds Motorola's own tree** (`kernel-common` at the build tag, not stock Google GKI), so the pristine build already
   has the phone's CRCs. This is checked module by module (`scripts/phase3-crc.sh`).
2. **Enables only the options Droidspaces documents as ABI-safe for GKI.** `CONFIG_CGROUP_DEVICE`, `CONFIG_CGROUP_PIDS`
   and `CONFIG_CFS_BANDWIDTH` are left off on purpose. A first attempt with `CONFIG_CGROUP_DEVICE` grew `css_set` from
   456 to 480 bytes and made 394 of 431 stock modules fail (`logs/phase4-crc.txt`, `logs/phase6-structs.txt`).
3. **Applies Droidspaces' own kABI patch for GKI 6.12.** It moves `sysvsem` / `sysvshm` into the existing 28-byte hole in
   `task_struct` (marked `__kabi_ignored`), so no existing member moves. Because the prebuilt `rust_binder.ko` also
   imports Rust symbols whose names and CRCs depend on what `bindgen` sees, `scripts/rust-compat.py` hides SysV IPC from
   `bindgen` and keeps one helper (`rust_helper_from_kuid`) built, so those names and CRCs stay identical too.

Because the CRCs match, **only `boot.img` is replaced**. The stock `vendor_dlkm`, `system_dlkm`, `vendor_boot`, `dtbo`,
`vbmeta` and `init_boot` stay untouched. Nothing disables `CONFIG_MODVERSIONS` and nothing force-loads modules.

The built kernel reports `6.12.38-android16-5-maybe-dirty-4k` (the stock one reports
`…-gc11e7c3c844a-ab16026945-4k`). That is expected: the kernel skips the release part of the module version string when
the module has CRCs, and Android's first-stage init finds the module directory by major.minor only.

## 2. Requirements

**Build machine** (native x86-64 Linux; an ARM Mac cannot run the AOSP x86 toolchain)

- 32 GB RAM or more (swap helps), about 200 GB free disk (the source sync alone is about 60 GB).
- Fast access to `github.com` and `android.googlesource.com`.
- Packages (Debian/Ubuntu names): `git python3 patch curl dwarves binutils`, plus the Google `repo` tool.
  The compiler (clang) and the build system (Bazel/Kleaf) come with the synced tree.
- `dwarves` provides `pahole`, `binutils` provides `strings`; both are used by the verification scripts.

**Phone**

- Motorola razr fold `blanc_g`, build **`W3WBS36.36-123-2-1`**, **unlocked bootloader** (unlocking wipes the phone).
- Root with [APatch](https://github.com/bmax121/APatch) (needed to read stock files and to run Droidspaces).
- A USB cable, and `adb` + `fastboot` ([platform-tools](https://developer.android.com/tools/releases/platform-tools))
  on the computer the phone is connected to. That can be a different computer than the build machine.
- The [Droidspaces app](https://github.com/ravindu644/Droidspaces-OSS/releases).

## 3. Overview of the steps

| Part | What | Where | Time |
|---|---|---|---|
| A | Check the phone build, back up `boot`, copy stock modules / config / BTF | phone + computer | 10 min |
| B | Install tools, clone this repo, fetch Motorola's sources | build machine | about 1 h (download) |
| C | Pristine build and CRC reference, Droidspaces build, verification | build machine | 1 to several hours |
| D | `fastboot boot` test, patch with APatch, root check | phone + computer | 20 min |
| E | Install Droidspaces, run `droidspaces check` | phone | 10 min |
| F | Flash permanently (needed for Droidspaces), or roll back | phone + computer | 5 min |

## 4. Part A: prepare the phone and collect the stock files

Do this on the **stock** kernel, before you try anything from this repo. Connect the phone with USB debugging on.

**A1. Make sure the phone is the right build.**

```bash
adb devices                                         # the phone must be listed as "device"
adb shell uname -r                                  # expected: 6.12.38-android16-5-gc11e7c3c844a-ab16026945-4k
adb shell getprop | grep -F W3WBS36.36-123-2-1      # must print at least one line
```

If nothing prints, compare *Settings → About phone → Build number* with `W3WBS36.36-123-2-1`. If the kernel string or the
build differs, stop: this repository is not for your build.

**A2. Back up your current `boot` partition.** This is your rollback. It is the image that boots right now (with
APatch, if you already use it).

```bash
S=$(adb shell getprop ro.boot.slot_suffix | tr -d '\r'); echo "active slot suffix: $S"      # _a or _b
adb shell "su -c 'dd if=/dev/block/by-name/boot$S of=/sdcard/Download/boot${S}_backup.img bs=4M'"
adb pull /sdcard/Download/boot${S}_backup.img ~/boot${S}_backup.img && sha256sum ~/boot${S}_backup.img
```

Keep that file (for example `~/boot_a_backup.img`) somewhere safe.

**A3. Copy the stock files that the checks compare against.** They stay on the build machine, next to the repo, in a
`stock/` directory that git ignores. Clone the repo first (see B3), then run this inside it. If the phone is connected to
another computer, run the `adb` lines there and copy the `stock/` directory over.

```bash
cd ~/razr-fold-droidspaces-kernel
mkdir -p stock
adb exec-out 'su -c "cat /proc/config.gz"'           > stock/config.gz
adb exec-out 'su -c "cat /sys/kernel/btf/vmlinux"'   > stock/btf-vmlinux.bin
adb shell 'su -c "rm -rf /sdcard/stock; mkdir -p /sdcard/stock; cp -r /vendor_dlkm/lib/modules /sdcard/stock/vendor_dlkm_modules; cp -r /system_dlkm/lib/modules /sdcard/stock/system_dlkm_modules"'
adb pull /sdcard/stock/vendor_dlkm_modules stock/
adb pull /sdcard/stock/system_dlkm_modules stock/
adb shell 'rm -rf /sdcard/stock'
```

Check what you got:

```bash
find stock -name '*.ko' | wc -l                      # 431
zcat stock/config.gz | grep -c '^CONFIG_'            # several thousand lines
ls -l stock/btf-vmlinux.bin                          # a few MB, not 0
```

## 5. Part B: set up the build machine and fetch the sources

**B1. Install the tools.**

```bash
sudo apt install -y git python3 patch curl dwarves binutils
mkdir -p ~/bin
curl -fsSL https://storage.googleapis.com/git-repo-downloads/repo -o ~/bin/repo && chmod +x ~/bin/repo
export PATH="$HOME/bin:$PATH"                        # add this line to ~/.bashrc too
git config --global user.name  "Your Name"           # repo init asks for an identity
git config --global user.email "you@example.com"
```

**B2. Check the network.** Both must answer:

```bash
git ls-remote https://github.com/MotorolaMobilityLLC/kernel-common.git refs/tags/MMI-W3WBS36.36-123-2-1
git ls-remote https://android.googlesource.com/kernel/manifest refs/heads/common-android16-6.12
```

**B3. Clone this repository.**

```bash
git clone https://github.com/sikkatu/razr-fold-droidspaces-kernel.git ~/razr-fold-droidspaces-kernel
cd ~/razr-fold-droidspaces-kernel
```

(Now go back to A3 if you have not collected the `stock/` files yet.)

**B4. Verify that every pinned revision still exists.**

```bash
scripts/verify-tags.sh
git diff --stat TAGS.lock
```

No `MISSING` lines, and `git diff` prints nothing: you are going to build exactly the commits the author built.

**B5. Fetch the sources** (about 60 GB, resumable; if it stops, run the same command again).

```bash
scripts/bootstrap.sh ~/kp-canoe
```

It runs `repo init` on the AOSP GKI manifest (`common-android16-6.12`), adds Motorola's overlay from
`manifests/moto-canoe-W3WBS36.36-123-2-1.xml` and runs `repo sync`. It also sets a few global git options (low-speed
abort, bigger post buffer) so that stalled downloads are retried instead of hanging. The end of its output lists
`OK common/Makefile`, `OK soc-repo/build.config.msm.canoe`, `OK build/kernel/kleaf`, `OK prebuilts/clang`. Check the
kernel source is the one Motorola published:

```bash
git -C ~/kp-canoe/kernel_platform/common rev-parse HEAD      # 49d57031b25ce1587c0bc107ab5afd6a35b9f834
```

## 6. Part C: build and verify

All commands run in the repo directory (`cd ~/razr-fold-droidspaces-kernel`). The build output always lands in
`~/kp-canoe/kernel_platform/out/msm-kernel-canoe-perf/dist`, and the next build overwrites it, which is why the results
are copied away after each build.

**C1. Pristine build: the CRC reference.** No Droidspaces change at all. It proves that the toolchain and the tree
reproduce the phone's kernel ABI.

```bash
DROIDSPACES=0 scripts/build.sh perf ~/kp-canoe
mkdir -p ~/pristine-perf && rm -rf ~/pristine-perf/dist
cp -a ~/kp-canoe/kernel_platform/out/msm-kernel-canoe-perf/dist ~/pristine-perf/dist
scripts/run-logged.sh phase3-crc scripts/phase3-crc.sh
```

Expected line in the output: `modules checked: 431   fully matching: 431   with mismatches: 0   unreadable: 0`.
If the number of mismatches is not 0, **stop**: your tree is not the one Motorola shipped, and nothing built from it
is safe to boot. (Attach `logs/phase3-crc.txt` to an issue.)

**C2. Droidspaces build and the full verification.** One script builds, saves the result to `~/ds3-perf`, and runs all
checks against the stock files and the pristine reference:

```bash
scripts/phase11-build-check.sh ~/kp-canoe ~/ds3-perf
```

It needs `~/pristine-perf/symvers/all.symvers` (made by C1), the `stock/` directory, and a few GB of free disk. A rebuild
takes about 12 minutes on a 24-core machine; a clean first build takes longer. If you only want the kernel and accept
the risk of skipping the checks, `scripts/build.sh perf ~/kp-canoe` is the build alone.

**C3. Read the summary** printed at the end (details are in `logs/phase11-*.txt`). Expected:

```
modules checked: 431   fully matching: 431   with mismatches: 0   unreadable: 0
--- vs Droidspaces build: same CRC 231, DIFFERENT CRC 0, name NOT in Module.symvers 0
common Rust names with a different CRC: 0   common C names with a different CRC: 0
truly vanished (no shifted twin): 0   truly new: 0
!! task_struct layout differs (see diff above). Members after the first difference moved.
differing lines: 41   (stock-only '<': 16, built-only '>': 25)
ALL OPTIONS PRESENT
```

Two lines need an explanation:

- `task_struct layout differs`: this message is printed whenever the diff is not empty. The expected diff (top of
  `logs/phase11-abi.txt`) contains only **added** lines: `sysvsem` (offset 164) and `sysvshm` (offset 172), which sit
  inside the existing alignment hole. No existing member moves. Any *other* line in that diff, or a line starting with
  `<`, means the layout really changed: do not flash. (The text "members after the first difference moved" is the
  script's generic wording and does not apply to an addition inside a hole.)
- `differing lines: 41` is the config difference against the stock `config.gz`. It should contain the Droidspaces
  options, plus `CONFIG_TRIM_UNUSED_KSYMS` off and `CONFIG_MODULE_SIG_PROTECT*` off (from the `--notrim` build) and the
  debug-info compression switch. Anything else is worth a look.

**C4. Your boot image** is `~/ds3-perf/dist/boot.img` (96 MiB, boot header v4, kernel only, no ramdisk: the same format
as the stock one). Note its checksum:

```bash
sha256sum ~/ds3-perf/dist/boot.img
```

## 7. Part D: test on the phone and get root

`fastboot boot` loads an image **once, without writing anything**. If the phone hangs, hold the power button until it
restarts: it comes back on the `boot` partition you already have. Run these on the computer the phone is connected to
(copy `boot.img` there first if that is another machine; below, `B` is its path).

**D1. Boot the unpatched image once.** (Root is not available in this test.)

```bash
B=~/ds3-perf/dist/boot.img
adb shell 'cut -d" " -f1 /proc/modules | sort' > /tmp/mods_before.txt
adb reboot bootloader
for i in $(seq 30); do fastboot devices | grep -q fastboot && break; sleep 1; done
if fastboot boot "$B"; then
  for i in $(seq 90); do [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = 1 ] && break; sleep 3; done
  adb shell 'uname -r; getprop sys.boot_completed; echo ns: $(ls /proc/self/ns); ls -d /proc/sysvipc'
  adb shell 'cut -d" " -f1 /proc/modules | sort' > /tmp/mods_after.txt
  echo "modules before/after: $(wc -l < /tmp/mods_before.txt) / $(wc -l < /tmp/mods_after.txt)"
  diff /tmp/mods_before.txt /tmp/mods_after.txt && echo "module sets are identical"
else
  echo "fastboot boot failed; bring the phone back with: fastboot reboot"
fi
```

Expected:

- `uname -r` prints `6.12.38-android16-5-maybe-dirty-4k`. If it prints the stock `…-gc11e7c3c844a-…`, the phone did not
  take the image and booted the old kernel.
- `sys.boot_completed` is `1`; the namespace list contains `user`, `pid`, `ipc`; `/proc/sysvipc` exists.
- The module sets are identical (535 and 535 on the author's phone).

**D2. Patch the image with APatch** (you need root on this kernel for Droidspaces).

```bash
adb push ~/ds3-perf/dist/boot.img /sdcard/Download/boot_ds.img
```

On the phone: open the APatch manager, tap **Install** (patch icon), choose `boot_ds.img`, enter your SuperKey (the same
one you already use; the manager shows "not installed" while the phone runs this unpatched kernel, that is normal) and
wait for "success". Then pull the result and boot it once:

```bash
F=$(adb shell 'ls -t /sdcard/Download/apatch_patched_*.img | head -1' | tr -d '\r'); echo "$F"
adb pull "$F" ~/boot_ds_apatch.img
adb reboot bootloader; for i in $(seq 30); do fastboot devices | grep -q fastboot && break; sleep 1; done
fastboot boot ~/boot_ds_apatch.img
```

**D3. Check root on the new kernel** when Android is up:

```bash
adb wait-for-device; adb shell 'su -c "id; uname -r; grep -cE . /proc/modules"'
```

Expected: `uid=0`, `6.12.38-android16-5-maybe-dirty-4k`, and `535` modules. The APatch manager shows "working".

Note: **any reboot returns the phone to the kernel installed on the `boot` partition**. While you only use `fastboot boot`,
repeat D2's last two lines after every reboot, or make it permanent in Part F.

## 8. Part E: install and check Droidspaces

**E1. Install the app.** Download the APK from the
[Droidspaces releases](https://github.com/ravindu644/Droidspaces-OSS/releases), install it, grant root, and let it
install its backend (it goes to `/data/local/Droidspaces`). The app then asks for a **reboot, and the reboot is
required**: without it containers exit right after start (section 12). A reboot drops the temporary `fastboot boot` kernel
from D2, so do Part F first, then reboot, then continue with E2.

**E2. Check the kernel features.** Termux does not have `droidspaces` on its PATH, so use the full path:

```bash
adb shell 'su -c "/data/local/Droidspaces/bin/droidspaces check"'
```

Expected: every MUST HAVE and RECOMMENDED item found. Two optional items are reported missing on purpose:
**Macvlan** and **Process limit** (`CONFIG_CGROUP_PIDS`). Droidspaces documents `CGROUP_PIDS`, `CFS_BANDWIDTH` and
`CGROUP_DEVICE` as kABI-breaking on GKI, and this project keeps the stock modules loadable instead.

**E3. Create and start a container** in the app (for example Debian 13 from the app's list), then connect from Termux:

```bash
su -c "/data/local/Droidspaces/bin/droidspaces --name='debian' enter"
```

**E4. Checks to run inside the container** once it starts:

```bash
uname -r                               # the kernel from this repo
systemctl is-system-running            # running (or degraded)
ipcmk -M 4096; ipcmk -S 1; ipcs -m -s  # SysV IPC works, which Droidspaces requires
```

After that Docker installs as on any Debian.

## 9. Part F: make it permanent, and roll back

Do this only after Part D passed and you hold the backup from A2. The author did exactly this (the APatch-patched image
flashed to the active slot, then a reboot) and the phone runs it with Droidspaces working. **It is also a prerequisite for
Droidspaces**: do it before the first container start.

**F1. Flash the patched image to the active slot only.**

```bash
adb reboot bootloader
fastboot getvar current-slot                          # prints: current-slot: a   (or b)
fastboot flash boot_a ~/boot_ds_apatch.img            # use the slot printed above
fastboot reboot
```

Flash **only** `boot`. Do not touch `vbmeta`, `vendor_boot`, `dtbo`, `init_boot` or `vendor_dlkm`: the CRC match is
what makes this safe, and the other partitions are the phone's own.

**F2. Roll back** (also the recovery if the phone does not boot):

```bash
# from the bootloader (power + volume down on Motorola, or: adb reboot bootloader)
fastboot flash boot_a ~/boot_a_backup.img             # the file from A2, same slot
fastboot reboot
```

After an OTA update the phone replaces its kernel and modules. This repository then no longer matches: do not
flash it over a different build.

## 10. Build options

Environment variables for `scripts/build.sh` (default in bold):

| Variable | Values | Meaning |
|---|---|---|
| `DROIDSPACES` | **1**, 0 | `0` builds the pristine kernel (the CRC reference). |
| `DS_KABI` | **ds**, reloc, use | Which `task_struct` patch from `patches/droidspaces/`. `ds` is Droidspaces' own patch for GKI 6.12+. `reloc` and `use` are older variants. |
| `RUST_COMPAT` | **1**, 0 | Run `scripts/rust-compat.py`. `0` skips it, for comparison only: `rust_binder.ko` will then fail to load. |
| `PRODUCT` | **blanc_g** | Moto product passed to `build_kernel_product.sh`. |
| `FORCE_LOAD_MODULES` | **0**, 1 | **Dangerous.** Bypasses the module CRC check. Never needed here. |

Arguments: `scripts/build.sh [variant=perf] [workdir=~/kp-canoe]`. `perf` is the variant that matches the phone.

## 11. What the verification scripts check

| Script | Checks |
|---|---|
| `verify-tags.sh` | every revision in the manifest resolves on GitHub; writes `TAGS.lock` |
| `check-config.sh <Image>` | every option of `configs/required-options.txt` is `=y` in the config embedded in the real kernel image (Kconfig silently drops options with unmet dependencies) |
| `check-modules.py`, `phase3-crc.sh` | symbol CRCs imported by every stock `.ko` (both the legacy `__versions` table and the extended `__version_ext_*` table that carries long Rust names) against the built kernel |
| `rust-diag.py` | Rust symbol names and CRCs, pristine vs Droidspaces build, and every symbol the stock `rust_binder.ko` imports |
| `check-abi.sh`, `phase3b.sh` | `task_struct` layout of the stock kernel (BTF from the phone) vs the build, and the config diff against the phone's `config.gz` |
| `phase10-recheck.sh`, `phase11-build-check.sh` | the above re-run end to end; phase 11 also rebuilds |
| `run-logged.sh <name> <cmd...>` | runs a command and keeps its output in `logs/<name>.txt` |

The `logs/` directory is the evidence trail, one file per phase: 1 tags and sources, 2 pristine build, 3 CRC against the
stock modules, 4 first Droidspaces build (with `CGROUP_DEVICE`: 394 of 431 mismatches), 5 to 6 symbol and struct
analysis, 7 build without `CGROUP_DEVICE` (1 mismatch left), 8 ABI and binder facts, 9 boot image headers, 10 extended
modversions and the `rust_binder.ko` diagnosis, 11 the final build with `rust-compat.py` (0 mismatches).

## 12. If the container exits right after start

**Symptom.** In the Droidspaces app a container reports "started with PID …", and a few milliseconds later it is gone.
`droidspaces enter` says it is not running. `Logs/<name>/log` ends with:

```
Booting 'debian' (init: /sbin/init)...
[SEC] Bounding set hardened (dropped 10 caps).
Container 'debian' is running in background.
[monitor] Detected container SHUTDOWN (exit: 1)        <- about 14 ms later
```

and `Logs/<name>/console` stays empty.

**Fix.** Install the kernel permanently (Part F) and **reboot the phone** after the Droidspaces backend is installed, as the
app asks. On the author's phone the containers exited exactly like this while the kernel was only loaded with
`fastboot boot` and the app's reboot request had been declined. After the permanent flash and a normal reboot, a Debian 13
container and its terminal worked. The exact reason was not isolated, so treat the reboot as required.

**Ruled out while it was failing** (useful if you see the same symptom after rebooting): the rootfs image was intact
(`/sbin/init` → `systemd`, the dynamic loader and libraries present, the ext4 image mounted cleanly), the kernel log had no
panic or OOM, and `droidspaces check` passed. In the Droidspaces source a failed `execve` of init is always logged, and
nothing was, so init had been executed and then ended within milliseconds. Note that Droidspaces (`src/monitor/monitor.c`)
reports "exit: 1" both for a real exit code 1 and for init being killed by any signal other than SIGHUP. If the problem
persists after a reboot, open an issue and attach `/data/local/Droidspaces/Logs/<name>/log`.

## 13. Troubleshooting

| Problem | What to do |
|---|---|
| `repo sync` stalls or fails | Run `scripts/bootstrap.sh` again; it is resumable and retries with fewer jobs. |
| `rust-compat failed, not building` | The script found no anchor in the tree and changed nothing; it prints the lines it looked at. Your tree differs from the one in `TAGS.lock`: re-run B4 and B5. |
| `only … MB free` from `phase11-build-check.sh` | Delete an old `~/*-perf` directory. |
| `missing ~/pristine-perf/symvers/all.symvers` | Run C1 first. |
| `no stock/*_dlkm_modules` | Do A3 inside the repo directory. |
| `phase3-crc` shows mismatches on the pristine build | Stop, see C1. |
| `fastboot devices` prints nothing | The phone is not in the bootloader, or the USB rule is missing; try `sudo fastboot devices`. |
| `fastboot boot` reports an error | Send the exact text in an issue. The phone is unchanged; `fastboot reboot`. |
| Phone ignores the image (`uname -r` is the stock one) | The bootloader did not accept it. Check the image is the 96 MiB `boot.img`, not `Image` or `boot-gz.img`. |
| APatch manager shows "not installed" after D1 | Normal on the unpatched test kernel. Do D2. |
| Bootloop after a permanent flash | F2: flash the backup from A2. |
| `droidspaces: inaccessible or not found` in Termux | Use `/data/local/Droidspaces/bin/droidspaces`. |
| Container exits at once | See [section 12](#12-if-the-container-exits-right-after-start). |

## 14. Repository layout

| Path | Contents |
|---|---|
| `scripts/` | build, tag verification, CRC / ABI / config checks (see section 11) |
| `configs/droidspaces.fragment` | the kernel options added to the base config |
| `configs/required-options.txt` | options that must be `=y` in the final kernel |
| `configs/qcom-dtc-BUILD.bazel` | replacement Bazel file for the Qualcomm `dtc` repository (Moto's `BUILD.dtc` is stale) |
| `patches/droidspaces/` | the `task_struct` kABI patch (`droidspaces-upstream-6.12-sysvipc.patch` is the default) |
| `manifests/` | the Motorola overlay for `repo` (`moto-canoe-W3WBS36.36-123-2-1.xml`) |
| `TAGS.lock` | the exact commit of every source repository |
| `logs/` | output of every phase |
| `docs/` | notes on the source tree, and the images used by the READMEs |
| `stock/` | **not in git**: your phone's stock modules, config and BTF (Part A) |

## 15. Open points

- `kernel_platform-build-kernel` has no tag for this build and stays at `MMI-W3WB36.36-48-5`.
- The stock `vendor_dlkm` has about 148 modules that `canoe_perf_dist` does not build, so this project neither rebuilds
  nor flashes `vendor_dlkm` / `system_dlkm`. For about 16 of them Motorola's GitHub has source repositories but no tag for
  this build (mm-drivers, mmrm-driver, video-driver, datarmnet, datarmnet-ext).
- The manifest does not yet include `vendor-qcom-opensource-data-kernel`, which Motorola did tag for this build.
- 890 imports of the stock modules point at symbols exported by other stock modules, not by the kernel, so their CRCs cannot
  be compared statically. The boot test (same 535 modules as stock) covers them.
- Docker resource limits (`--memory`, `--cpus`) do not work inside the container because cgroup controllers are not delegated to it. Plain containers and networking work.

## 16. Credits

- Motorola Mobility for publishing the kernel source for this build (kernel-msm issue #906).
- [zorrobyte/razr-fold-2026-kernel-build](https://github.com/zorrobyte/razr-fold-2026-kernel-build), from which the build
  helpers derive.
- [ravindu644/Droidspaces-OSS](https://github.com/ravindu644/Droidspaces-OSS) for the runtime, the kernel configuration
  guide and the GKI 6.12 kABI patch.
- Google's AOSP / Android Common Kernel and Kleaf build system.
