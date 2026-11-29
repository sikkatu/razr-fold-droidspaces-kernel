#!/usr/bin/env bash
# Verify that every option in configs/required-options.txt is really =y in the built kernel config.
# Usage: scripts/check-config.sh [path/to/.config]   (default: search the build output)
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
CFG="${1:-$(find "${KP:-$HOME/kp-canoe/kernel_platform}/out" -name .config -path '*kernel_aarch64*' 2>/dev/null | head -1)}"
[ -f "$CFG" ] || { echo "no .config found; pass the path"; exit 2; }
echo ">> $CFG"; fail=0
while read -r o; do
  [ -z "$o" ] && continue
  if grep -qx "CONFIG_$o=y" "$CFG"; then echo "  OK    $o"; else echo "  FAIL  $o  ($(grep "CONFIG_$o[= ]" "$CFG" || echo absent))"; fail=1; fi
done < "$HERE/configs/required-options.txt"
[ $fail = 0 ] && echo "ALL OPTIONS PRESENT" || { echo "SOME OPTIONS MISSING - do not flash"; exit 1; }
