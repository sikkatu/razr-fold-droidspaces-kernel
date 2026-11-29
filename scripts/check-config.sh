#!/usr/bin/env bash
# Verify that every option in configs/required-options.txt is =y in the kernel that was REALLY built.
# Usage: scripts/check-config.sh <Image | .config>     e.g. scripts/check-config.sh $KP/out/msm-kernel-canoe-perf/dist/Image
# For an Image the config embedded in it (CONFIG_IKCONFIG) is used: that is what the phone will report.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
KP="${KP:-$HOME/kp-canoe/kernel_platform}"
IN="${1:?path to Image or .config}"; T="$(mktemp)"
if head -c 4096 "$IN" | grep -q '^CONFIG_'; then cp "$IN" "$T"; else
  X="$KP/common/scripts/extract-ikconfig"; [ -f "$X" ] || X="$(find "$KP" -maxdepth 3 -name extract-ikconfig | head -1)"
  "$X" "$IN" > "$T" 2>/dev/null || { echo "cannot extract config from $IN"; exit 2; }
fi
echo ">> $IN  ($(grep -c '^CONFIG_' "$T") options set)"; fail=0
while read -r o; do
  [ -z "$o" ] && continue
  if grep -qx "CONFIG_$o=y" "$T"; then echo "  OK    $o"; else echo "  FAIL  $o  ($(grep "CONFIG_$o[= ]" "$T" || echo absent))"; fail=1; fi
done < "$HERE/configs/required-options.txt"
rm -f "$T"; [ $fail = 0 ] && echo "ALL OPTIONS PRESENT" || { echo "SOME OPTIONS MISSING - do not flash"; exit 1; }
