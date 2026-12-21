"""Pack a directory into a reproducible zip: python3 pack_zip.py <dir> <out.zip>

The zip holds one top folder, the directory's own name. Entries are sorted by
path, all dated SOURCE_DATE_EPOCH (UTC), and only the executable bit of each
file is kept, so the same files always give the same bytes.
"""
import os
import sys
import time
import zipfile


def main(src, out):
    src = os.path.abspath(src)
    top = os.path.basename(src)
    epoch = int(os.environ["SOURCE_DATE_EPOCH"])
    # Zip dates have two-second steps and no time zone; 1980 is the earliest.
    date = time.gmtime(max(epoch, 315532800))[:6]
    entries = []
    for root, dirs, files in os.walk(src):
        rel = os.path.relpath(root, src)
        base = top if rel == "." else top + "/" + rel.replace(os.sep, "/")
        entries.append((base + "/", None))
        for name in files:
            entries.append((base + "/" + name, os.path.join(root, name)))
    entries.sort()
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for name, path in entries:
            info = zipfile.ZipInfo(name, date)
            info.create_system = 3  # Unix: the mode below is read on macOS and Linux
            if path is None:
                info.external_attr = (0o40755 << 16) | 0x10
                z.writestr(info, b"")
                continue
            # Windows has no execute bit: there only programs (.exe) count.
            executable = name.endswith(".exe") if os.name == "nt" else os.access(path, os.X_OK)
            info.external_attr = (0o100755 if executable else 0o100644) << 16
            info.compress_type = zipfile.ZIP_DEFLATED
            with open(path, "rb") as f:
                z.writestr(info, f.read())


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit("usage: pack_zip.py <dir> <out.zip>")
    main(sys.argv[1], sys.argv[2])
