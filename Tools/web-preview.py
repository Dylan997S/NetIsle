"""Pack a fully offline, single-file app. --showcase isolates the public demo from real inventories."""
from argparse import ArgumentParser
from base64 import b64encode
from hashlib import sha256
from pathlib import Path
import json

src = Path(__file__).resolve().parents[1] / 'Web'
ap = ArgumentParser(description=__doc__)
ap.add_argument('output', nargs='?', type=Path, default=src.parent / 'Delivery' / 'NetIsle-Demo.html')
ap.add_argument('language', nargs='?', choices=('system','en','zh-Hans'), default='system')
ap.add_argument('--showcase', action='store_true', help='Use only sample data and hide import and export controls')
opts = ap.parse_args()
html = (src/'index.html').read_text(encoding='utf-8')
attrs = 'lang="' + ('en' if opts.language == 'en' else 'zh-Hans') + '"'
attrs += ' data-start-language="' + opts.language + '"'
if opts.showcase:
    attrs += ' data-showcase="true"'
    html = html.replace('<input id="importer" type="file" accept=".json,application/json" hidden>', '')
html = html.replace('<html lang="zh-Hans">', '<html '+attrs+'>')

# Never scoop up unrelated files from a local assets directory.
assets = {}
for names, ext, mime in [
    ('harbor morning aurora','jpg','image/jpeg'),
    ('netisle','svg','image/svg+xml'),
    ('hub laptop mac monitor nas other router server tower','png','image/png'),
    ('switch confirm','wav','audio/wav'),
]:
    for name in names.split():
        item = src/'assets'/(name+'.'+ext)
        assert not item.is_symlink()
        assets[name] = 'data:' + mime + ';base64,' + b64encode(item.read_bytes()).decode('ascii')
css = (src/'style.css').read_text(encoding='utf-8')
for name in ('harbor', 'morning', 'aurora'):
    css = css.replace('assets/'+name+'.jpg', assets.pop(name))
html = html.replace('href="assets/netisle.svg"', 'href="'+assets['netisle']+'"')
html = html.replace('<link rel="stylesheet" href="style.css">', '<style>'+css+'</style>')
code = '\nwindow.ISLE_ASSETS='+json.dumps(assets,separators=(',',':'))+';\n'
for name in ['i18n','core','icons','effects','app']:
    html = html.replace('<script defer src="'+name+'.js"></script>', '')
    code += (src/(name+'.js')).read_text(encoding='utf-8')+'\n'
assert '</script>' not in code.lower()
digest = b64encode(sha256(code.encode('utf-8')).digest()).decode('ascii')
policy = (
    "default-src 'none'; connect-src 'none'; img-src data:; style-src 'unsafe-inline'; "
    "script-src 'sha256-" + digest + "'; base-uri 'none'; form-action 'none'; object-src 'none'"
)
html = html.replace('<title>', '<meta http-equiv="Content-Security-Policy" content="'+policy+'">\n<title>')
html = html.replace('</body>', '<script>'+code+'</script></body>')
out = opts.output
out.parent.mkdir(parents=True, exist_ok=True)
out.write_bytes(html.encode('utf-8'))
print(out.name, out.stat().st_size)
