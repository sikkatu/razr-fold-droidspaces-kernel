#!/usr/bin/env bash
# Check that every revision in the manifest still resolves on GitHub and print the commit it points to.
# Run before building; commit the output (TAGS.lock) so anyone can see exactly what was built.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
M="${1:-$HERE/manifests/moto-canoe-W3WBS36.36-123-2-1.xml}"
python3 -I - "$M" <<'PY' | tee "$HERE/TAGS.lock"
import sys, subprocess, xml.etree.ElementTree as ET
r = ET.parse(sys.argv[1]).getroot()
base = [x for x in r.findall('remote')][0].get('fetch')
bad = 0
for p in r.findall('project'):
    url = f"{base}/{p.get('name')}"
    ref = p.get('revision')
    out = subprocess.run(['git','ls-remote',url,ref,ref+'^{}'],capture_output=True,text=True).stdout.split('\n')
    lines = [l.split() for l in out if l.strip()]
    sha = (lines[-1][0] if lines else None)   # peeled commit if annotated
    if not sha: bad += 1
    print(f"{sha or 'MISSING':40}  {p.get('name'):55} {ref}")
sys.exit(1 if bad else 0)
PY
