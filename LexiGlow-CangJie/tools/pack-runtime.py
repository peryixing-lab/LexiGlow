"""Copy only the Cangjie SDK libraries required by the two native modules."""
from pathlib import Path
import re
import shutil
import subprocess
import sys

readelf, runtime, output = map(Path, sys.argv[1:])
pending = [output / 'liblexiglow.so', output / 'liblexicore.so']
seen = set()
while pending:
    module = pending.pop()
    if module.name in seen:
        continue
    seen.add(module.name)
    info = subprocess.check_output([str(readelf), '-d', str(module)], text=True)
    for name in re.findall(r'\(NEEDED\).*?\[([^\]]+)\]', info):
        if name in seen:
            continue
        source = runtime / name
        if source.is_file():
            shutil.copyfile(source, output / name)
            pending.append(output / name)
        elif name.startswith(('libcangjie', 'libboundscheck', 'libpcre2')):
            raise SystemExit('Missing SDK dependency: ' + name)
print('ARM64', ', '.join(sorted(seen)))
