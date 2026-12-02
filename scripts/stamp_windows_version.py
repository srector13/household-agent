"""Stamp the release version (e.g. 1.0.23) onto the Windows app before a release build.

Updates windows/Cargo.toml (the app shows it in Settings and sends it as its User-Agent), the
second-brain entry in Cargo.lock (so `cargo build --locked` still passes) and the .exe's version
resource (Properties → Details in Explorer). Run from anywhere: python scripts/stamp_windows_version.py 1.0.23
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent / "windows"


def stamp(version: str) -> None:
    if not re.fullmatch(r"\d+\.\d+\.\d+", version):
        sys.exit(f"version must look like 1.0.23, got {version!r}")
    parts = version.split(".") + ["0"]

    toml = ROOT / "Cargo.toml"
    text, n = re.subn(r'(?m)^version = "[^"]*"', f'version = "{version}"', toml.read_text(), count=1)
    assert n == 1, "no version in Cargo.toml"
    toml.write_text(text)

    lock = ROOT / "Cargo.lock"
    text, n = re.subn(r'(name = "second-brain"\nversion = )"[^"]*"', rf'\g<1>"{version}"', lock.read_text())
    assert n == 1, "no second-brain entry in Cargo.lock"
    lock.write_text(text)

    rc = ROOT / "assets" / "app.rc"
    text = rc.read_text()
    text = re.sub(r"(FILEVERSION|PRODUCTVERSION) [\d,]+", lambda m: f"{m.group(1)} {','.join(parts)}", text)
    text = re.sub(r'(VALUE "(?:FileVersion|ProductVersion)", )"[^"]*"', rf'\g<1>"{version}"', text)
    rc.write_text(text)
    print(f"Windows app stamped {version}")


if __name__ == "__main__":
    stamp(sys.argv[1] if len(sys.argv) > 1 else "")
