#!/bin/bash
# Update: white scan screen, brand colors, company logo, app icon
set -euo pipefail
python3 -m venv /tmp/venv && /tmp/venv/bin/pip -q install pillow resvg_py

cat > logo.svg <<'SVG'
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 5610 377" fill="#2a2d4c"><path transform="matrix(1 0 0 -1 0 377)" d="M4073 376 c-127 -12 -205 -148 -152 -264 62 -134 247 -147 327 -24 10 14 24 47 24 55 l0 1 -20 0 -19 0 -4 -10 c-31 -76 -121 -112 -195 -80 -78 35 -112 126 -74 201 20 41 58 70 103 80 l11 2 18 0 c62 1 118 -39 139 -98 l2 -7 21 0 20 0 -2 7 c-24 88 -108 146 -199 137z M520 190 l0 -187 20 0 20 0 0 133 1 133 61 -133 62 -133 15 0 15 0 62 133 c34 73 63 133 63 134 1 0 1 -60 1 -133 l0 -134 20 0 19 0 0 187 0 186 -17 0 -17 0 -73 -155 c-40 -85 -73 -155 -73 -154 -1 0 -33 70 -73 155 l-72 154 -17 0 -17 0 0 -186z M1188 374 c0 -1 -37 -85 -81 -185 -44 -100 -80 -183 -81 -184 l0 -2 21 0 21 1 25 56 c13 31 25 57 25 58 1 1 19 1 86 1 l86 0 25 -58 25 -58 21 0 c12 0 21 0 21 1 0 0 -37 84 -81 186 l-82 186 -15 0 -15 0 -1 -2z m50 -139 l34 -76 -68 -1 c-37 0 -67 0 -68 0 0 1 67 154 68 154 0 0 16 -35 34 -77z M1528 190 l0 -187 20 0 19 0 0 79 c0 51 0 78 1 78 1 0 41 -36 89 -79 l88 -78 29 0 29 1 -94 83 -94 84 39 0 40 1 6 1 c102 27 105 172 3 200 l-8 2 -84 1 -83 0 0 -186z m166 144 c40 -15 56 -55 38 -90 -8 -15 -21 -26 -38 -32 l-7 -2 -60 0 -59 0 -1 63 0 64 61 0 61 -1 5 -2z M1949 190 l0 -187 20 0 19 0 0 79 0 80 9 8 8 9 88 -88 89 -88 27 0 27 0 -81 81 c-44 45 -90 91 -101 102 l-20 21 83 84 84 85 -27 0 -27 0 -80 -79 -79 -79 0 79 0 79 -19 0 -20 0 0 -186z M2382 190 l0 -187 123 0 122 0 0 20 0 19 -103 0 -103 0 0 64 0 64 76 0 75 0 0 20 0 19 -75 0 -76 0 0 64 0 64 103 0 103 0 0 20 0 19 -122 0 -123 0 0 -186z M2773 357 l0 -20 60 0 60 0 0 -167 0 -167 20 0 19 0 0 167 0 167 60 0 60 0 0 20 0 19 -139 0 -140 0 0 -19z M3198 357 l0 -20 110 0 c60 0 109 0 109 -1 0 0 -49 -68 -109 -152 l-110 -151 0 -16 0 -15 93 0 c51 1 114 1 138 1 l45 0 0 20 0 19 -110 0 c-67 0 -110 0 -110 1 0 0 49 69 110 153 l110 152 0 14 0 14 -138 0 -138 0 0 -19z M4590 375 c-72 -4 -138 -55 -161 -125 -36 -107 29 -219 139 -241 l12 -2 25 0 25 0 10 2 c140 30 196 196 103 304 -30 34 -79 59 -122 62 -5 0 -12 0 -14 0 -2 0 -10 0 -17 0z m29 -39 c62 -7 114 -53 128 -115 l3 -10 0 -20 c0 -59 -30 -106 -83 -133 -89 -44 -196 16 -208 116 -11 91 68 172 160 162z M4934 190 l0 -187 20 0 20 0 0 79 1 78 88 -78 88 -79 29 0 c17 0 29 0 29 1 -1 0 -43 38 -95 84 l-93 83 39 0 40 1 8 2 c35 9 63 37 73 73 l3 8 -1 19 0 20 -2 8 c-10 33 -34 58 -65 69 -15 5 -16 5 -102 5 l-80 0 0 -186z m162 145 c17 -3 34 -17 42 -32 19 -37 0 -80 -40 -92 l-5 -1 -60 -1 -59 0 0 64 0 64 58 0 58 0 6 -2z M5355 190 l0 -186 20 0 19 0 0 83 0 83 55 0 c59 0 74 1 86 4 35 9 62 37 72 73 l2 8 0 19 0 19 -2 8 c-12 38 -41 65 -78 73 l-9 2 -83 0 -82 0 0 -186z m174 143 c57 -22 56 -101 -2 -121 l-8 -2 -62 0 -62 0 -1 63 0 64 63 0 64 0 8 -4z M158 368 c-125 -17 -196 -153 -137 -266 48 -94 171 -128 258 -72 l6 4 -14 14 -14 15 -10 -5 c-44 -23 -100 -20 -142 8 -61 40 -83 120 -51 185 39 77 137 104 209 55 64 -42 83 -128 43 -194 l-4 -7 14 -14 c7 -8 14 -14 14 -14 3 0 22 35 27 52 43 129 -64 258 -199 239z M167 277 c-12 -2 -32 -10 -32 -12 1 -2 40 -38 43 -40 2 -1 5 -1 7 0 l4 0 21 19 c11 10 21 19 21 20 1 1 -15 9 -23 11 l-8 2 -15 1 c-9 0 -17 0 -18 -1z m22 -7 c10 -5 13 -18 4 -26 -14 -15 -35 5 -23 21 5 6 12 8 19 5z M114 249 c-37 -41 -29 -108 16 -138 5 -4 4 -7 16 37 16 58 15 62 -11 93 l-14 15 -7 -7z M236 246 c-31 -34 -32 -40 -18 -103 4 -20 8 -36 8 -37 1 -1 12 7 20 14 17 17 27 38 28 63 l0 13 -2 9 c-3 17 -11 32 -22 45 -6 6 -5 7 -14 -4z M179 158 c-2 -3 -27 -55 -27 -57 -2 -6 52 -8 57 -2 1 0 -21 56 -23 60 -2 2 -6 1 -7 -1z M254 108 l-13 -13 47 -48 c26 -26 48 -47 49 -47 0 0 7 6 14 14 l13 13 -47 48 c-26 26 -48 47 -49 47 0 0 -7 -6 -14 -14z"/></svg>
SVG
cat > /tmp/mark.svg <<'SVG'
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 367 371"><g fill="#2a2d4c"><path d="M331 293.1A183.5 183.5 0 1 0 285 336.9L257 307.8A144 144 0 1 1 302 265.8Z"/><path d="M268.5 248L364 343.5L337 371L241.5 275Z"/><circle cx="182" cy="184" r="92.3"/></g><path fill="#fff" d="M136 105.5L172 140.5Q183 151 194 140.5L231.5 106Q239 110.5 244 116L223 138.5C211 152 207 170 210 188L226 264.5Q218 270 210 272L186.5 214Q183 207 179 214L151 270.5Q142 267 135 262.5L155 188C159 170 156 153 145 140.5L121 115Q127 109 136 105.5Z"/><circle fill="#fff" cx="182.5" cy="115.5" r="16.3"/></svg>
SVG

