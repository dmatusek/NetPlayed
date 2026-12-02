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
  python3 tools/package.py --changelog-release 0.2.0
                                               turn "## [Unreleased]" in
                                               CHANGELOG.md into this version

Every build also writes dist/RELEASE_NOTES.md with the CHANGELOG.md section of
the current version (GitHub release text, CurseForge changelog field).
Only the standard library is used, so this runs on Windows, macOS and Linux.
"""

import argparse
import datetime
import re
import sys
import zipfile
from pathlib import Path

ADDON = "NetPlayed"
ROOT = Path(__file__).resolve().parent.parent
TOC = ROOT / f"{ADDON}.toc"
DIST = ROOT / "dist"
CHANGELOG = ROOT / "CHANGELOG.md"
REPO_URL = "https://github.com/dmatusek/NetPlayed"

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


def changelog_section(changelog, version):
    """Body of the '## [version]' section, or None."""
    m = re.search(rf"^## \[{re.escape(version)}\][^\n]*\n(.*?)(?=^## \[|^\[[^\]]+\]:|\Z)",
                  changelog, re.MULTILINE | re.DOTALL)
    return m.group(1).strip() if m else None


def changelog_release(version):
    """Moves the Unreleased entries into a new version section."""
    changelog = CHANGELOG.read_text(encoding="utf-8")
    if changelog_section(changelog, version) is not None:
        print(f"CHANGELOG.md already has a section for {version}")
        return
    unreleased = changelog_section(changelog, "Unreleased")
    if not unreleased:
        sys.exit("error: CHANGELOG.md has no entries under '## [Unreleased]' - "
                 "describe the changes first")
    today = datetime.date.today().isoformat()
    changelog = changelog.replace("## [Unreleased]",
                                  f"## [Unreleased]\n\n## [{version}] - {today}", 1)
    # Update the compare links at the bottom.
    m = re.search(r"^\[Unreleased\]: .*/compare/(v[^.]+\.[^.]+\.[^.]+?)\.\.\.HEAD$",
                  changelog, re.MULTILINE)
    if m:
        prev = m.group(1)
        changelog = changelog.replace(
            m.group(0),
            f"[Unreleased]: {REPO_URL}/compare/v{version}...HEAD\n"
            f"[{version}]: {REPO_URL}/compare/{prev}...v{version}")
    CHANGELOG.write_text(changelog, encoding="utf-8", newline="\n")
    print(f"CHANGELOG.md: Unreleased -> {version} ({today})")


def write_release_notes(version):
    if not CHANGELOG.is_file():
        return
    notes = changelog_section(CHANGELOG.read_text(encoding="utf-8"), version)
    if notes is None:
        print(f"warning: CHANGELOG.md has no section for {version}")
        return
    (DIST / "RELEASE_NOTES.md").write_text(notes + "\n", encoding="utf-8")
    print("wrote dist/RELEASE_NOTES.md")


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
    write_release_notes(version)
    return out


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--set-version", metavar="X.Y.Z",
                    help="write this version into the TOC before building")
    ap.add_argument("--expect-version", metavar="X.Y.Z",
                    help="fail unless the TOC version equals this value")
    ap.add_argument("--changelog-release", metavar="X.Y.Z",
                    help="move CHANGELOG.md Unreleased entries to this version")
    args = ap.parse_args()

    if args.changelog_release:
        changelog_release(args.changelog_release)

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
