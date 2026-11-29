#!/usr/bin/env python3
"""Print kernel export CRCs from a vmlinux ELF in Module.symvers format.

  scripts/vmlinux-symvers.py vmlinux > vmlinux.symvers

Since 6.x the CRC of an exported symbol is a 4-byte value stored in the ___kcrctab* data,
and `__crc_<sym>` is a LABEL on it (older kernels: an absolute symbol whose value IS the CRC).
Both forms are handled, so this does not depend on `nm` printing the right thing.
"""
import mmap, struct, sys

def main(path):
    with open(path, "rb") as f:
        d = mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ)
    if d[:4] != b"\x7fELF" or d[4] != 2 or d[5] != 1:
        sys.exit("not ELF64 little-endian")
    shoff, = struct.unpack_from("<Q", d, 0x28)
    shentsize, shnum = struct.unpack_from("<HH", d, 0x3A)
    secs = []
    for i in range(shnum):
        name, typ, flags, addr, off, size, link, info, align, entsize = struct.unpack_from("<IIQQQQIIQQ", d, shoff + i * shentsize)
        secs.append((typ, addr, off, size, link, entsize))
    n = 0
    for typ, addr, off, size, link, entsize in secs:
        if typ != 2:                      # SHT_SYMTAB
            continue
        stroff = secs[link][2]
        for k in range(0, size, 24):
            st_name, st_info, st_other, st_shndx, st_value, st_size = struct.unpack_from("<IBBHQQ", d, off + k)
            e = d.find(b"\0", stroff + st_name)
            nm = d[stroff + st_name:e]
            if not nm.startswith(b"__crc_"):
                continue
            if st_shndx == 0xFFF1:        # SHN_ABS: value is the CRC
                crc = st_value & 0xFFFFFFFF
            elif 0 < st_shndx < len(secs) and secs[st_shndx][0] != 8:   # not NOBITS
                s_typ, s_addr, s_off, s_size, *_ = secs[st_shndx]
                crc, = struct.unpack_from("<I", d, s_off + (st_value - s_addr))
            else:
                continue
            print("0x%08x\t%s\tvmlinux\tEXPORT_SYMBOL\t" % (crc, nm[6:].decode()))
            n += 1
    print(f"vmlinux-symvers: {n} symbols", file=sys.stderr)

if __name__ == "__main__":
    main(sys.argv[1]) if len(sys.argv) == 2 else sys.exit(__doc__)
