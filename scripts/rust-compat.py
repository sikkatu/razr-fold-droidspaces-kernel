#!/usr/bin/env python3
"""Rust/bindgen compatibility edits for the Droidspaces build of Moto's GKI 6.12 tree.

Why (evidence: logs/phase10-rust.txt)
  The stock rust_binder.ko was built against a kernel with CONFIG_SYSVIPC=n and CONFIG_USER_NS=n. It
  imports Rust symbols (_R...) whose names and CRCs come from the Rust `bindings` crate, i.e. from
  what bindgen saw. Droidspaces needs SYSVIPC=y and USER_NS=y, and that changes the bindings twice:

  1. SYSVIPC=y gives task_struct the members sysvsem/sysvshm (struct sysv_sem / struct sysv_shm, here
     inside the kABI unions of the Droidspaces patch). bindgen then emits new Rust types: ~980
     `Default::default` symbol names shift (impl index) and 41 CRCs change, 23 of them imported by
     rust_binder.ko.
     Fix: `#undef CONFIG_SYSVIPC` at the top of rust/bindings/bindings_helper.h, the only file bindgen
     parses. Rust then sees the kernel exactly as the stock build did. The C side is not touched: the
     members still sit in the alignment hole before task_struct.se, and Rust never uses SysV IPC.

  2. rust/helpers/task.c builds rust_helper_from_kuid only when CONFIG_USER_NS is NOT set, but the
     stock rust_binder.ko imports it.
     Fix: drop that guard. With USER_NS=y the direct from_kuid() takes precedence inside `bindings`
     (helpers are glob-imported, local items win), so the helper is simply exported, dead code for Rust.

Usage: rust-compat.py <kernel_platform/common> [--dry-run]
Idempotent. All-or-nothing: nothing is written unless every anchor was found; otherwise the script
prints the relevant file excerpts (so the anchors can be adapted) and exits 1.
"""
import difflib
import glob
import os
import re
import sys

MARK = "droidspaces-rust-compat"

BIND_BLOCK = """\
/*
 * %s: bindgen must see the kernel the way the stock build did
 * (CONFIG_SYSVIPC=n). With SYSVIPC=y task_struct gains sysv_sem/sysv_shm members, bindgen emits new
 * types and the names and CRCs of about a thousand exported Rust symbols change, which the prebuilt
 * rust_binder.ko cannot tolerate. Only the Rust view changes: the C layout is untouched and Rust
 * never uses SysV IPC.
 */
#undef CONFIG_SYSVIPC

""" % MARK

HELPER_NOTE = ("/* %s: also built with CONFIG_USER_NS=y; "
               "the prebuilt rust_binder.ko imports this helper */" % MARK)

RE_FROM_KUID = re.compile(r"\brust_helper_from_kuid\s*\(")
RE_OPEN = re.compile(r"^[ \t]*#[ \t]*(?:if|ifdef|ifndef)\b")
RE_ELSE = re.compile(r"^[ \t]*#[ \t]*(?:else|elif|elifdef|elifndef)\b")
RE_END = re.compile(r"^[ \t]*#[ \t]*endif\b")
RE_USER_NS_GUARD = re.compile(
    r"^[ \t]*#[ \t]*(?:ifndef[ \t]+CONFIG_USER_NS\b"
    r"|if[ \t]+!\s*defined\s*\(?\s*CONFIG_USER_NS\s*\)?\s*(?:/\*.*\*/)?\s*$"
    r"|if[ \t]+!\s*IS_ENABLED\s*\(\s*CONFIG_USER_NS\s*\)\s*(?:/\*.*\*/)?\s*$)")


class Problem(Exception):
    pass


def read(path):
    with open(path, "rb") as f:
        raw = f.read()
    if b"\r" in raw:
        raise Problem("%s: CRLF line endings, not handled" % path)
    return raw.decode("utf-8")


def patch_bindings(common):
    rel = "rust/bindings/bindings_helper.h"
    path = os.path.join(common, rel)
    if not os.path.isfile(path):
        raise Problem("%s: not found (is %s the 'common' kernel tree?)" % (rel, common))
    txt = read(path)
    if re.search(r"^[ \t]*#[ \t]*undef[ \t]+CONFIG_SYSVIPC\b", txt, re.M):
        return rel, None, "already applied (#undef CONFIG_SYSVIPC present)"
    m = re.search(r"^[ \t]*#[ \t]*include\b", txt, re.M)
    if not m:
        raise Problem("%s: no #include line to anchor on" % rel)
    new = txt[:m.start()] + BIND_BLOCK + txt[m.start():]
    return rel, new, "inserted '#undef CONFIG_SYSVIPC' before the first #include"


