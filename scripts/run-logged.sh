#!/usr/bin/env bash
# Run a command, keep a copy of the output in logs/<name>.txt (small enough to push to GitHub).
#   scripts/run-logged.sh phase3-check-modules  python3 scripts/check-modules.py Module.symvers stock/vendor_dlkm_modules
# Long output is cut to its first 300 and last 300 lines in the log; the full output still goes to the terminal.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
name="${1:?log name}"; shift
mkdir -p "$HERE/logs"; full="$(mktemp)"
{ echo "# $(date -u +%FT%TZ)  cwd=$PWD"; echo "# \$ $*"; } > "$full"
"$@" 2>&1 | tee -a "$full"; rc=${PIPESTATUS[0]}
echo "# exit code: $rc" | tee -a "$full"
n=$(wc -l < "$full")
if [ "$n" -gt 600 ]; then { head -300 "$full"; echo "... [$((n-600)) lines cut] ..."; tail -300 "$full"; } > "$HERE/logs/$name.txt"
else cp "$full" "$HERE/logs/$name.txt"; fi
rm -f "$full"; echo ">> log: logs/$name.txt (exit $rc)"; exit "$rc"
