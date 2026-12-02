#!/usr/bin/env python3
"""Builds the CurseForge release zip for NetPlayed.

The zip contains a single "NetPlayed/" folder with exactly the files the
game needs: the TOC, every file the TOC loads and the in-game textures.

Usage:
  python3 tools/package.py                     build dist/NetPlayed-<version>.zip
  python3 tools/package.py --set-version 0.2.0 update the TOC version, then build
  python3 tools/package.py --expect-version 0.2.0
                                               fail if the TOC version differs
                                               (used by the release workflow)
Only the standard library is used, so this runs on Windows, macOS and Linux.
"""

import argparse
import re
import sys
import zipfile
from pathlib import Path

ADDON = "NetPlayed"
ROOT = Path(__file__).resolve().parent.parent
TOC = ROOT / f"{ADDON}.toc"
DIST = ROOT / "dist"

# Extra files that are not listed in the TOC but must ship.
EXTRA_GLOBS = ["media/*.tga"]


def read_toc():
    return TOC.read_text(encoding="utf-8")


def toc_version(text):
    m = re.search(r"^## Version:\s*(\S+)\s*$", text, re.MULTILINE)
    if not m:
        sys.exit("error: no '## Version:' line in the TOC")
    return m.group(1)


def set_version(text, version):
    if not re.fullmatch(r"\d+\.\d+\.\d+(?:[-.][0-9A-Za-z.]+)?", version):
        sys.exit(f"error: '{version}' is not a version like 1.2.3")
    new = re.sub(r"^(## Version:\s*)\S+", lambda m: m.group(1) + version,
                 text, count=1, flags=re.MULTILINE)
    TOC.write_text(new, encoding="utf-8", newline="\n")
    return new


def toc_files(text):
    """Files the TOC loads (non-comment, non-empty lines), as relative paths."""
    files = []
    for line in text.splitlines():
        line = line.strip()
        if not line or line.startswith("#"):
            continue
        files.append(Path(line.replace("\\", "/")))
    return files


def collect(text):
    files = [Path(TOC.name)] + toc_files(text)
    missing = [f for f in files if not (ROOT / f).is_file()]
    if missing:
        sys.exit("error: files listed in the TOC are missing:\n  "
                 + "\n  ".join(map(str, missing)))

    # Warn about Lua files that exist but would never be loaded.
    listed = {f.as_posix() for f in files}
    for lua in sorted(ROOT.glob("**/*.lua")):
        rel = lua.relative_to(ROOT)
        if rel.parts[0] in ("tools", "dist", "node_modules", ".git"):
            continue
        if rel.as_posix() not in listed:
            print(f"warning: {rel.as_posix()} is not listed in the TOC and is not packaged")

    for pattern in EXTRA_GLOBS:
        files.extend(sorted(p.relative_to(ROOT) for p in ROOT.glob(pattern)))
    # De-duplicate, keep order.
    seen, result = set(), []
    for f in files:
        if f.as_posix() not in seen:
            seen.add(f.as_posix())
            result.append(f)
    return result


def build(text):
    version = toc_version(text)
    files = collect(text)
    DIST.mkdir(exist_ok=True)
    out = DIST / f"{ADDON}-{version}.zip"
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        for f in files:
            z.write(ROOT / f, f"{ADDON}/{f.as_posix()}")
    print(f"built {out.relative_to(ROOT)} ({len(files)} files, version {version})")
    for f in files:
        print(f"  {ADDON}/{f.as_posix()}")
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--set-version", metavar="X.Y.Z",
                    help="write this version into the TOC before building")
    ap.add_argument("--expect-version", metavar="X.Y.Z",
                    help="fail unless the TOC version equals this value")
    args = ap.parse_args()

    text = read_toc()
    if args.set_version:
        text = set_version(text, args.set_version)
        print(f"TOC version set to {args.set_version}")
    if args.expect_version and toc_version(text) != args.expect_version:
        sys.exit(f"error: TOC version {toc_version(text)} does not match "
                 f"expected {args.expect_version}")
    build(text)


if __name__ == "__main__":
    main()
