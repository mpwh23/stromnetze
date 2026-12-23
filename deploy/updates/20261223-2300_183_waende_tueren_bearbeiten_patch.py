#!/usr/bin/env python3
"""Update 183: Waende, Tueren und Fenster bearbeiten."""
import hashlib, os, pathlib, shutil
root = pathlib.Path(os.environ['STROM183_ROOT']); res = pathlib.Path(os.environ['STROM183_RESOURCES'])
for name, want in {'frontend/src/features/ifc/api.ts': '6f7a0715e034b802faaf29e7245945b9ed2346404c3cffbb2ec1c0048062a5de', 'frontend/src/features/ifc/Plan2D.tsx': 'acf2c700c914192e7cf8316f4b1826ba33be6e9d81a5437cf73494e8dbde3f64', 'ifc_dienst/ifc_kern.py': 'a6d96602d72ad6f296668b8b97d312e986f0e081d85c30732bba819858c718d6'}.items():
    have = hashlib.sha256((root / name).read_bytes()).hexdigest()
    if have != want: raise RuntimeError(f'183: {name} entspricht nicht Stand 182b ({have})')
for ziel, quelle in ((root / 'frontend/src/features/ifc', res / 'ifc'), (root / 'ifc_dienst', res / 'dienst')):
    shutil.rmtree(ziel); shutil.copytree(quelle, ziel)
print('183: Quelltext angepasst')
