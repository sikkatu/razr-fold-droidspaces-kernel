#!/usr/bin/env bash
# Phase 11: rebuild the Droidspaces kernel WITH scripts/rust-compat.py (SYSVIPC hidden from bindgen,
# rust_helper_from_kuid also with USER_NS=y), keep the result in ~/ds3-perf and verify it against the
# stock modules. About 12 minutes. Everything is logged to logs/phase11-*.txt (push them afterwards).
#
#   scripts/phase11-build-check.sh [WORKDIR=~/kp-canoe] [OUT=~/ds3-perf]
#
# Needs: ~/pristine-perf/symvers/all.symvers (reference, phase 3) and stock/ in this repo.
# Expected: 431 of 431 modules matching, rust_binder.ko without mismatches, 0 truly new/vanished
# Rust names, task_struct layout identical, all required options present.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
W="${1:-$HOME/kp-canoe}"
OUT="${2:-$HOME/ds3-perf}"
REF="$HOME/pristine-perf/symvers/all.symvers"
DIST="$W/kernel_platform/out/msm-kernel-canoe-perf/dist"
cd "$HERE" || exit 2

[ -f "$REF" ] || { echo "missing $REF (output of phase 3)"; exit 2; }
[ -d stock/system_dlkm_modules ] && [ -d stock/vendor_dlkm_modules ] || { echo "no stock/*_dlkm_modules in $HERE"; exit 2; }
[ -d "$W/kernel_platform/common/rust" ] || { echo "no $W/kernel_platform/common/rust (wrong WORKDIR?)"; exit 2; }

# the copy of dist needs about as much space as the previous one (~/ds2-perf); check before the long build
need=$(du -sm "$HOME/ds2-perf/dist" 2>/dev/null | cut -f1); need=$(( ${need:-3000} + 2000 ))
free=$(df -Pm "$HOME" | awk 'NR==2{print $4}')
[ "${free:-0}" -ge "$need" ] || { echo "only ${free} MB free in $HOME, about ${need} MB needed (delete an old ~/*-perf directory)"; exit 2; }

# 1. build (rust-compat runs at the start of build.sh and stops before bazel if its anchors do not match)
scripts/run-logged.sh phase11-build bash scripts/build.sh perf "$W"
rc=$?
if [ "$rc" -ne 0 ] || [ ! -f "$DIST/Image" ]; then
  echo "!! build failed (exit $rc). Look at logs/phase11-build.txt, then push the log anyway."
  exit 1
fi

# 2. keep the result
rm -rf "$OUT"; mkdir -p "$OUT" && cp -a "$DIST" "$OUT/dist" || { echo "!! cannot copy $DIST to $OUT"; exit 1; }

# 3. verify against the stock modules
PRISTINE="$OUT" scripts/run-logged.sh phase11-crc scripts/phase3-crc.sh
scripts/run-logged.sh phase11-rust python3 -I scripts/rust-diag.py "$REF" "$OUT/symvers/all.symvers" \
  stock/system_dlkm_modules stock/vendor_dlkm_modules
scripts/run-logged.sh phase11-abi scripts/phase3b.sh "$OUT/dist"
scripts/run-logged.sh phase11-config scripts/check-config.sh "$OUT/dist/Image"

echo
echo "================ SUMMARY (details in logs/phase11-*.txt)"
grep -h -m1 '^modules checked' logs/phase11-crc.txt
grep -h -E 'vs Droidspaces build|truly vanished|common Rust names with a different CRC' logs/phase11-rust.txt
grep -h -E 'task_struct layout|differing lines' logs/phase11-abi.txt
grep -h -E 'ALL OPTIONS PRESENT|SOME OPTIONS MISSING' logs/phase11-config.txt
echo
echo "Done. Push logs/ and scripts/ now."
