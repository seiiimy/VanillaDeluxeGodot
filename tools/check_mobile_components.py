"""Host-side ABI and importer checks for the common mobile objects, with private local inputs."""
import ctypes as c
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

core = Path(__file__).resolve().parents[1] / 'core'
source, archive, expected = map(Path, sys.argv[1:4])
original = source.read_bytes()
patch = archive.read_bytes()
wanted = hashlib.sha256(expected.read_bytes()).hexdigest()
assert wanted == '85ebd2cefe2eb56ae1b97bbcc562025bff0dcbe4073a4140a92f919b87fe09f6'
tmp = tempfile.TemporaryDirectory()
lib = Path(tmp.name) / ('components.dll' if os.name == "nt" else 'components.dylib')
cc = shutil.which('clang++', path=os.environ.get("CORE_CLANG"))
flags = ['-fuse-ld=lld', '-fms-runtime-lib=static'] if os.name == 'nt' else []
if os.name == "nt":
    flags += ['-Wl,/export:' + s for s in ('vd_apply_patch', 'vd_cart_tick', 'vd_story_begin', 'vd_story_credit',
                                           'vd_audio_probe', 'vd_math_probe')]
flags += ['-DVD_MOBILE_CORE', '-DVD_PORTABLE_SIMD', 'hw/gfx2d.cpp', '-Ihw', '-Igame/include']
flags.extend('-I' + str(d) for d in sorted((core/'game/libs').rglob('include')))
flags.extend(sorted((core/'game/libs/NitroSDK/fx/src').glob('*.c')))
result = subprocess.run([cc, '-shared', '-std=c++17', '-O2', '-x', 'c++', 'ios/components.cpp',
                         'ios/hardware.cpp', 'ios/audio_memory.cpp', 'hw/snd_spu.cpp', 'ios/check_host.cpp',
                         'ext/lzma/LzmaDec.c', 'ext/lzma/Lzma2Dec.c', *flags, '-o', lib],
                        cwd=core, capture_output=True, creationflags=0x08004000 if os.name == 'nt' else 0)
if result.returncode:
    sys.exit(result.stderr.decode(errors='replace')[-1800:])
api = c.CDLL(str(lib))
if os.name == 'nt':
    import atexit
    import _ctypes
    atexit.register(_ctypes.FreeLibrary, api._handle)
probe = api.vd_math_probe()
assert probe == 0, f'memory, screens or fixed-point math failed at {probe}'
assert api.vd_audio_probe() == 0, 'audio address or mixer check failed'
print('Passed native 64-bit memory, dual screens, fixed-point math and memory-backed audio checks')
p = c.c_void_p
u = c.c_uint32
apply = api.vd_apply_patch
apply.argtypes, apply.restype = [p,u,p,u,p,u], u
def decode(data, dest=None, room=0):
    return apply(original, len(original), data, len(data), dest, room)
assert decode(patch[:-1]) == 0
n = decode(patch)
assert n == expected.stat().st_size
out = c.create_string_buffer(n)
assert decode(patch, out, n-1) == 0
assert decode(patch, out, n) == n and hashlib.sha256(out).hexdigest() == wanted
print('Matched player-supplied data', n, wanted)
step = api.vd_cart_tick
step.argtypes, step.restype = [p,u,u,u], u
state = (c.c_ubyte * 4)()
for seat in range(4):
    assert step(state, 15, 15, 3) == 1 << seat
    assert step(state, 1 << seat, 15, 0) == 0
    assert step(state, 15 ^ (1 << seat), 15, 0) == 16
    assert step(state, 0, 15, 0) == 0
    assert state[1] == 1 << seat
save = (c.c_ubyte * 8192)()
api.vd_story_begin.argtypes = [p,u]
api.vd_story_credit.argtypes = [p,u,u,u,u,u]
api.vd_story_begin(save, 8)
assert not any(save)
api.vd_story_begin(save, len(save))
for bit in (1,2,4,2):
    api.vd_story_credit(save,len(save),5,3,bit,int(bit == 1))
assert save[2304+8+5*25+3] == 31 and not any(save[:2304])
print('Passed four-seat handoff, jump shortening, bounded save and replay credit on host')
if os.name == 'nt':
    atexit.unregister(_ctypes.FreeLibrary)
    _ctypes.FreeLibrary(api._handle)
tmp.cleanup()