/tmp/venv/bin/python - <<'PY'
import re
def edit(path, pairs):
    s = open(path, encoding='utf-8').read()
    for a, b in pairs:
        assert s.count(a) == 1, (path, a, s.count(a))
        s = s.replace(a, b)
    open(path, 'w', encoding='utf-8').write(s)

edit('style.css', [
 ('--ink: #17332b; --ground: #f3f5f1; --paper: #ffffff; --muted: #55685f; --line: #c9d2cb;',
  '--main: #ff932c; --ink: #2a2d4c; --ground: #f7f7fb; --paper: #ffffff; --muted: #5d6079; --line: #d9dbe6;'),
 ('--in: #0a6b4a; --out: #a63f14; --err: #a3231b;', '--err: #a3231b;'),
 ('.hero { background: var(--ink); color: #fff;', '.hero { background: var(--main); color: var(--ink);'),
 ('.hero h1 {', '.logo { display: block; width: 100%; max-width: 300px; height: auto; margin-bottom: 22px; }\n.hero h1 {'),
 ('.hero p { color: #d5e2da; }', '.hero p { color: var(--ink); }'),
 ('font-weight: 300; color: #fff; font-variant', 'font-weight: 400; color: var(--ink); font-variant'),
 ('.hero.in { background: var(--in); } .hero.out { background: var(--out); }', '.hero.out { background: var(--ink); color: #fff; }'),
 ('.hero.in p, .hero.out p { color: #fff; }', '.hero.out p { color: #fff; }'),
 ('border: 1px solid #7d8f85;', 'border: 1px solid #8a8da6;'),
 ('accent-color: var(--in);', 'accent-color: var(--ink);'),
 ('.primary { background: var(--ink); color: #fff; }', '.primary { background: var(--main); color: var(--ink); }'),
 ('min-height: 84px; font-size: 24px; color: #fff; }', 'min-height: 84px; font-size: 24px; }'),
 ('.in.btn { background: var(--in); } .out.btn { background: var(--out); }',
  '.in.btn { background: var(--main); color: var(--ink); } .out.btn { background: var(--ink); color: #fff; }'),
 ('outline: 3px solid #d99a1c;', 'outline: 3px solid #5b63c9;'),
 ('.dark { background: #0c1a16; color: #fff; }',
  '/* Puti ang scan screen para magsilbing ilaw ang phone */\n.dark { background: #fff; color: #000; }'),
 ('border: 5px solid #fff; box-shadow: 0 0 0 100vmax rgba(12, 26, 22, .72);', 'border: 5px solid #000; box-shadow: 0 0 0 100vmax #fff;'),
 ('.oval.good { border-color: #4fd39c; }', '.oval.good { border-color: #0a9a62; }')])

