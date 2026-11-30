"""Package an existing Godot web export for Sites/Cloudflare static hosting.

Run build_web.ps1 first. Sites may apply its own HTTP compression, so the
engine is a .gz asset decoded by the loader, independently of HTTP headers.
"""
from pathlib import Path
import argparse
import gzip
import hashlib
import json
import shutil

root = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser()
parser.add_argument('--site-directory', default=str(root / '.web-tools/cratable-site'))
args = parser.parse_args()
site = Path(args.site_directory).resolve()
if not site.is_relative_to(root):
    raise SystemExit('Site directory must be inside this workspace.')
hosting = site / '.openai/hosting.json'
if not hosting.exists():
    raise SystemExit('Register the Site and persist its hosting manifest first.')
manifest = json.loads(hosting.read_text(encoding='utf-8'))
if not manifest.get('project_id') or manifest.get('static', {}).get('directory') != 'dist':
    raise SystemExit('Expected a registered static Site with directory dist.')
source = root / 'build/web'
dist = site / 'dist'
dist.mkdir(parents=True, exist_ok=True)
files = ['index.html', 'index.js', 'index.wasm', 'index.pck', 'index.png',
         'index.icon.png', 'index.apple-touch-icon.png',
         'index.audio.worklet.js', 'index.audio.position.worklet.js']
checks = {}
for name in files:
    data = (source / name).read_bytes()
    payload = gzip.compress(data, compresslevel=9, mtime=0) if name.endswith('.wasm') else data
    if len(payload) >= 25 * 1024 * 1024:
        raise SystemExit(f'{name} exceeds the static asset limit.')
    if name.endswith('.wasm') and gzip.decompress(payload) != data:
        raise SystemExit(f'Compression verification failed: {name}')
    (dist / (name + '.gz' if name.endswith('.wasm') else name)).write_bytes(payload)
    checks[name] = {'original_bytes': len(data), 'hosted_bytes': len(payload),
                   'sha256': hashlib.sha256(data).hexdigest()}
# Adapt only the pinned Godot preloader, never window.fetch or Supabase traffic.
js = (dist / 'index.js').read_text(encoding='utf-8')
start = js.index('\tfunction loadFetch(file, tracker, fileSize, raw) {')
end = js.index('\n\tfunction retry(', start)
original = js[start:end]
if original.count('return fetch(file).then(') != 1:
    raise SystemExit('Godot preloader changed; review the hosting adapter.')
adapted = original.replace('return fetch(file).then(function (response) {', '''const compressed = file.endsWith('.wasm');
		if (compressed && typeof DecompressionStream === 'undefined') {
			return Promise.reject(new Error('Please update Chrome, Edge, Firefox or Safari to play CratAble.'));
		}
		return fetch(compressed ? file + '.gz' : file).then(function (response) {''')
adapted = adapted.replace('const tr = getTrackedResponse(response, tracker[file]);', '''let tr = getTrackedResponse(response, tracker[file]);
			if (compressed) {
				tr = new Response(tr.body.pipeThrough(new DecompressionStream('gzip')), {
					headers: { 'Content-Type': 'application/wasm' }
				});
			}''')
(dist / 'index.js').write_text(js[:start] + adapted + js[end:], encoding='utf-8')
# Remove only the obsolete generated transport file from the first packaging.
obsolete = dist / 'index.wasm'
if obsolete.exists(): obsolete.unlink()
headers = '''/*
  Cache-Control: public, max-age=0, must-revalidate
  Referrer-Policy: strict-origin-when-cross-origin
  X-Content-Type-Options: nosniff
/index.wasm.gz
  Content-Type: application/gzip
/index.pck
  Content-Type: application/octet-stream
'''
(dist / '_headers').write_text(headers, encoding='utf-8')
(site / 'build-manifest.json').write_text(json.dumps(checks, indent=2) + '\n', encoding='utf-8')
(site / 'README.md').write_text('CratAble — production Godot web export.\n\n'
    'Source project: https://github.com/F1A-M0ND/CratAble\n'
    'Rebuild the app in that workspace with tools/build_web.ps1, then run '
    'tools/prepare_sites.py. Publish this directory using the Sites source workflow.\n'
    'The engine is a .wasm.gz asset decoded by the pinned Godot loader adapter.\n'
    'Supabase Auth, Storage and Realtime are accessed directly by the game using '
    'the publishable key and existing row-level permissions.\n', encoding='utf-8')
shutil.copy2(__file__, site / 'prepare-from-project.py')
print(json.dumps({'site': str(site), 'files': len(files), 'bytes': sum(c['hosted_bytes'] for c in checks.values()),
                  'wasm': checks['index.wasm'], 'pck': checks['index.pck']}, indent=2))
