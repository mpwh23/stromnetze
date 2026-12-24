#!/usr/bin/env python3
"""Update 184: Alle Rubriken auf dem IFC. Ausgangsstand 181, 182b oder 183."""
import hashlib, os, pathlib, shutil, sys
root = pathlib.Path(os.environ['STROM184_ROOT']); res = pathlib.Path(os.environ['STROM184_RESOURCES']); src = root / 'frontend/src'
sys.path.insert(0, str(res)); import patch182app, patch184app
STAND = {'App.tsx': {'181': '3d2e8c6702ae8ea49edcff9b859c173455106164efaa7b605cfeff29817eedb8', '182': '4fe200b85648d9749398640d4cb03f05d13ec0b2a911f94fe9deb4d084b6dfee'}, 'types.ts': {'181': '89bdf30367cfa2cf567d1d5127c37be769319f5c39e21822c115123da5373fd0', '182': '56060435b8f8a61ac150d8419f4793c4ae18ec1575ef673f106a9a6387532f77'}, 'components/iconSet169.ts': {'181': 'fb22cbed8c310a0e8a1c1b9c46a89461884ba360332b67b51f1ccb8d419a4202', '182': 'fb22cbed8c310a0e8a1c1b9c46a89461884ba360332b67b51f1ccb8d419a4202'}}
have = {n: hashlib.sha256((src / n).read_bytes()).hexdigest() for n in STAND}
stand = next((v for v in ('181', '182') if all(have[n] == STAND[n][v] for n in STAND)), None)
if not stand: raise RuntimeError(f'184: App.tsx, types.ts oder iconSet169.ts entspricht keinem bekannten Stand: {have}')
if stand == '181': patch182app.anwenden(src)
patch184app.anwenden(src)
for ziel, quelle in ((src / 'features/ifc', res / 'ifc'), (root / 'ifc_dienst', res / 'dienst')):
    if ziel.exists(): shutil.rmtree(ziel)
    shutil.copytree(quelle, ziel)
ende = {n: hashlib.sha256((src / n).read_bytes()).hexdigest() for n in STAND}; soll = {'App.tsx': 'bc62c0ece7bf6a0ac1f0be4e2c94d271a3089a1ba853918889a073d043ea9414', 'types.ts': '3edfa429d20b9ab74c2cc23e8edab90011805ca7e29c156447aadd2d71a8c5fe', 'components/iconSet169.ts': 'f853bcf53408bf975063b8e4c7cf94cc245619486e5cbab9662b4614e7117ffe'}
if ende != soll: raise RuntimeError(f'184: Ergebnis weicht ab: {ende}')
print('184: Quelltext angepasst, Ausgangsstand', stand)
