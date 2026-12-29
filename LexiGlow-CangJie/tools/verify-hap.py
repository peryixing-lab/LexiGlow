"""Verify the ABI exports in the HAP after Hvigor strips native libraries."""
import json
import os
import re
from pathlib import Path
import subprocess
import sys
import tempfile
from zipfile import ZipFile

root = Path(__file__).resolve().parents[1]
sdk = Path(os.getenv('DEVECO_SDK_HOME', '/Applications/DevEco-Studio.app/Contents/sdk'))
nm = sdk / 'default/openharmony/native/llvm/bin/llvm-nm'
hap = Path(sys.argv[1]) if len(sys.argv) > 1 else root / 'entry/build/default/outputs/default/entry-default-unsigned.hap'
prefix = 'libs/arm64-v8a/'
with ZipFile(hap) as archive, tempfile.TemporaryDirectory() as tmp:
    bundle = json.loads(archive.read('module.json'))['app']['bundleName']
    if bundle != 'com.lovexjy.lexiglow':
        raise ValueError('Unexpected app identifier: ' + bundle)
    expected = {prefix + p.name for p in (root / 'entry/libs/arm64-v8a').glob('*.so*')}
    expected.update(prefix + p for p in ('liblexicore.so', 'liblexiglow.so'))
    missing = expected.difference(archive.namelist())
    if missing:
        raise ValueError('Missing libraries: ' + ', '.join(missing))
    # Reject bundling system Cangjie runtime libraries (their NEEDED libc++.so
    # cannot be resolved inside the app's default linker namespace on HarmonyOS).
    forbidden = {p for p in archive.namelist() if p.startswith(prefix) and (
        Path(p).name.startswith(('libcangjie-', 'libboundscheck', 'libpcre2')) or Path(p).name == 'libc++.so')}
    if forbidden:
        raise ValueError('Must not bundle system cjsdk libraries: ' + ', '.join(sorted(forbidden)))
    native = sdk / 'default/openharmony/native'
    sysroot_lib = native / 'sysroot/usr/lib/aarch64-linux-ohos'
    # System cjsdk libraries live in /system/lib64/platformsdk/cjsdk on API 26+.
    cjsdk_prefixes = ('libcangjie-', 'libohos.ark_interop', 'libboundscheck.so', 'libpcre2-')
    for entry in expected:
        binary = Path(tmp) / Path(entry).name
        binary.write_bytes(archive.read(entry))
        info = subprocess.check_output([str(nm.with_name('llvm-readelf')), '-h', '-d', str(binary)], text=True)
        if not re.search(r'Machine:\s+AArch64', info):
            raise ValueError('Unexpected architecture: ' + entry)
        for dep in re.findall(r'\(NEEDED\).*?\[([^\]]+)\]', info):
            if (prefix + dep not in expected
                    and not (sysroot_lib / dep).is_file()
                    and not dep.startswith(cjsdk_prefixes)):
                raise ValueError(f'{entry} requires missing dependency {dep}')

    def symbols(library):
        binary = Path(tmp) / library
        info = subprocess.check_output([str(nm), '-D', str(binary)], text=True)
        return {line.split()[-1].split('@')[0] for line in info.splitlines() if line.strip()}
    endpoints = {'lg_' + name for name in (
        'clock', 'answer', 'advance', 'review', 'strength', 'interval', 'band', 'quota', 'plan', 'session',
        'docx', 'history', 'backup_index', 'transform', 'progress', 'exam', 'candidates', 'practice')}
    for name, required in [
        ('liblexicore.so', endpoints),
        ('liblexiglow.so', {'lexiglow_register_ohos', '_CJMetadataStart'})
    ]:
        missing = required - symbols(name)
        if missing:
            raise ValueError(f'{name} lacks {sorted(missing)}')
    for path in ('wordbooks/catalog.json', 'dictionary/lookup-v1.json', 'licenses/Cangjie-1.2.1.txt', 'licenses/Cangjie-SDK-notices.docx'):
        relative = 'resources/rawfile/' + path
        if archive.read(relative) != (root / 'entry/src/main' / relative).read_bytes():
            raise ValueError('Mismatched asset: ' + path)
    print(f'PASS {bundle}, {len(expected)} ARM64 libraries, {len(endpoints)} Cangjie exports')
