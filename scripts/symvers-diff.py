#!/usr/bin/env python3
"""Compare two symvers files (0xCRC<TAB>symbol<TAB>module<TAB>export-type) by symbol.
usage: symvers-diff.py REFERENCE NEW
Prints how many symbols have a different CRC and the first 40 of them."""
import sys

def load(path):
    d = {}
    with open(path) as f:
        for line in f:
            p = line.rstrip("\n").split("\t")
            if len(p) >= 2 and p[0].startswith("0x"):
                d[p[1]] = p[0]
    return d

ref, new = load(sys.argv[1]), load(sys.argv[2])
common = sorted(set(ref) & set(new))
diff = [s for s in common if ref[s] != new[s]]
print("symbols in reference: %d, in new: %d, in both: %d" % (len(ref), len(new), len(common)))
print("only in reference: %d, only in new: %d" % (len(set(ref) - set(new)), len(set(new) - set(ref))))
print("CRC differs: %d of %d" % (len(diff), len(common)))
for s in diff[:40]:
    print("  %-44s %s -> %s" % (s, ref[s], new[s]))
if len(diff) > 40:
    print("  ... %d more" % (len(diff) - 40))
