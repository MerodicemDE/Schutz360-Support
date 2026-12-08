#!/usr/bin/env python3
"""Sign nested code before the enclosing macOS bundle (ad-hoc, not notarized)."""
import os
import plistlib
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
    print("Signing:", path, flush=True)
    subprocess.run(cmd + [path], check=True)

# Signing the main executable separately can cause codesign to sign its
# enclosing bundle before helpers are signed. Exclude bundle main executables
# from individual file signing; codesign signs them when sealing the bundle.
bundles = []
frameworks = []
main_executables = set()
for root, dirs, files in os.walk(app, followlinks=False):
    p = Path(root)
    if p == app or p.suffix in ('.app', '.appex', '.xpc', '.plugin', '.bundle'):
        info = p / 'Contents' / 'Info.plist'
        if info.is_file():
            with info.open('rb') as f:
                name = plistlib.load(f).get('CFBundleExecutable')
            if name:
                exe = p / 'Contents' / 'MacOS' / name
                if exe.is_file():
                    main_executables.add(exe.resolve())
                    bundles.append(p)
    if p.suffix == '.framework':
        versions = p / 'Versions'
        targets = [v for v in versions.iterdir() if v.is_dir() and not v.is_symlink()] if versions.is_dir() else [p]
        for target in targets:
            framework_exe = target / p.stem
            if framework_exe.is_file():
                main_executables.add(framework_exe.resolve())
            frameworks.append(target)

if app not in bundles:
    raise SystemExit("Application executable missing")
# Gather independent binaries and code bundles, deepest first. At equal
# depth, ordinary binaries must be sealed before their containing bundle.
for root, dirs, files in os.walk(app, topdown=False, followlinks=False):
    p = Path(root)
    for name in sorted(files):
        f = p / name
        if not f.is_file() or f.is_symlink() or f.resolve() in main_executables:
            continue
        if 'Mach-O' in subprocess.check_output(['/usr/bin/file', '-b', str(f)], text=True):
            sign(f)
    if p in frameworks or (p in bundles and p != app):
        sign(p)
sign(app)
subprocess.run(['/usr/bin/codesign','--verify','--deep','--strict','--verbose=2',str(app)], check=True)
