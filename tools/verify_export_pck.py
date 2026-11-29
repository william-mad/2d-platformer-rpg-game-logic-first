#!/usr/bin/env python3
"""Verify a Godot .pck file (Web index.pck or standalone .pck) has 0 broken references.

Usage:
    python tools/verify_export_pck.py "c:/Users/USUARIO/Documents/itch version 2/index.pck"
"""

import os
import re
import struct
import sys


def verify_pck(pck_path: str) -> int:
    if not os.path.exists(pck_path):
        print(f"ERROR: PCK not found: {pck_path}")
        return 2

    with open(pck_path, "rb") as f:
        magic = f.read(4)
        if magic != b"GDPC":
            print(f"ERROR: Not a standalone Godot PCK file (magic={magic!r}): {pck_path}")
            return 2
        version, major, minor, patch = struct.unpack("<IIII", f.read(16))
        _flags = struct.unpack("<I", f.read(4))[0]
        file_base = struct.unpack("<Q", f.read(8))[0]
        if version >= 3:
            dir_base = struct.unpack("<Q", f.read(8))[0]
            f.read(64)
            f.seek(dir_base)
        else:
            f.read(64)
        count = struct.unpack("<I", f.read(4))[0]
        entries = {}
        for _ in range(count):
            plen = struct.unpack("<I", f.read(4))[0]
            path = f.read(plen).rstrip(b"\x00").decode("utf-8", errors="replace")
            offset, size = struct.unpack("<QQ", f.read(16))
            _md5 = f.read(16)
            _pflags = struct.unpack("<I", f.read(4))[0]
            if not path.startswith("res://"):
                path = "res://" + path
            entries[path] = (file_base + offset, size)

    broken_imports = []
    broken_refs = {}
    res_bytes_pat = re.compile(rb"res://[A-Za-z0-9_./ \-\(\)%+,]+\.[A-Za-z0-9_]+")

    with open(pck_path, "rb") as f:
        for path, (abs_off, size) in entries.items():
            if path.endswith(".import"):
                f.seek(abs_off)
                txt = f.read(size).decode("utf-8", errors="ignore")
                for dest in re.findall(r'^path="([^"]+)"', txt, re.M):
                    if dest not in entries:
                        broken_imports.append((path, dest))
            elif path.endswith((".scn", ".res", ".remap", ".tscn", ".tres")):
                f.seek(abs_off)
                data = f.read(size)
                for raw in set(res_bytes_pat.findall(data)):
                    ref = raw.decode("utf-8", errors="ignore")
                    ok = (
                        ref in entries
                        or (ref + ".import") in entries
                        or (ref + ".remap") in entries
                        or (ref.endswith(".tscn") and (ref[:-5] + ".scn") in entries)
                        or (ref.endswith(".tres") and (ref[:-5] + ".res") in entries)
                        or (ref.endswith(".gd") and (ref[:-3] + ".gdc") in entries)
                    )
                    if not ok:
                        broken_refs.setdefault(ref, []).append(path)

    print(f"PCK: {pck_path}")
    print(f"Godot pack v{version} (engine {major}.{minor}.{patch}), {len(entries)} entries")
    print(f"Broken .import entries: {len(broken_imports)}")
    for imp, dest in broken_imports:
        print(f"  MISSING IMPORT DEST: {imp} -> {dest}")
    print(f"Broken resource references in packed scenes/resources: {len(broken_refs)}")
    for ref, owners in sorted(broken_refs.items()):
        print(f"  MISSING IN PCK: {ref}")
        for o in sorted(owners)[:5]:
            print(f"     <- {o}")

    if broken_imports or broken_refs:
        print("\nFAIL: Export has missing assets!")
        return 1
    print("\nPASS: Export PCK has 0 broken asset references.")
    return 0


if __name__ == "__main__":
    if len(sys.argv) < 2:
        print("Usage: python tools/verify_export_pck.py <path/to/index.pck>")
        sys.exit(2)
    sys.exit(verify_pck(sys.argv[1]))
