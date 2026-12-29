#!/usr/bin/env python3
"""Update 189: Navigationswuerfel, Parallelprojektion, Hinweise. Ausgangsstand 181 bis 186."""
import hashlib, os, pathlib, shutil, sys
root = pathlib.Path(os.environ['STROM189_ROOT']); res = pathlib.Path(os.environ['STROM189_RESOURCES']); src = root / 'frontend/src'
sys.path.insert(0, str(res)); import patch182app, patch184app, patch185app, patch186app, patch189app
STAND = {'App.tsx': {'181': '3d2e8c6702ae8ea49edcff9b859c173455106164efaa7b605cfeff29817eedb8', '182': '4fe200b85648d9749398640d4cb03f05d13ec0b2a911f94fe9deb4d084b6dfee', '184': 'bc62c0ece7bf6a0ac1f0be4e2c94d271a3089a1ba853918889a073d043ea9414', '185': '713d3b7774e0c0f84e622b3d317810969284e08d791c14eb6a13930c5569f5bc', '186': 'e574d31137b3cef97bc6d85f21a646ef4a9123f122cdaa931b7184ae0e2aef90'}, 'types.ts': {'181': '89bdf30367cfa2cf567d1d5127c37be769319f5c39e21822c115123da5373fd0', '182': '56060435b8f8a61ac150d8419f4793c4ae18ec1575ef673f106a9a6387532f77', '184': '3edfa429d20b9ab74c2cc23e8edab90011805ca7e29c156447aadd2d71a8c5fe', '185': 'd0aafd0e0899c165c6fb70c066dbd08ea55d4818605894624e61261bb81e7efe', '186': 'd0aafd0e0899c165c6fb70c066dbd08ea55d4818605894624e61261bb81e7efe'}, 'components/iconSet169.ts': {'181': 'fb22cbed8c310a0e8a1c1b9c46a89461884ba360332b67b51f1ccb8d419a4202', '182': 'fb22cbed8c310a0e8a1c1b9c46a89461884ba360332b67b51f1ccb8d419a4202', '184': 'f853bcf53408bf975063b8e4c7cf94cc245619486e5cbab9662b4614e7117ffe', '185': 'a1f01cd014c5be0bf154eedcee9bd54140c9ab34cd88f0dc94975843f2d25cc5', '186': 'b057d63f17d9a2191125f8c6d4952413fc73f04ab57c8c2d1184bb76d035284d'}}
have = {n: hashlib.sha256((src / n).read_bytes()).hexdigest() for n in STAND}
stand = next((v for v in ('186', '185', '184', '182', '181') if all(have[n] == STAND[n][v] for n in STAND)), None)
if not stand: raise RuntimeError(f'189: App.tsx, types.ts oder iconSet169.ts entspricht keinem bekannten Stand: {have}')
if stand == '181': patch182app.anwenden(src)
if stand in ('181', '182'): patch184app.anwenden(src)
if stand in ('181', '182', '184'): patch185app.anwenden(src)
if stand != '186': patch186app.anwenden(src)
patch189app.anwenden(src)
for ziel, quelle in ((src / 'features/ifc', res / 'ifc'), (root / 'ifc_dienst', res / 'dienst')):
    if ziel.exists(): shutil.rmtree(ziel)
    shutil.copytree(quelle, ziel)
ende = {n: hashlib.sha256((src / n).read_bytes()).hexdigest() for n in STAND}; soll = {'App.tsx': '846a701c1f2c935744ce167d67f2f28da85c9b65813f41e95c005043c59d0e26', 'types.ts': 'd0aafd0e0899c165c6fb70c066dbd08ea55d4818605894624e61261bb81e7efe', 'components/iconSet169.ts': 'b057d63f17d9a2191125f8c6d4952413fc73f04ab57c8c2d1184bb76d035284d'}
if ende != soll: raise RuntimeError(f'189: Ergebnis weicht ab: {ende}')
print('189: Quelltext angepasst, Ausgangsstand', stand)
