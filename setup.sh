#!/bin/bash
# Update: navy header, white app icon
set -euo pipefail
python3 -m venv /tmp/venv && /tmp/venv/bin/pip -q install pillow resvg_py
cat > /tmp/mark.svg <<'SVG'
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 367 371"><g fill="#2a2d4c"><path d="M331 293.1A183.5 183.5 0 1 0 285 336.9L257 307.8A144 144 0 1 1 302 265.8Z"/><path d="M268.5 248L364 343.5L337 371L241.5 275Z"/><circle cx="182" cy="184" r="92.3"/></g><path fill="#fff" d="M136 105.5L172 140.5Q183 151 194 140.5L231.5 106Q239 110.5 244 116L223 138.5C211 152 207 170 210 188L226 264.5Q218 270 210 272L186.5 214Q183 207 179 214L151 270.5Q142 267 135 262.5L155 188C159 170 156 153 145 140.5L121 115Q127 109 136 105.5Z"/><circle fill="#fff" cx="182.5" cy="115.5" r="16.3"/></svg>
SVG
/tmp/venv/bin/python - <<'PY'
import io, resvg_py
from PIL import Image
def edit(path, pairs):
    s = open(path, encoding='utf-8').read()
    for a, b in pairs:
        assert s.count(a) == 1, (path, a, s.count(a))
        s = s.replace(a, b)
    open(path, 'w', encoding='utf-8').write(s)
edit('style.css', [
 ('.hero { background: var(--main); color: var(--ink);', '.hero { background: var(--ink); color: #fff;'),
 ('height: auto; margin-bottom: 22px; }', 'height: auto; margin-bottom: 22px; filter: brightness(0) invert(1); }'),
 ('.hero p { color: var(--ink); }', '.hero p { color: #fff; }'),
 ('font-weight: 400; color: var(--ink); font-variant', 'font-weight: 400; color: #fff; font-variant')])
edit('index.html', [('content="#ff932c"', 'content="#2a2d4c"')])
edit('manifest.webmanifest', [('#ff932c', '#2a2d4c')])
edit('sw.js', [('face-attendance-v3', 'face-attendance-v4')])
mark = Image.open(io.BytesIO(bytes(resvg_py.svg_to_bytes(svg_path='/tmp/mark.svg', height=1200)))).convert('RGBA')
im = Image.new('RGBA', (2048, 2048), '#ffffff')
im.alpha_composite(mark, ((2048 - mark.width) // 2, 424))
for n in (192, 512): im.convert('RGB').resize((n, n), Image.LANCZOS).save(f'icon-{n}.png')
PY
rm -f setup.sh
