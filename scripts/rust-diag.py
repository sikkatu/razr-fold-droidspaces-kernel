#!/usr/bin/env python3
"""Offline diagnosis of the rust_binder.ko CRC mismatch (no rebuild, a few seconds).

usage: rust-diag.py PRISTINE_all.symvers NEW_all.symvers STOCK_MODULE_DIR [STOCK_MODULE_DIR ...]

1. Every symbol the STOCK rust_binder.ko imports, checked against the pristine build and against the
   Droidspaces build: same CRC / different CRC / name does not exist at all.
   (scripts/check-modules.py silently skips "name does not exist"; for a Rust module that would hide a
   second kind of load failure: 'Unknown symbol'.)
2. Rust symbol (_R...) name churn between the two builds: which names exist in only one of them.
"""
import importlib.util, os, re, sys
from collections import Counter

here = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("check_modules", os.path.join(here, "check-modules.py"))
cm = importlib.util.module_from_spec(spec)
spec.loader.exec_module(cm)

CRATE = re.compile(r"Cs[0-9a-zA-Z]*_(\d+)")
IMPL = re.compile(r"(?<=[MX])s[0-9a-zA-Z]*_")      # v0-mangling impl disambiguator: Ms0_ / Xs1C_


def is_rust(s):
    return s.startswith("_R")


def crate(s):
    m = CRATE.search(s)
    if not m:
        return "?"
    n = int(m.group(1))
    return s[m.end():m.end() + n]


def norm(s):
    return IMPL.sub("s_", s)


def short(s, n=150):
    return s if len(s) <= n else s[:n - 3] + "..."


def find_ko(dirs, name):
    for root in dirs:
        for dp, _, fn in os.walk(root):
            if name in fn:
                return os.path.join(dp, name)
    return None


def classify(imports, symvers):
    same, diff, miss = [], [], []
    for s, c in imports.items():
        if s not in symvers:
            miss.append(s)
        elif symvers[s] != c:
            diff.append((s, c, symvers[s]))
        else:
            same.append(s)
    return same, diff, miss


def main():
    if len(sys.argv) < 4:
        print(__doc__)
        return 2
    ref = cm.read_symvers(sys.argv[1])
    new = cm.read_symvers(sys.argv[2])
    ko = find_ko(sys.argv[3:], "rust_binder.ko")
    print(f"symvers: pristine {len(ref)} symbols, new {len(new)} symbols")
    if not ko:
        print("rust_binder.ko not found in", sys.argv[3:])
        return 2
    imp = cm.module_versions(ko)
    print(f"\n################ 1. stock {ko}")
    print(f"imports: {len(imp)}  (Rust names _R...: {sum(is_rust(s) for s in imp)}, C names: {sum(not is_rust(s) for s in imp)})")
    for label, sv in (("pristine build", ref), ("Droidspaces build", new)):
        same, diff, miss = classify(imp, sv)
        print(f"\n--- vs {label}: same CRC {len(same)}, DIFFERENT CRC {len(diff)}, name NOT in Module.symvers {len(miss)}")
        for s, c, b in diff[:60]:
            print(f"    CRC  {short(s, 110)}: stock 0x{c:08x} built 0x{b:08x}")
        if label == "Droidspaces build":
            for s in sorted(miss)[:40]:
                kind = "Rust" if is_rust(s) else "C"
                print(f"    MISS [{kind}] {short(s, 120)}   (exists in pristine build: {'yes' if s in ref else 'no'})")
            if len(miss) > 40:
                print(f"    ... {len(miss) - 40} more")

    print("\n################ 2. exported symbol names, pristine vs Droidspaces build")
    rr = {s for s in ref if is_rust(s)}
    nr = {s for s in new if is_rust(s)}
    only_ref, only_new = rr - nr, nr - rr
    print(f"Rust symbols: pristine {len(rr)}, new {len(nr)}, common {len(rr & nr)}")
    print(f"C symbols only in pristine: {len({s for s in ref if not is_rust(s)} - {s for s in new if not is_rust(s)})}, "
          f"only in new: {len({s for s in new if not is_rust(s)} - {s for s in ref if not is_rust(s)})}")
    print(f"Rust names only in pristine: {len(only_ref)}   only in new: {len(only_new)}")
    shared = rr & nr
    chg = [s for s in shared if ref[s] != new[s]]
    cchg = [s for s in (set(ref) & set(new)) if not is_rust(s) and ref[s] != new[s]]
    print(f"common Rust names with a different CRC: {len(chg)}   common C names with a different CRC: {len(cchg)}")

    nref = Counter(norm(s) for s in only_ref)
    nnew = Counter(norm(s) for s in only_new)
    shifted = sum(min(nref[k], nnew[k]) for k in nref.keys() & nnew.keys())
    resid_ref = sorted(s for s in only_ref if norm(s) not in nnew)
    resid_new = sorted(s for s in only_new if norm(s) not in nref)
    print(f"\nof those, differ ONLY by the impl-index disambiguator (names shifted): ~{shifted}")
    print(f"truly vanished (no shifted twin): {len(resid_ref)}   truly new: {len(resid_new)}")
    for title, names in (("names only in pristine", only_ref), ("names only in new", only_new),
                         ("same name, CRC changed", set(chg))):
        c = Counter(crate(s) for s in names)
        print(f"  crates [{title}]: " + ", ".join(f"{k} {v}" for k, v in c.most_common(8)))
    print("\ntruly new Rust names (first 30):")
    for s in resid_new[:30]:
        print("   +", short(s))
    print("\ntruly vanished Rust names (first 30):")
    for s in resid_ref[:30]:
        print("   -", short(s))
    print("\nshifted examples (pristine -> new, first 8 unique normalized):")
    seen = set()
    by_new = {}
    for s in only_new:
        by_new.setdefault(norm(s), []).append(s)
    for s in sorted(only_ref):
        k = norm(s)
        if k in by_new and k not in seen and len(by_new[k]) == 1:
            seen.add(k)
            print("   ", short(s, 95), "\n ->", short(by_new[k][0], 95))
            if len(seen) >= 8:
                break
    return 0


if __name__ == "__main__":
    sys.exit(main())
