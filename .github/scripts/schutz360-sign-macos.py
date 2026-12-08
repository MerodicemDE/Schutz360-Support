#!/usr/bin/env python3
"""Sign a local Schutz360 macOS test bundle inside-out with one ad-hoc identity."""
import os
import subprocess
import sys
from pathlib import Path

app = Path(sys.argv[1]).resolve()
if not (app / 'Contents' / 'Info.plist').is_file():
    raise SystemExit("Expected macOS application bundle")

def sign(path):
    path = str(path)
    existing = subprocess.run(['/usr/bin/codesign', '-d', path],
        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL).returncode == 0
    cmd = ['/usr/bin/codesign', '--force', '--sign', '-',
           '--timestamp=none', '--options', '0x0']
    if existing:
        cmd += ['--preserve-metadata=entitlements']
    subprocess.run(cmd + [path], check=True)

for root, dirs, files in os.walk(app, topdown=False, followlinks=False):
    p = Path(root)
    for name in files:
        f = p / name
        if not f.is_file() or f.is_symlink():
            continue
        if 'Mach-O' in subprocess.check_output(['/usr/bin/file', '-b', str(f)], text=True):
            sign(f)
    if p == app:
        continue
    if p.suffix in ('.app', '.appex', '.xpc', '.plugin', '.bundle') and (p/'Contents'/'Info.plist').is_file():
        if (p/'Contents'/'MacOS').is_dir():
            sign(p)
    elif p.suffix == '.framework':
        versions = p/'Versions'
        if versions.is_dir():
            for version in sorted(versions.iterdir()):
                if version.is_dir() and not version.is_symlink():
                    sign(version)
        else:
            sign(p)
sign(app)
subprocess.run(['/usr/bin/codesign','--verify','--deep','--strict','--verbose=2',str(app)], check=True)