def patch_helper(common):
    hdir = os.path.join(common, "rust", "helpers")
    if not os.path.isdir(hdir):
        raise Problem("rust/helpers: directory not found")
    defs = []
    for path in sorted(glob.glob(os.path.join(hdir, "*.c"))):
        lines = read(path).split("\n")
        for i, line in enumerate(lines):
            s = line.lstrip()
            if RE_FROM_KUID.search(line) and not s.startswith(("//", "/*", "*")):
                defs.append((path, lines, i))
    if not defs:
        raise Problem("rust_helper_from_kuid is not defined in rust/helpers/*.c "
                      "(the stock rust_binder.ko imports it)")
    if len(defs) > 1:
        raise Problem("rust_helper_from_kuid is defined %d times: %s"
                      % (len(defs), ", ".join(d[0] for d in defs)))
    path, lines, d = defs[0]
    rel = os.path.relpath(path, common)

    # innermost conditional that encloses line d, scanning backwards
    depth, opener = 0, None
    for i in range(d - 1, -1, -1):
        if RE_END.match(lines[i]):
            depth += 1
        elif RE_OPEN.match(lines[i]):
            if depth == 0:
                opener = i
                break
            depth -= 1
        elif RE_ELSE.match(lines[i]) and depth == 0:
            raise Problem("%s:%d: the helper sits in an #else/#elif branch, not handled" % (rel, i + 1))
    if opener is None:
        return rel, None, "already unguarded (no enclosing #if)"
    if not RE_USER_NS_GUARD.match(lines[opener]):
        outer = [l for l in lines[:opener] if "CONFIG_USER_NS" in l]
        if outer:
            raise Problem("%s:%d: enclosed by %r, USER_NS guard is nested differently than expected"
                          % (rel, opener + 1, lines[opener].strip()))
        return rel, None, "enclosing #if is %r, not a USER_NS guard: left alone" % lines[opener].strip()

    # matching #endif, scanning forwards
    depth, closer = 0, None
    for j in range(d + 1, len(lines)):
        if RE_OPEN.match(lines[j]):
            depth += 1
        elif RE_END.match(lines[j]):
            if depth == 0:
                closer = j
                break
            depth -= 1
        elif RE_ELSE.match(lines[j]) and depth == 0:
            raise Problem("%s:%d: #else/#elif inside the USER_NS guard, not handled" % (rel, j + 1))
    if closer is None:
        raise Problem("%s: no #endif for the guard at line %d" % (rel, opener + 1))

    new = lines[:opener] + [HELPER_NOTE] + lines[opener + 1:closer] + lines[closer + 1:]
    return rel, "\n".join(new), "removed the CONFIG_USER_NS guard (lines %d..%d)" % (opener + 1, closer + 1)


def diagnostics(common):
    print("\n--- context for adapting the anchors ---")
    p = os.path.join(common, "rust/bindings/bindings_helper.h")
    if os.path.isfile(p):
        print("# head of rust/bindings/bindings_helper.h")
        with open(p, errors="replace") as f:
            for n, line in enumerate(f, 1):
                if n > 25:
                    break
                print("%3d  %s" % (n, line.rstrip("\n")))
    for p in sorted(glob.glob(os.path.join(common, "rust/helpers/*.c"))):
        with open(p, errors="replace") as f:
            for n, line in enumerate(f, 1):
                if "from_kuid" in line or "USER_NS" in line or "SYSVIPC" in line:
                    print("# %s:%d: %s" % (os.path.relpath(p, common), n, line.rstrip("\n")))


def main(argv):
    dry = "--dry-run" in argv or "-n" in argv
    args = [a for a in argv[1:] if not a.startswith("-")]
    if len(args) != 1:
        print(__doc__)
        return 2
    common = args[0]
    if not os.path.isdir(os.path.join(common, "rust")):
        print("!! %s has no rust/ directory" % common)
        return 2

    plan, problems = [], []
    for fn in (patch_bindings, patch_helper):
        try:
            plan.append(fn(common))
        except Problem as e:
            problems.append("%s: %s" % (fn.__name__, e))
    if problems:
        print("!! rust-compat: anchors not found, NOTHING was changed:")
        for p in problems:
            print("   -", p)
        diagnostics(common)
        return 1

    for rel, new, msg in plan:
        print(">> rust-compat: %s: %s" % (rel, msg))
        if new is not None:
            old = read(os.path.join(common, rel))
            sys.stdout.writelines(difflib.unified_diff(
                old.splitlines(True), new.splitlines(True), "a/" + rel, "b/" + rel, n=2))
    if dry:
        print(">> dry run: nothing written")
        return 0
    for rel, new, _ in plan:
        if new is not None:
            path = os.path.join(common, rel)
            tmp = path + ".rust-compat.tmp"
            with open(tmp, "w", encoding="utf-8", newline="\n") as f:
                f.write(new)
            os.replace(tmp, path)
    print(">> rust-compat: done")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
