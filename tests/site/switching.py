"""Exercise real native map commits and failures against an imported work/sim-bf."""
import argparse
import json
import os
from pathlib import Path
import struct
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]


def fixture(kind):
    y = {'start': 0.0, 'violet': 88.0}.get(kind, 2.0)
    pad = ['Mesa/test', 'Test pad', 0, y + .072, 0, 0, 'LINE', 'Fly above the floor.', 'Return here.']
    meta = {'seed': 1, 'tests': [['support', 0, y+3, 0, 0, y-2, 0, .02, False]],
            'views': [['start', 0, y+3, 0, 0, y+3, -1, 60]], 'pads': [pad], 'labels': []}
    if kind == 'violet':
        pad[0:2] = ['Violet/test', 'Test roof']
    elif kind == 'meta':
        meta = []
    elif kind == 'namespace':
        pad[0] = 'Meridian/other'
    elif kind == 'duplicate':
        meta['pads'].append(pad)
    elif kind == 'marker':
        meta['labels'] = [[1, 2, 3]]
    elif kind == 'frame':
        del meta['views']
    elif kind == 'empty':
        meta['tests'] = []
    elif kind == 'probe':
        meta['tests'][0][-1] = True
    elif kind == 'unsupported':
        pad[3] = y + .7
    elif kind == 'raised':
        pad[3] -= .0064
    elif kind == 'blocked':
        pad[3] = y - .3
    elif kind == 'wide':
        pad[5] = 45
    elif kind in ('turned', 'mirrored', 'inner_mirror'):
        pad[5] = 22.5
    payload = json.dumps(meta).encode()
    points = [-2., y, -2., -2., y, 2., 2., y, 2., 2., y, -2.]
    if kind == 'nonfinite':
        points[3] = float('nan')
    indices = [0, 1, 2, 0, 2, 3]
    if kind in ('rotor', 'wide', 'body', 'turned', 'mirrored', 'inner_mirror'):
        # Beside the launch rather than directly above its centre. With 45°
        # yaw the wide fixture reaches the 308 mm cruiser alone. The 7-inch
        # sweep also reaches the old inner mirror, so place the yaw pair
        # farther out to keep the positive clearance case meaningful.
        x, z0, z1 = {'rotor': (.12, -.17, -.025), 'wide': (.23, -.02, .02),
                     'body': (.07, -.002, .002), 'inner_mirror': (.125, .038, .052),
                     'turned': (.19, -.064, -.05), 'mirrored': (.19, .05, .064)}[kind]
        points += [x, y, z0, x, y, z1, x, y+.21, z1, x, y+.21, z0]
        indices += [4, 5, 6, 4, 6, 7]
    if kind in ('indices', 'decoration'):
        indices[-1] = 15
    surface = b'iron'
    solid = 3 if kind == 'decoration' else len(indices)
    n = len(points)//3
    attributes = bytearray(n*36)
    if kind in ('normal', 'uv', 'color'):
        offset = {'normal': 0, 'uv': n*12, 'color': n*20}[kind]
        struct.pack_into('<f', attributes, offset, float('nan'))
    blob = (b'KFP3' + struct.pack('<I', len(payload)) + payload
            + struct.pack('<II', 1, len(surface)) + surface
            + struct.pack('<III', n, len(indices), 7 if kind == 'batch' else solid)
            + struct.pack(f'<{len(points)}f', *points) + attributes
            + struct.pack(f'<{len(indices)}i', *indices))
    if kind == 'short':
        return blob[:10]
    if kind == 'truncated':
        return blob[:-1]
    return blob + (b'x' if kind == 'extra' else b'')


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument('work', type=Path, help='Absolute external work directory from tools/build.py')
    params = cli.parse_args()
    work = params.work.resolve(strict=True)
    if not params.work.is_absolute() or work.name != 'work' or work.is_relative_to(ROOT):
        cli.error('Expected the local work directory outside the source tree')
    project = work / 'sim-bf'
    if (project / 'site/World.gd').read_bytes() != (ROOT / 'game/site/World.gd').read_bytes():
        cli.error('Refresh the imported project with tools/build.py before checking')
    godot = work / 'engine/Godot_v4.8-stable_win64_console.exe'
    script = Path(__file__).with_name('SiteSwap.gd').resolve()
    with tempfile.TemporaryDirectory(dir=work, prefix='site-swap-') as temp:
        folder = Path(temp)
        for name in ('start', 'finish', 'violet', 'short', 'meta', 'namespace', 'duplicate', 'marker', 'frame',
                     'empty', 'probe', 'unsupported', 'raised', 'blocked', 'batch', 'indices', 'nonfinite',
                     'decoration', 'extra', 'truncated', 'normal', 'uv', 'color', 'rotor', 'wide', 'body',
                     'turned', 'mirrored', 'inner_mirror'):
            (folder / (name + '.site')).write_bytes(fixture(name))
        env = dict(os.environ, KILN_SWAP_TESTS=temp, TEMP=temp, TMP=temp,
                   APPDATA=temp, LOCALAPPDATA=temp, HOME=temp, USERPROFILE=temp)
        env.pop('KILN_SHOTS', None)
        result = subprocess.run([godot, '--headless', '--path', project, '--log-file', folder / 'swap.log',
                                 '--script', script], cwd=folder, env=env, timeout=100, text=True,
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, encoding='utf8', errors='replace')
        print(result.stdout)
        if result.returncode or 'ERROR:' in result.stdout or 'SITE_SWAP' not in result.stdout or 'checks PASS' not in result.stdout:
            raise SystemExit('Map swap test failed')


if __name__ == '__main__':
    main()
