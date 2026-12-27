import glob
import os
import re
import sys

SOURCE_DIR = 'Source'
headers = sorted(glob.glob(os.path.join(SOURCE_DIR, '*.h')))
impls = sorted(glob.glob(os.path.join(SOURCE_DIR, '*.m')) + glob.glob(os.path.join(SOURCE_DIR, '*.c')))
all_files = headers + impls

def read(path):
    with open(path, 'r', encoding='utf-8', errors='replace') as f:
        return f.read()

texts = {p: read(p) for p in all_files}
all_code = '\n'.join(texts.values())
errors = []

# 1. Verify local imports / includes resolve.
for path, text in texts.items():
    for inc in re.findall(r'^\s*#(?:import|include)\s+"([^"]+)"', text, re.M):
        if not os.path.exists(os.path.join(SOURCE_DIR, os.path.basename(inc))) and not os.path.exists(inc):
            errors.append(f'{path}: missing local header "{inc}"')

# 2. Verify locally-defined @selector(...) references have matching method definitions.
selectors = set(re.findall(r'@selector\(([a-zA-Z0-9_:]+)\)', all_code))
method_defs = set()
for text in texts.values():
    lines = text.splitlines()
    i = 0
    while i < len(lines):
        if re.match(r'\s*[-+]\s*\(', lines[i]):
            signature = lines[i]
            j = i + 1
            while '{' not in signature and ';' not in signature and j < len(lines) and j < i + 12:
                signature += ' ' + lines[j]
                j += 1
            head = signature.split('{')[0].split(';')[0]
            head = re.sub(r'^\s*[-+]\s*\([^)]*\)\s*', '', head)
            head = re.sub(r'\([^)]*\)\s*[a-zA-Z0-9_]*', '', head)
            sel = ''.join(ch for ch in head if ch.isalnum() or ch in '_:')
            if sel:
                method_defs.add(sel)
            i = j if j > i + 1 else i + 1
        else:
            i += 1

custom_prefixes = ('lsp_', 'ls_', 'handle', 'joystick', 'routeSimulator', 'documentPicker',
                   'performAccessibility', 'textField', 'searchBar', 'mapView', 'tableView',
                   'completer', 'gestureRecognizer', 'showSimpleAlert')
for sel in sorted(selectors):
    if sel.startswith(custom_prefixes) and sel not in method_defs:
        errors.append(f'Missing method definition for @selector({sel})')

# 3. Verify category implementations have declarations and no duplicate category methods.
iface_categories = set()
impl_categories = {}
for path, text in texts.items():
    for m in re.finditer(r'@interface\s+([A-Za-z0-9_]+)\s*\(([A-Za-z0-9_]+)\)', text):
        iface_categories.add((m.group(1), m.group(2)))
    for m in re.finditer(r'@implementation\s+([A-Za-z0-9_]+)\s*\(([A-Za-z0-9_]+)\)', text):
        impl_categories[(m.group(1), m.group(2))] = path
for key, path in impl_categories.items():
    if key not in iface_categories:
        errors.append(f'{path}: category implementation {key[0]}({key[1]}) has no @interface declaration')

cat_methods = {}
for path, text in texts.items():
    m = re.search(r'@implementation\s+([A-Za-z0-9_]+)\s*\(([A-Za-z0-9_]+)\)', text)
    if not m:
        continue
    cls, cat = m.group(1), m.group(2)
    for line in text.splitlines():
        dm = re.match(r'\s*[-+]\s*\([^)]+\)\s*([a-zA-Z0-9_:]+)', line)
        if dm:
            key = (cls, dm.group(1))
            cat_methods.setdefault(key, []).append(f'{cls}({cat}) in {path}')
for key, owners in cat_methods.items():
    if len(owners) > 1 and len(set(owners)) > 1:
        errors.append(f'Duplicate implementation of {key[0]} {key[1]}: {", ".join(owners)}')

# 4. Verify Makefile and CI build list cover exactly the implementation files.
impl_names = {os.path.basename(p) for p in impls}
makefile = read('Makefile')
make_files = set(re.findall(r'Source/([A-Za-z0-9_+.-]+\.[cm])', makefile))
workflow_path = os.path.join('.github', 'workflows', 'build.yml')
if not os.path.exists(workflow_path):
    workflow_path = os.path.join('.github', 'workflows', 'build-release.yml')
workflow = read(workflow_path)
ci_files = set(re.findall(r'Source/([A-Za-z0-9_+.-]+\.[cm])', workflow))
for name in sorted(impl_names - make_files):
    errors.append(f'Makefile is missing Source/{name}')
for name in sorted(make_files - impl_names):
    errors.append(f'Makefile lists nonexistent Source/{name}')
for name in sorted(impl_names - ci_files):
    errors.append(f'CI workflow is missing Source/{name}')
for name in sorted(ci_files - impl_names):
    errors.append(f'CI workflow lists nonexistent Source/{name}')

print(f'Checked {len(all_files)} files, {len(selectors)} selectors, {len(make_files)} Makefile sources, {len(iface_categories)} category interfaces.')
if errors:
    print('SEMANTIC ERRORS:')
    for err in errors:
        print('  -', err)
    sys.exit(1)
print('SUCCESS: All semantic, category, selector and build-list checks passed!')