edit('app.js', [
 ("'Isang mukha lang dapat ang nasa camera.' : 'Ilagay",
  "'Isang mukha lang dapat ang nasa camera.' : tooDark() ? 'Masyadong madilim. Itodo ang brightness ng phone at lumapit.' : 'Ilagay"),
 ('/** 0.5 = nakaharap;', '''/** Sinusukat ang liwanag sa gitna ng camera (0 hanggang 255) */
const probe = document.createElement('canvas').getContext('2d', { willReadFrequently: true });
function tooDark() {
  const w = video.videoWidth, h = video.videoHeight;
  probe.drawImage(video, w * 0.25, h * 0.2, w * 0.5, h * 0.6, 0, 0, 24, 24);
  const px = probe.getImageData(0, 0, 24, 24).data;
  let sum = 0;
  for (let i = 0; i < px.length; i += 4) sum += px[i] * 0.299 + px[i + 1] * 0.587 + px[i + 2] * 0.114;
  return sum / 576 < 50;
}

/** 0.5 = nakaharap;''')])

edit('index.html', [
 ('content="#17332b"', 'content="#ff932c"'),
 ('<p class="company" data-company></p>', '<img class="logo" src="logo.svg" alt="QMarketz Corp" width="5610" height="377">'),
 ('    <p class="company" id="homeEmp"></p>', '    <img class="logo" src="logo.svg" alt="QMarketz Corp" width="5610" height="377">\n    <p class="company" id="homeEmp"></p>')])
edit('sw.js', [('face-attendance-v1', 'face-attendance-v2'), ("'icon-512.png',\n", "'icon-512.png', 'logo.svg',\n")])
edit('manifest.webmanifest', [('#f3f5f1', '#f7f7fb'), ('#17332b', '#ff932c')])

import io, resvg_py
from PIL import Image
mark = Image.open(io.BytesIO(bytes(resvg_py.svg_to_bytes(svg_path='/tmp/mark.svg', height=1080)))).convert('RGBA')
im = Image.new('RGBA', (2048, 2048), '#ff932c')
im.alpha_composite(mark, ((2048 - mark.width) // 2, 484))
for n in (192, 512): im.convert('RGB').resize((n, n), Image.LANCZOS).save(f'icon-{n}.png')
PY
rm -f setup.sh
