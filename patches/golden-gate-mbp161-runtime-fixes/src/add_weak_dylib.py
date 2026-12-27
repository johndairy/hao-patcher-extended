#!/usr/bin/env python3
"""Append an idempotent LC_LOAD_WEAK_DYLIB to a thin x86_64 Mach-O dylib, matching tools/edit-engine."""
from pathlib import Path
import struct
import sys

LC_SEGMENT_64, LC_LOAD_WEAK_DYLIB = 0x19, 0x80000018
DYLIB_CMDS = {0xC, 0x80000018, 0x8000001F, 0x80000023, 0xD}


def add(data: bytes, path: str) -> bytes:
    b = bytearray(data)
    magic, cpu, _, ftype, ncmds, sizeofcmds, _, _ = struct.unpack_from("<8I", b, 0)
    assert magic == 0xFEEDFACF and cpu == 0x01000007, "not a thin x86_64 Mach-O"
    assert ftype == 6, "not an MH_DYLIB"
    off, first_sect = 32, None
    for _ in range(ncmds):
        cmd, size = struct.unpack_from("<2I", b, off)
        if cmd == LC_SEGMENT_64:
            nsects = struct.unpack_from("<I", b, off + 64)[0]
            for s in range(nsects):
                soff = struct.unpack_from("<I", b, off + 72 + s * 80 + 48)[0]
                if soff and (first_sect is None or soff < first_sect):
                    first_sect = soff
        if cmd in DYLIB_CMDS:
            noff = struct.unpack_from("<I", b, off + 8)[0]
            existing = bytes(b[off + noff : off + size]).split(b"\x00", 1)[0].decode("ascii", "ignore")
            if existing == path:
                return bytes(data)
        off += size
    end = 32 + sizeofcmds
    assert off == end, "load command walk mismatch"
    name = path.encode("ascii") + b"\x00"
    cmdsize = (24 + len(name) + 7) & ~7
    assert first_sect and end + cmdsize <= first_sect, f"padding too small: {(first_sect or 0) - end} < {cmdsize}"
    assert not any(b[end : end + cmdsize]), "padding is not zero"
    lc = struct.pack("<6I", LC_LOAD_WEAK_DYLIB, cmdsize, 24, 2, 0, 0) + name
    b[end : end + cmdsize] = lc + b"\x00" * (cmdsize - len(lc))
    struct.pack_into("<2I", b, 16, ncmds + 1, sizeofcmds + cmdsize)
    return bytes(b)


def main(src: str, dst: str, path: str) -> None:
    Path(dst).write_bytes(add(Path(src).read_bytes(), path))


if __name__ == "__main__":
    main(*sys.argv[1:4])
