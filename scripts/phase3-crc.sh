#!/usr/bin/env bash
# Phase 3: does the pristine build match the phone's STOCK modules?
#   1. symbol CRCs (vmlinux __crc_* symbols + per-module *_Module.symvers) vs CRCs stored in stock .ko files
#   2. byte-identical modules (same name, same sha256)
#   3. vermagic tail of one stock vs one built module
#   4. kernel .config vs stock/config.gz (if present)
# Usage: scripts/run-logged.sh phase3-crc scripts/phase3-crc.sh      (needs stock/ next to this repo)
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KP="${KP:-$HOME/kp-canoe/kernel_platform}"
PR="${PRISTINE:-$HOME/pristine-perf}"
D="$PR/dist"; S="$HERE/stock"
[ -d "$D" ] || { echo "no $D (copy out/msm-kernel-canoe-perf to $PR first)"; exit 2; }
[ -d "$S/vendor_dlkm_modules" ] || { echo "no $S/vendor_dlkm_modules"; exit 2; }

OUT="$PR/symvers"; mkdir -p "$OUT"
python3 -I "$HERE/scripts/vmlinux-symvers.py" "$D/vmlinux" > "$OUT/vmlinux.symvers"
echo "== vmlinux exported symbols with CRC: $(wc -l < "$OUT/vmlinux.symvers")"
head -3 "$OUT/vmlinux.symvers"
cat "$D"/*_Module.symvers > "$OUT/modules.symvers" 2>/dev/null
echo "== per-module symvers lines: $(wc -l < "$OUT/modules.symvers")"
cat "$OUT/vmlinux.symvers" "$OUT/modules.symvers" > "$OUT/all.symvers"

echo; echo "################ 1. CRC check (stock .ko vs pristine build)"
python3 -I "$HERE/scripts/check-modules.py" "$OUT/all.symvers" "$S/vendor_dlkm_modules" "$S/system_dlkm_modules" | head -80

echo; echo "################ 2. identical files"
same=0; diff=0; missing=0; : > "$OUT/different.txt"
for f in $(find "$S/vendor_dlkm_modules" "$S/system_dlkm_modules" -name '*.ko'); do
  b="$D/$(basename "$f")"
  if [ -f "$b" ]; then
    if [ "$(sha256sum < "$f")" = "$(sha256sum < "$b")" ]; then same=$((same+1)); else diff=$((diff+1)); basename "$f" >> "$OUT/different.txt"; fi
  else missing=$((missing+1)); fi
done
echo "same sha256: $same   different: $diff   stock modules not in built dist: $missing"
echo "first different:"; head -10 "$OUT/different.txt"

echo; echo "################ 3. vermagic"
s1="$(find "$S/vendor_dlkm_modules" -name '*.ko' | head -1)"; b1="$D/$(basename "$s1")"
for f in "$s1" "$b1"; do [ -f "$f" ] && { echo "$f"; strings -n 8 "$f" | grep -m1 '^vermagic='; }; done

echo; echo "################ 4. .config vs stock config.gz"
if [ -f "$S/config.gz" ]; then
  zcat "$S/config.gz" | grep -E '^(CONFIG_|# CONFIG_.* is not set)' | sort > "$OUT/stock.config"
  grep -E '^(CONFIG_|# CONFIG_.* is not set)' "$D/.config" | sort > "$OUT/built.config"
  diff "$OUT/stock.config" "$OUT/built.config" | grep -c '^[<>]' | sed 's/^/differing lines: /'
  diff "$OUT/stock.config" "$OUT/built.config" | head -60
else echo "(no stock/config.gz - skipped)"; fi
