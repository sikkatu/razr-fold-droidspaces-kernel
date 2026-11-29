#!/usr/bin/env python3
"""Compare symbol CRCs that stock kernel modules (.ko) were built against with the CRCs of a built kernel.

  scripts/check-modules.py <Module.symvers> <dir-with-stock-.ko> [more dirs...]

A module loads only if, for every symbol it imports from the kernel, the CRC stored in the module
equals the CRC exported by the running kernel. Any mismatch means "disagrees about version of symbol".
The module stores its import CRCs in TWO places (CONFIG_BASIC_MODVERSIONS and CONFIG_EXTENDED_MODVERSIONS,
the latter is selected by CONFIG_RUST):
  __versions                        64-byte entries, only symbol names shorter than 56 characters
  __version_ext_crcs / _names       every symbol, including the long Rust names (_RNv...)
Both are read here. (Until phase 9 only __versions was read, so long names were never compared.)
Symbols not found in Module.symvers are exported by other modules (reported separately, informational),
except Rust names (_R...), which only vmlinux exports: a missing one means "Unknown symbol" at load time.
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

def module_versions(path, stats=None):
    """Return {symbol: crc} for every symbol the module imports with a CRC (both tables, see module docstring)."""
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
    secs = {}
    for i in range(shnum):
        n, off, size = sh(i)
        e = d.index(b"\0", stroff + n)
        secs[d[stroff + n:e].decode(errors="replace")] = (off, size)
    out = {}
    n_basic = n_ext = 0
    if "__versions" in secs:
        off, size = secs["__versions"]
        if size % 64:
            raise ValueError(f"__versions size {size} is not a multiple of 64 (different entry format?)")
        for k in range(0, size, 64):
            crc, = struct.unpack_from("<Q", d, off + k)
            name = d[off + k + 8: off + k + 64].split(b"\0", 1)[0].decode()
            if name:
                out[name] = crc & 0xFFFFFFFF
                n_basic += 1
    if "__version_ext_crcs" in secs and "__version_ext_names" in secs:
        coff, csize = secs["__version_ext_crcs"]
        noff, nsize = secs["__version_ext_names"]
        crcs = struct.unpack_from("<%dI" % (csize // 4), d, coff)
        names = d[noff:noff + nsize].split(b"\0")
        while names and names[-1] == b"":
            names.pop()
        if len(names) != len(crcs):
            raise ValueError(f"__version_ext_names has {len(names)} names but __version_ext_crcs has {len(crcs)} CRCs")
        for n, c in zip(names, crcs):
            out[n.decode()] = c
            n_ext += 1
    if stats is not None:
        stats["basic"], stats["ext"] = n_basic, n_ext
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
    ext_mods = ext_syms = long_cmp = 0
    for p in files:
        try:
            st = {}
            v = module_versions(p, st)
        except Exception as e:
            errors.append((p, str(e))); continue
        ext_mods += bool(st.get("ext")); ext_syms += st.get("ext", 0)
        m = os.path.basename(p); mism = False
        for s, c in v.items():
            if s not in ref:
                other.add(s); continue
            long_cmp += len(s) >= 56
            if ref[s] != c:
                bad[m].append((s, c, ref[s])); sym_bad[s].add(m); mism = True
        ok += (not mism)
    print(f"modules checked: {len(files)}   fully matching: {ok}   with mismatches: {len(bad)}   unreadable: {len(errors)}")
    print(f"modules with the extended table (__version_ext_*): {ext_mods}; symbols read from it: {ext_syms}; "
          f"long names (>=56 chars) actually compared: {long_cmp}")
    print(f"symbols not in Module.symvers (exported by other modules, not checked): {len(other)}")
    rust_missing = sorted(s for s in other if s.startswith("_R"))
    print(f"Rust names (_R...) imported but NOT exported by this kernel (would be 'Unknown symbol'): {len(rust_missing)}")
    for s in rust_missing[:10]:
        print(f"    {s[:150]}")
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
