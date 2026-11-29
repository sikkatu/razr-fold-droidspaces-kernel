#!/usr/bin/env bash
# Phase 3b: (1) task_struct layout, stock BTF vs a built vmlinux; (2) kernel config embedded in a built Image vs stock /proc/config.gz.
# Usage: scripts/run-logged.sh phase3b scripts/phase3b.sh [DIST_DIR]      (default DIST_DIR=~/pristine-perf/dist)
# The same script is used after the Droidspaces build: expected result there = layout IDENTICAL, config differs ONLY by the added options.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
D="${1:-$HOME/pristine-perf/dist}"
KP="${KP:-$HOME/kp-canoe/kernel_platform}"
W="$(mktemp -d)"
norm() { grep -E '^(CONFIG_|# CONFIG_.* is not set)' | sort; }

echo "################ 1. task_struct: stock BTF vs $D/vmlinux"
"$HERE/scripts/check-abi.sh" "$HERE/stock/btf-vmlinux.bin" "$D/vmlinux" > "$W/abi.txt" 2>&1; echo "check-abi exit: $?"
head -70 "$W/abi.txt"

echo; echo "################ 2. config: stock config.gz vs config embedded in $D/Image"
X="$KP/common/scripts/extract-ikconfig"
[ -f "$X" ] || X="$(find "$KP" -maxdepth 3 -name extract-ikconfig | head -1)"
"$X" "$D/Image" > "$W/built.raw" 2>"$W/x.err" || { echo "extract-ikconfig failed:"; cat "$W/x.err"; }
echo "embedded config lines: $(wc -l < "$W/built.raw")"
zcat "$HERE/stock/config.gz" | norm > "$W/stock.cfg"; norm < "$W/built.raw" > "$W/built.cfg"
diff "$W/stock.cfg" "$W/built.cfg" > "$W/cfg.diff"
echo "differing lines: $(grep -c '^[<>]' "$W/cfg.diff")   (stock-only '<': $(grep -c '^<' "$W/cfg.diff"), built-only '>': $(grep -c '^>' "$W/cfg.diff"))"
grep '^[<>]' "$W/cfg.diff" | head -80
rm -rf "$W"
