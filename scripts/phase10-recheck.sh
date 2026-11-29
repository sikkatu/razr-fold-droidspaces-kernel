#!/usr/bin/env bash
# Phase 10: re-run the CRC checks with the corrected scripts/check-modules.py (it now also reads the
# __version_ext_* tables, where long Rust symbol names live), then explain the rust_binder.ko mismatch.
# No rebuild. Needs ~/pristine-perf/dist and ~/ds2-perf/dist (both exist from phases 3 and 7).
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$HERE" || exit 2
for p in pristine-perf ds2-perf; do
  [ -d "$HOME/$p/dist" ] || { echo "missing $HOME/$p/dist"; exit 2; }
done
PRISTINE="$HOME/pristine-perf" scripts/run-logged.sh phase10-crc-pristine scripts/phase3-crc.sh
PRISTINE="$HOME/ds2-perf"      scripts/run-logged.sh phase10-crc-ds       scripts/phase3-crc.sh
scripts/run-logged.sh phase10-rust python3 -I scripts/rust-diag.py \
  "$HOME/pristine-perf/symvers/all.symvers" "$HOME/ds2-perf/symvers/all.symvers" \
  stock/system_dlkm_modules stock/vendor_dlkm_modules
echo
echo "Done. Now push the logs (logs/phase10-*.txt)."
