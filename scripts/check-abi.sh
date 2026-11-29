#!/usr/bin/env bash
# ABI sanity check BEFORE flashing: compare task_struct member offsets of the phone's STOCK kernel
# (BTF exported by the running kernel) with the freshly built vmlinux. Any difference in members that
# precede ANDROID_VENDOR_DATA means stock vendor modules (sched_walt etc.) will read garbage -> bootloop.
#
#   adb shell 'su -c "cat /sys/kernel/btf/vmlinux"' > stock-btf.bin     # on the phone, once
#   scripts/check-abi.sh stock-btf.bin  <built vmlinux>                  # needs pahole (dwarves)
set -euo pipefail
STOCK="${1:?stock BTF file}"; BUILT="${2:?built vmlinux with DWARF/BTF}"
command -v pahole >/dev/null || { echo "pahole not installed (package: dwarves)"; exit 2; }
dump() { pahole -C task_struct "$1" 2>/dev/null | grep -E '^\s+[a-z].*;\s+/\*' | sed -E 's/\s+/ /g; s/ __attribute__\(\(__aligned__\([0-9]+\)\)\)//g' ; }
diff <(dump "$STOCK") <(dump "$BUILT") && echo "task_struct layout IDENTICAL to stock" \
  || { echo "!! task_struct layout differs (see diff above). Members after the first difference moved."; exit 1; }
