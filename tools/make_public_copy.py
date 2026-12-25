"""Copies the source, without its history, for the public repository, and the
public web page into its docs folder:   python tools/make_public_copy.py OWNER

Writes to build/public. OWNER is the GitHub account it will be published under.
Publishing it is a separate step, done by hand.
"""
import os, re, shutil, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, 'build', 'public')
owner = sys.argv[1]
assert re.fullmatch(r'[A-Za-z0-9-]+', owner)

# Only new files are written here; the .git folder of an earlier copy is kept.
os.makedirs(OUT, exist_ok=True)
for name in os.listdir(OUT):
    if name != '.git':
        path = os.path.join(OUT, name)
        shutil.rmtree(path) if os.path.isdir(path) else os.remove(path)

files = subprocess.run(['git', 'ls-files', '-co', '--exclude-standard', '-z'], cwd=ROOT, capture_output=True, check=True)
count = 0
for name in filter(None, files.stdout.decode().split('\0')):
    if name.startswith('docs/') or not os.path.exists(os.path.join(ROOT, name)):
        continue  # docs/ here holds early design sketches
    assert not name.lower().endswith(('.kdbx', '.pem', '.env')), name
    os.makedirs(os.path.dirname(os.path.join(OUT, name)), exist_ok=True)
    shutil.copy(os.path.join(ROOT, name), os.path.join(OUT, name))
    count += 1

site = os.path.join(OUT, 'docs')
os.makedirs(site)
for page in ('index.html', 'privacy.html'):
    text = open(os.path.join(ROOT, 'store', page), encoding='utf-8').read().replace('@OWNER@', owner)
    open(os.path.join(site, page), 'w', encoding='utf-8', newline='\n').write(text)
shutil.copy(os.path.join(ROOT, 'assets', 'app_icon.png'), os.path.join(site, 'icon.png'))
open(os.path.join(site, '.nojekyll'), 'w').close()
workflows = os.path.join(OUT, '.github', 'workflows')
os.makedirs(workflows)
shutil.copy(os.path.join(ROOT, 'store', 'publish-release.yml'), workflows)
print(f'{count} files and the web page are in {OUT}')
