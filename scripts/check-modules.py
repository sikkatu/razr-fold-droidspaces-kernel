#!/usr/bin/env python3
"""Compare symbol CRCs that stock kernel modules (.ko) were built against with the CRCs of a built kernel.

  scripts/check-modules.py <Module.symvers> <dir-with-stock-.ko> [more dirs...]

A module loads only if, for every symbol it imports from the kernel, the CRC in its __versions section
equals the CRC exported by the running kernel. Any mismatch means "disagrees about version of symbol".
Symbols not found in Module.symvers are exported by other modules (reported separately, informational).
Exit code 0 = no mismatch, 1 = mismatches, 2 = usage / read error.
"""
import os, struct, sys
from collections import defaultdict

def read_symvers(path):
    crcs = {}
    with open(path, encoding="utf-8", errors="replace") as f:
        for line in f:
            p = line.rstrip("\n").split("\t")
            if len(p) >= 2 and p[0].startswith("0x"):
                crcs[p[1]] = int(p[0], 16)
    return crcs

def module_versions(path):
    """Return {symbol: crc} from the ELF64 little-endian '__versions' section (64-byte entries)."""
    with open(path, "rb") as f:
        d = f.read()
    if d[:4] != b"\x7fELF" or d[4] != 2 or d[5] != 1:
        raise ValueError("not ELF64 little-endian")
    shoff, = struct.unpack_from("<Q", d, 0x28)
    shentsize, shnum, shstrndx = struct.unpack_from("<HHH", d, 0x3A)
    def sh(i):
        o = shoff + i * shentsize
        name, typ, flags, addr, off, size = struct.unpack_from("<IIQQQQ", d, o)
        return name, off, size
    _, stroff, _ = sh(shstrndx)
    out = {}
    for i in range(shnum):
        n, off, size = sh(i)
        e = d.index(b"\0", stroff + n)
        if d[stroff + n:e] == b"__versions":
            if size % 64:
                raise ValueError(f"__versions size {size} is not a multiple of 64 (different entry format?)")
            for k in range(0, size - size % 64, 64):
                crc, = struct.unpack_from("<Q", d, off + k)
                name = d[off + k + 8: off + k + 64].split(b"\0", 1)[0].decode()
                if name:
                    out[name] = crc & 0xFFFFFFFF
    return out

def main():
    if len(sys.argv) < 3:
        print(__doc__); return 2
    ref = read_symvers(sys.argv[1])
    if not ref:
        print("Module.symvers is empty or unreadable"); return 2
    files = []
    for root in sys.argv[2:]:
        for dp, _, fn in os.walk(root):
            files += [os.path.join(dp, x) for x in fn if x.endswith(".ko")]
    files.sort()
    bad = defaultdict(list)      # module -> [(symbol, stock_crc, built_crc)]
    sym_bad = defaultdict(set)   # symbol -> modules
    other = set(); ok = 0; errors = []
    for p in files:
        try:
            v = module_versions(p)
        except Exception as e:
            errors.append((p, str(e))); continue
        m = os.path.basename(p); mism = False
        for s, c in v.items():
            if s not in ref:
                other.add(s); continue
            if ref[s] != c:
                bad[m].append((s, c, ref[s])); sym_bad[s].add(m); mism = True
        ok += (not mism)
    print(f"modules checked: {len(files)}   fully matching: {ok}   with mismatches: {len(bad)}   unreadable: {len(errors)}")
    print(f"symbols not in Module.symvers (exported by other modules, not checked): {len(other)}")
    if sym_bad:
        print("\nMismatching kernel symbols (stock CRC != built CRC), by number of affected modules:")
        for s, ms in sorted(sym_bad.items(), key=lambda x: -len(x[1])):
            print(f"  {s:40} {len(ms):4} modules   e.g. {sorted(ms)[:3]}")
    for m, l in sorted(bad.items())[:20]:
        print(f"\n{m}: {len(l)} mismatches")
        for s, c, b in l[:5]:
            print(f"    {s}: stock 0x{c:08x} built 0x{b:08x}")
    for p, e in errors[:10]:
        print(f"unreadable: {p}: {e}")
    return 1 if bad else (2 if errors and not ok else 0)

if __name__ == "__main__":
    sys.exit(main())
