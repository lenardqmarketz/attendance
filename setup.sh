#!/bin/bash
# Isang beses lang tumatakbo: gumagawa ng app files at kumukuha ng face models.
set -euo pipefail
mkdir -p lib models

cat > config.js <<'EOF_FILE'
// I-edit ang file na ito bago i-upload.
window.APP_CONFIG = {
  // Web app URL mula sa Apps Script (Deploy > New deployment). Nagtatapos sa /exec
  API_URL: 'PASTE_WEB_APP_URL_HERE',
  APP_NAME: 'Face Attendance',
  COMPANY: 'QMarketz Corp',
  // Sino ang kokontakin tungkol sa data privacy (HR o DPO)
  PRIVACY_CONTACT: 'HR Department'
};
EOF_FILE

cat > manifest.webmanifest <<'EOF_FILE'
{
  "name": "Face Attendance",
  "short_name": "Attendance",
  "start_url": "./",
  "scope": "./",
  "display": "standalone",
  "orientation": "portrait",
  "background_color": "#f3f5f1",
  "theme_color": "#17332b",
  "icons": [
    { "src": "icon-192.png", "sizes": "192x192", "type": "image/png" },
    { "src": "icon-512.png", "sizes": "512x512", "type": "image/png" },
    { "src": "icon-512.png", "sizes": "512x512", "type": "image/png", "purpose": "maskable" }
  ]
}
EOF_FILE

cat > sw.js <<'EOF_FILE'
// Palitan ang version number kapag may binago sa lib/ o models/.
const CACHE = 'face-attendance-v1';
const FILES = [
  './', 'index.html', 'style.css', 'app.js', 'config.js', 'manifest.webmanifest', 'icon-192.png', 'icon-512.png',
  'lib/face-api.js',
  'models/tiny_face_detector_model-weights_manifest.json', 'models/tiny_face_detector_model.bin',
  'models/face_landmark_68_model-weights_manifest.json', 'models/face_landmark_68_model.bin',
  'models/face_recognition_model-weights_manifest.json', 'models/face_recognition_model.bin'
];

self.addEventListener('install', e => {
  e.waitUntil(caches.open(CACHE).then(c => c.addAll(FILES)).then(() => self.skipWaiting()));
});

self.addEventListener('activate', e => {
  e.waitUntil(caches.keys()
    .then(keys => Promise.all(keys.filter(k => k.startsWith('face-attendance-') && k !== CACHE).map(k => caches.delete(k))))
    .then(() => self.clients.claim()));
});

self.addEventListener('fetch', e => {
  const url = new URL(e.request.url);
  if (e.request.method !== 'GET' || url.origin !== location.origin) return;
  const heavy = /\/(lib|models)\//.test(url.pathname);
  e.respondWith(heavy ? cacheFirst(e.request) : networkFirst(e.request));
});

async function cacheFirst(req) {
  return (await caches.match(req)) || fetch(req);
}

async function networkFirst(req) {
  try {
    const res = await fetch(req);
    if (res.ok) (await caches.open(CACHE)).put(req, res.clone());
    return res;
  } catch (err) {
    const hit = await caches.match(req, { ignoreSearch: true });
    if (hit) return hit;
    throw err;
  }
}
EOF_FILE

cat > index.html <<'EOF_FILE'
<!DOCTYPE html>
<html lang="fil">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<meta name="theme-color" content="#17332b">
<title>Face Attendance</title>
<link rel="manifest" href="manifest.webmanifest">
<link rel="icon" href="icon-192.png">
<link rel="stylesheet" href="style.css">
</head>
<body>

<main id="welcome" class="screen" hidden>
  <div class="hero">
    <p class="company" data-company></p>
    <h1 data-appname></h1>
    <p>Time in at time out gamit ang mukha mo.</p>
  </div>
  <div class="stack bottom">
    <button class="btn primary" data-go="register">Mag-register</button>
    <button class="btn ghost" data-go="login">Mag-login</button>
  </div>
</main>

<main id="register" class="screen" hidden>
  <header class="bar"><button class="back" data-home aria-label="Bumalik">&#8592;</button><h2>Register</h2></header>
  <form id="registerForm" class="stack" novalidate>
    <label>Employee Number<input name="empNo" autocomplete="off" autocapitalize="characters" maxlength="30" required></label>
    <label>Gumawa ng 6-digit PIN<input name="pin" type="password" inputmode="numeric" maxlength="6" autocomplete="new-password" required></label>
    <label>Ulitin ang PIN<input name="pin2" type="password" inputmode="numeric" maxlength="6" autocomplete="new-password" required></label>
    <details class="notice">
      <summary>Privacy notice</summary>
      <p>Kinokolekta ng <span data-company></span> ang Employee Number, photo, face data (128 na numerong kumakatawan sa mukha mo), GPS location, at oras ng iyong time in at time out.</p>
      <p>Para lang ito sa attendance at pag-verify ng pagkakakilanlan. Mga awtorisadong admin at HR lang ang may access. Kinukuha lang ang location habang nag-i-scan.</p>
      <p>Pwede mong hilingin na makita, itama, o burahin ang data mo, o bawiin ang consent mo. Kontakin ang <span data-privacy></span>.</p>
    </details>
    <label class="check"><input type="checkbox" name="consent"> <span>Nabasa ko ang privacy notice at pumapayag akong gamitin ang mukha at location ko para sa attendance.</span></label>
    <p class="error" role="alert"></p>
    <button class="btn primary">Ituloy sa face scan</button>
  </form>
</main>

<main id="login" class="screen" hidden>
  <header class="bar"><button class="back" data-home aria-label="Bumalik">&#8592;</button><h2>Login</h2></header>
  <form id="loginForm" class="stack" novalidate>
    <label>Employee Number<input name="empNo" autocomplete="username" autocapitalize="characters" maxlength="30" required></label>
    <label>6-digit PIN<input name="pin" type="password" inputmode="numeric" maxlength="6" autocomplete="current-password" required></label>
    <p class="hint">Isang phone lang ang pwedeng naka-login. Mala-logout ang luma mong phone.</p>
    <p class="error" role="alert"></p>
    <button class="btn primary">Mag-login</button>
  </form>
</main>

<main id="home" class="screen" hidden>
  <div class="hero">
    <p class="company" id="homeEmp"></p>
    <h1 id="homeName"></h1>
    <p id="clock" class="clock"></p>
    <p id="today"></p>
  </div>
  <div class="stack bottom">
    <p id="lastPunch" class="hint center"></p>
    <div id="pendingBox" class="panel" hidden>
      <strong>Hinihintay ang approval</strong>
      <p>Kailangan munang i-approve ng admin ang registration mo.</p>
      <button class="btn ghost" id="refreshBtn">I-check ulit</button>
    </div>
    <div id="punchBox" class="stack" hidden>
      <button class="btn in" data-punch="IN">Time In</button>
      <button class="btn out" data-punch="OUT">Time Out</button>
    </div>
    <div id="queueBox" class="panel" hidden>
      <strong id="queueText"></strong>
      <p id="queueError"></p>
      <button class="btn ghost" id="syncBtn">Ipadala ngayon</button>
    </div>
    <button class="link" id="switchBtn">Mag-logout sa phone na ito</button>
  </div>
</main>

<main id="scan" class="screen dark" hidden>
  <header class="bar"><button class="back" data-home aria-label="Ikansela">&#10005;</button><h2 id="scanTitle"></h2></header>
  <div class="viewer">
    <video id="video" playsinline muted autoplay></video>
    <div class="oval" id="oval"></div>
  </div>
  <p id="scanMsg" class="scanmsg" role="status"></p>
</main>

<main id="preview" class="screen" hidden>
  <header class="bar"><button class="back" data-home aria-label="Ikansela">&#10005;</button><h2 id="previewTitle"></h2></header>
  <img id="previewImg" alt="Nakuhang photo">
  <div class="stack bottom">
    <p id="gpsText" class="hint center"></p>
    <p class="error center" id="previewError" role="alert"></p>
    <button class="btn primary" id="submitBtn">Submit</button>
    <button class="btn ghost" id="retryBtn">Retry</button>
    <button class="link" id="reviewBtn" hidden>Ipadala para i-review ng admin</button>
  </div>
</main>

<main id="result" class="screen" hidden>
  <div class="hero" id="resultHero">
    <p class="company" id="resultKind"></p>
    <h1 id="resultTitle"></h1>
    <p id="resultText"></p>
  </div>
  <div class="stack bottom"><button class="btn primary" data-home>Okay</button></div>
</main>

<script src="config.js"></script>
<script src="lib/face-api.js" defer></script>
<script src="app.js" defer></script>
</body>
</html>
EOF_FILE

cat > style.css <<'EOF_FILE'
:root {
  --ink: #17332b; --ground: #f3f5f1; --paper: #ffffff; --muted: #55685f; --line: #c9d2cb;
  --in: #0a6b4a; --out: #a63f14; --err: #a3231b;
}
* { box-sizing: border-box; }
[hidden] { display: none !important; }
html, body { margin: 0; height: 100%; }
body { background: var(--ground); color: var(--ink); font: 17px/1.45 Roboto, system-ui, sans-serif; }
h1, h2, p { margin: 0; }
.screen { min-height: 100dvh; max-width: 480px; margin: 0 auto; display: flex; flex-direction: column;
  padding: env(safe-area-inset-top) 0 env(safe-area-inset-bottom); }
.hero { background: var(--ink); color: #fff; padding: 56px 24px 36px; border-radius: 0 0 28px 28px; }
.hero h1 { font-size: 32px; line-height: 1.15; font-weight: 700; margin: 6px 0 10px; overflow-wrap: anywhere; }
.hero p { color: #d5e2da; }
.hero .clock { font-size: 52px; line-height: 1.1; font-weight: 300; color: #fff; font-variant-numeric: tabular-nums; margin-top: 18px; }
.hero.in { background: var(--in); } .hero.out { background: var(--out); }
.hero.in p, .hero.out p { color: #fff; }
.stack { display: flex; flex-direction: column; gap: 16px; }
.screen > .stack { padding: 24px; }
.bottom { margin-top: auto; }
.bar { display: flex; align-items: center; gap: 8px; padding: 12px; }
.bar h2 { font-size: 20px; }
.back { width: 48px; height: 48px; border: 0; background: none; color: inherit; font-size: 24px; border-radius: 50%; }
label { display: block; font-weight: 600; font-size: 15px; }
input:not([type=checkbox]) { display: block; width: 100%; margin-top: 6px; padding: 14px; font: inherit; font-size: 18px; font-weight: 400;
  color: var(--ink); background: var(--paper); border: 1px solid #7d8f85; border-radius: 10px; }
.check { display: flex; gap: 12px; font-weight: 400; align-items: flex-start; }
.check input { width: 24px; height: 24px; flex: none; margin: 0; accent-color: var(--in); }
.btn { width: 100%; min-height: 56px; padding: 12px 16px; font: inherit; font-weight: 700; border-radius: 14px; border: 2px solid transparent; }
.btn:active { transform: translateY(1px); }
.btn:disabled { opacity: .55; }
.primary { background: var(--ink); color: #fff; }
.ghost { background: transparent; color: var(--ink); border-color: var(--ink); }
.in.btn, .out.btn { min-height: 84px; font-size: 24px; color: #fff; }
.in.btn { background: var(--in); } .out.btn { background: var(--out); }
.link { background: none; border: 0; font: inherit; font-size: 15px; color: var(--muted); text-decoration: underline; min-height: 48px; }
:focus-visible { outline: 3px solid #d99a1c; outline-offset: 2px; }
.hint { font-size: 15px; color: var(--muted); }
.center { text-align: center; }
.error { color: var(--err); font-weight: 600; font-size: 15px; }
.error:empty, .hint:empty, .panel p:empty { display: none; }
.panel, .notice { background: var(--paper); border: 1px solid var(--line); border-radius: 14px; padding: 16px; }
.panel p { margin: 4px 0 12px; font-size: 15px; }
.notice { font-size: 15px; } .notice summary { font-weight: 600; min-height: 28px; } .notice p { margin-top: 10px; }
.dark { background: #0c1a16; color: #fff; }
.viewer { position: relative; flex: 1; min-height: 300px; overflow: hidden; }
.viewer video { position: absolute; inset: 0; width: 100%; height: 100%; object-fit: cover; transform: scaleX(-1); }
.oval { position: absolute; left: 50%; top: 48%; width: min(72%, 44vh); aspect-ratio: 3/4; transform: translate(-50%, -50%);
  border-radius: 50%; border: 5px solid #fff; box-shadow: 0 0 0 100vmax rgba(12, 26, 22, .72); }
.oval.good { border-color: #4fd39c; }
.scanmsg { padding: 20px 24px 32px; min-height: 112px; text-align: center; font-size: 22px; font-weight: 700; line-height: 1.3; }
#previewImg { display: block; margin: 4px auto 0; max-width: calc(100% - 48px); max-height: 48vh; border-radius: 16px; }
EOF_FILE

cat > app.js <<'EOF_FILE'
(() => {
'use strict';
const CFG = window.APP_CONFIG;
const $ = id => document.getElementById(id);
const SESSION = 'fa_session', QUEUE = 'fa_queue';
const PREVIEW_LIMIT = 2 * 60 * 1000;   // Kailangang i-submit ang scan sa loob ng 2 minuto

/* ---------- STORAGE ---------- */
const read = (key, fallback) => { try { return JSON.parse(localStorage.getItem(key)) ?? fallback; } catch { return fallback; } };
const write = (key, value) => { try { localStorage.setItem(key, JSON.stringify(value)); return true; } catch { return false; } };
let session = read(SESSION, null);
const setSession = s => { session = s; if (s) write(SESSION, s); else localStorage.removeItem(SESSION); };

/* ---------- API ---------- */
class ApiError extends Error { constructor(code, message) { super(message); this.code = code; } }

async function api(action, data = {}) {
  const ctl = new AbortController();
  const timer = setTimeout(() => ctl.abort(), 45000);
  try {
    // text/plain para walang CORS preflight, na hindi sinusuportahan ng Apps Script
    const res = await fetch(CFG.API_URL, {
      method: 'POST', headers: { 'Content-Type': 'text/plain;charset=utf-8' },
      body: JSON.stringify({ action, ...data }), signal: ctl.signal
    });
    const out = await res.json();
    if (!out.ok) throw new ApiError(out.code, out.message);
    return out;
  } catch (err) {
    if (err instanceof ApiError) throw err;
    throw new ApiError('NETWORK', 'Hindi maabot ang server. I-check ang internet.');
  } finally { clearTimeout(timer); }
}

/* ---------- SCREENS ---------- */
let current = '';
function show(id, push = false) {
  document.querySelectorAll('.screen').forEach(s => { s.hidden = s.id !== id; });
  if (id !== 'scan') stopCamera();
  if (push) history.pushState({ id }, '');
  current = id;
  window.scrollTo(0, 0);
}
function goHome() {
  job = null; shot = null;
  $('previewImg').removeAttribute('src');
  if (!session) return show('welcome');
  renderHome();
  show('home');
}
window.addEventListener('popstate', () => { if (!busy) goHome(); });

const fmtTime = t => new Date(t).toLocaleTimeString('en-PH', { hour: 'numeric', minute: '2-digit', timeZone: 'Asia/Manila' });
const fmtDate = t => new Date(t).toLocaleDateString('en-PH', { weekday: 'long', month: 'long', day: 'numeric', timeZone: 'Asia/Manila' });

function renderHome() {
  $('homeEmp').textContent = 'Employee ' + session.empNo;
  $('homeName').textContent = session.name;
  const active = session.status === 'Active';
  $('pendingBox').hidden = active;
  $('punchBox').hidden = !active;
  const last = session.last;
  $('lastPunch').textContent = last ? `Huling record: ${last.type}, ${fmtDate(last.time)}, ${fmtTime(last.time)}` : '';
  const n = read(QUEUE, []).length;
  $('queueBox').hidden = !n;
  $('queueText').textContent = `${n} record na hindi pa naipapadala`;
  tick();
}
function tick() {
  if (current && current !== 'home') return;
  $('clock').textContent = fmtTime(Date.now());
  $('today').textContent = fmtDate(Date.now());
}
setInterval(tick, 1000);

async function refreshMe() {
  if (!session) return;
  try {
    const me = await api('me', { empNo: session.empNo, token: session.token });
    setSession({ ...session, name: me.name, status: me.status, last: me.last });
  } catch (err) {
    if (err.code === 'AUTH' || err.code === 'INACTIVE') {
      // Hindi binubura ang mga naka-queue na record
      setSession(null);
      if (current === 'home') { goHome(); alert(err.message); }
      return;
    }
    if (err.code !== 'NETWORK') console.warn(err);
  }
  if (current === 'home') renderHome();
}

/* ---------- FACE MODELS ---------- */
let modelsReady = null;
function loadModels() {
  modelsReady ??= (async () => {
    try { await faceapi.tf.setBackend('webgl'); } catch { await faceapi.tf.setBackend('cpu'); }
    await faceapi.tf.ready();
    await Promise.all([
      faceapi.nets.tinyFaceDetector.loadFromUri('models'),
      faceapi.nets.faceLandmark68Net.loadFromUri('models'),
      faceapi.nets.faceRecognitionNet.loadFromUri('models')
    ]);
  })().catch(err => { modelsReady = null; throw err; });
  return modelsReady;
}

/* ---------- CAMERA AT SCAN ---------- */
let stream = null, scanId = 0, job = null, shot = null, gps = null, busy = false;
const video = $('video');

function stopCamera() {
  scanId++;
  if (stream) stream.getTracks().forEach(t => t.stop());
  stream = null;
  video.srcObject = null;
}

function getGps() {
  return new Promise(resolve => {
    if (!navigator.geolocation) return resolve(null);
    navigator.geolocation.getCurrentPosition(
      p => resolve({ lat: p.coords.latitude, lng: p.coords.longitude, acc: p.coords.accuracy }),
      () => resolve(null), { enableHighAccuracy: true, timeout: 20000, maximumAge: 15000 });
  });
}

const say = (text, good = false) => { $('scanMsg').textContent = text; $('oval').classList.toggle('good', good); };
const wait = ms => new Promise(r => setTimeout(r, ms));

async function startScan(newJob, push = true) {
  job = newJob; shot = null;
  $('scanTitle').textContent = job.title;
  show('scan', push);
  const id = ++scanId;
  say('Binubuksan ang camera…');
  if (job.kind === 'punch') gps = getGps();
  try {
    const s = await navigator.mediaDevices.getUserMedia({ audio: false, video: { facingMode: 'user', width: { ideal: 640 }, height: { ideal: 480 } } });
    if (id !== scanId) return s.getTracks().forEach(t => t.stop());
    stream = s;
    video.srcObject = s;
    await video.play();
  } catch (err) {
    if (id !== scanId) return;
    return say(err.name === 'NotAllowedError'
      ? 'Naka-block ang camera. I-allow ito sa permissions ng browser, tapos subukan ulit.'
      : 'Hindi mabuksan ang camera. Isara ang ibang app na gumagamit nito, tapos subukan ulit.');
  }
  say('Inihahanda ang face scan…');
  try { await loadModels(); } catch (err) {
    console.error(err);
    if (id === scanId) say('Hindi na-load ang face scan. I-check ang internet, tapos buksan ulit ang app.');
    return;
  }
  try { await runScan(id); } catch (err) {
    console.error(err);
    if (id === scanId) say('Nagka-problema ang scan. Isara at subukan ulit.');
  }
}

/** 0.5 = nakaharap; mas mataas = nakalingon sa sariling kaliwa; mas mababa = sa kanan */
function yaw(landmarks) {
  const p = landmarks.positions;
  return (p[30].x - p[0].x) / (p[16].x - p[0].x);
}

async function runScan(id) {
  const opts = new faceapi.TinyFaceDetectorOptions({ inputSize: 224, scoreThreshold: 0.5 });
  const turnLeft = Math.random() < 0.5;
  let step = 'front', lostAt = 0, samples = [], photo = '';
  while (id === scanId) {
    await wait(30);
    if (id !== scanId) return;
    if (video.readyState < 2) continue;
    const faces = await faceapi.detectAllFaces(video, opts).withFaceLandmarks();
    if (id !== scanId) return;

    if (faces.length !== 1) {
      // Uulit sa simula kapag nawala ang mukha, para hindi mapalitan ng ibang tao sa gitna ng scan
      lostAt ||= Date.now();
      if (faces.length > 1 || Date.now() - lostAt > 1500) { step = 'front'; samples = []; }
      say(faces.length ? 'Isang mukha lang dapat ang nasa camera.' : 'Ilagay ang mukha sa loob ng bilog.');
      continue;
    }
    lostAt = 0;
    const face = faces[0], box = face.detection.box;
    const size = box.width / Math.min(video.videoWidth, video.videoHeight);
    const cx = (box.x + box.width / 2) / video.videoWidth;
    if (size < 0.28) { samples = []; say('Lumapit nang kaunti.'); continue; }
    if (size > 0.85) { samples = []; say('Lumayo nang kaunti.'); continue; }
    if (cx < 0.25 || cx > 0.75) { samples = []; say('Igitna ang mukha.'); continue; }

    const y = yaw(face.landmarks), front = y > 0.38 && y < 0.62;
    if (step === 'front') {
      say('Tumingin nang diretso sa camera.', front);
      if (front) step = 'turn';
    } else if (step === 'turn') {
      say(turnLeft ? 'Dahan-dahang lumingon sa kaliwa mo.' : 'Dahan-dahang lumingon sa kanan mo.', true);
      if (turnLeft ? y > 0.67 : y < 0.33) step = 'final';
    } else {
      say('Humarap ulit at huwag gumalaw.', front);
      if (!front) { samples = []; continue; }
      const full = await faceapi.detectSingleFace(video, opts).withFaceLandmarks().withFaceDescriptor();
      if (id !== scanId) return;
      if (!full) { samples = []; continue; }
      const fy = yaw(full.landmarks);
      if (fy <= 0.38 || fy >= 0.62) { samples = []; continue; }
      samples.push(full.descriptor);
      if (samples.length === 1) photo = grabPhoto();
      if (samples.length < 3) continue;
      const descriptor = Array.from(samples[0], (_, i) => (samples[0][i] + samples[1][i] + samples[2][i]) / 3);
      shot = { descriptor, photo, at: Date.now(), recordId: newId() };
      return showPreview();
    }
  }
}

function newId() {
  return Array.from(crypto.getRandomValues(new Uint8Array(16)), b => b.toString(16).padStart(2, '0')).join('');
}

function grabPhoto() {
  const scale = Math.min(1, 640 / Math.max(video.videoWidth, video.videoHeight));
  const c = document.createElement('canvas');
  c.width = Math.round(video.videoWidth * scale);
  c.height = Math.round(video.videoHeight * scale);
  c.getContext('2d').drawImage(video, 0, 0, c.width, c.height);
  return c.toDataURL('image/jpeg', 0.8);
}

/* ---------- PREVIEW AT SUBMIT ---------- */
let misses = 0;
function showPreview() {
  $('previewTitle').textContent = job.title;
  $('previewImg').src = shot.photo;
  $('previewError').textContent = '';
  $('submitBtn').hidden = false;
  $('reviewBtn').hidden = true;
  $('gpsText').textContent = '';
  show('preview');
  if (job.kind === 'punch') {
    const mine = shot;
    $('gpsText').textContent = 'Kinukuha ang location…';
    gps.then(g => {
      if (shot !== mine) return;
      $('gpsText').textContent = g ? `Nakuha ang location (±${Math.round(g.acc)} m)` : 'Walang GPS. I-on ang location at mag-Retry, o i-submit para i-review ng admin.';
    });
  }
}

function setBusy(on) {
  busy = on;
  ['submitBtn', 'retryBtn', 'reviewBtn'].forEach(b => { $(b).disabled = on; });
  document.querySelector('#preview .back').disabled = on;
  $('submitBtn').textContent = on ? 'Ipinapadala…' : 'Submit';
}

async function submit(allowReview) {
  if (busy || !shot) return;
  if (Date.now() - shot.at > PREVIEW_LIMIT) {
    $('previewError').textContent = 'Luma na ang scan na ito. Pindutin ang Retry.';
    $('submitBtn').hidden = true;
    $('reviewBtn').hidden = true;
    return;
  }
  setBusy(true);
  $('previewError').textContent = '';
  try {
    if (job.kind === 'register') await submitRegister(); else await submitPunch(allowReview);
  } catch (err) {
    $('previewError').textContent = err.message;
    if (err.code === 'NO_MATCH') {
      misses++;
      $('submitBtn').hidden = true;
      $('reviewBtn').hidden = misses < 3;
    }
    if (err.code === 'AUTH' || err.code === 'INACTIVE') { alert(err.message); setSession(null); goHome(); }
  } finally { setBusy(false); }
}

async function submitRegister() {
  const r = await api('register', { empNo: job.empNo, pin: job.pin, consent: true, descriptor: shot.descriptor, photo: shot.photo });
  setSession({ empNo: r.empNo, name: r.name, status: r.status, token: r.token, last: null });
  $('registerForm').reset();
  result('', 'Registered ka na', 'Hintayin ang approval ng admin bago ka makapag-time in.', r.name);
}

async function submitPunch(allowReview) {
  const g = await gps;
  const rec = {
    empNo: session.empNo, type: job.type, recordId: shot.recordId, capturedAt: shot.at,
    lat: g ? g.lat : null, lng: g ? g.lng : null, acc: g ? g.acc : null,
    descriptor: shot.descriptor, photo: shot.photo, allowReview
  };
  const label = job.type === 'IN' ? 'Time In' : 'Time Out', color = job.type === 'IN' ? 'in' : 'out';
  try {
    const r = await sendPunch(rec);
    misses = 0;
    setSession({ ...session, last: { type: r.type, time: r.time } });
    result(color, fmtTime(r.time), [r.location, r.status === 'For Review' ? 'Naka-tag para sa review ng admin.' : ''].filter(Boolean).join('. '), label + ' saved');
  } catch (err) {
    if (err.code !== 'NETWORK') throw err;
    // Offline: itabi sa phone. Mapupunta sa For Review kung hindi tugma ang mukha.
    const q = read(QUEUE, []);
    q.push({ ...rec, allowReview: true });
    if (!write(QUEUE, q)) throw new ApiError('FULL', 'Hindi naitabi ang record. Puno na ang storage. Kumonekta sa internet at subukan ulit.');
    result(color, fmtTime(shot.at), 'Walang internet. Nakatabi muna ito sa phone at ipapadala kapag may signal at bukas ang app.', label + ' hindi pa naipapadala');
  }
}

const sendPunch = rec => api('punch', { ...rec, token: session.token, sentAt: Date.now() });

function result(color, title, text, kind) {
  $('resultHero').className = 'hero ' + color;
  $('resultTitle').textContent = title;
  $('resultText').textContent = text;
  $('resultKind').textContent = kind;
  job = null; shot = null;
  show('result');
}

/* ---------- OFFLINE SYNC ---------- */
let syncing = false;
async function sync() {
  if (syncing || !session || !read(QUEUE, []).length) return;
  syncing = true;
  $('syncBtn').disabled = true;
  let problem = '';
  try {
    for (const rec of read(QUEUE, [])) {
      if (!session) break;
      if (rec.empNo !== session.empNo) { problem = `May record si Employee ${rec.empNo}. Siya dapat ang mag-login para maipadala ito.`; continue; }
      try {
        await sendPunch(rec);
        write(QUEUE, read(QUEUE, []).filter(q => q.recordId !== rec.recordId));
      } catch (err) {
        problem = err.message;
        if (err.code === 'NETWORK' || err.code === 'AUTH') break;
      }
    }
  } finally { syncing = false; $('syncBtn').disabled = false; }
  $('queueError').textContent = problem;
  await refreshMe();
}
window.addEventListener('online', sync);
document.addEventListener('visibilitychange', () => { if (!document.hidden && current === 'home') { read(QUEUE, []).length ? sync() : refreshMe(); } });

/* ---------- EVENTS ---------- */
document.querySelectorAll('[data-company]').forEach(e => { e.textContent = CFG.COMPANY; });
document.querySelectorAll('[data-appname]').forEach(e => { e.textContent = CFG.APP_NAME; });
document.querySelectorAll('[data-privacy]').forEach(e => { e.textContent = CFG.PRIVACY_CONTACT; });
document.querySelectorAll('[data-go]').forEach(b => { b.onclick = () => show(b.dataset.go, true); });
document.querySelectorAll('[data-home]').forEach(b => { b.onclick = goHome; });
document.querySelectorAll('[data-punch]').forEach(b => {
  b.onclick = () => { misses = 0; startScan({ kind: 'punch', type: b.dataset.punch, title: b.textContent }); };
});
$('submitBtn').onclick = () => submit(false);
$('reviewBtn').onclick = () => submit(true);
$('retryBtn').onclick = () => { if (!busy) startScan(job, false); };
$('syncBtn').onclick = sync;
$('refreshBtn').onclick = async () => { $('refreshBtn').disabled = true; await refreshMe(); $('refreshBtn').disabled = false; };
$('switchBtn').onclick = () => {
  if (read(QUEUE, []).length) return alert('May record pang hindi naipapadala. Ipadala muna ito bago mag-logout.');
  if (confirm('Mag-logout sa phone na ito? Kakailanganin ang PIN para makabalik.')) { setSession(null); goHome(); }
};

$('registerForm').onsubmit = e => {
  e.preventDefault();
  const f = e.target, error = f.querySelector('.error'), v = n => f.elements[n].value.trim();
  const problem = !v('empNo') ? 'Ilagay ang Employee Number.'
    : !/^\d{6}$/.test(v('pin')) ? 'Dapat 6 na numero ang PIN.'
    : v('pin') !== v('pin2') ? 'Hindi magkapareho ang PIN.'
    : !f.elements.consent.checked ? 'Kailangan ang consent para makapag-register.' : '';
  error.textContent = problem;
  if (!problem) startScan({ kind: 'register', title: 'Face registration', empNo: v('empNo'), pin: v('pin') });
};

$('loginForm').onsubmit = async e => {
  e.preventDefault();
  const f = e.target, error = f.querySelector('.error'), btn = f.querySelector('.btn');
  error.textContent = '';
  btn.disabled = true; btn.textContent = 'Nagla-login…';
  try {
    const r = await api('login', { empNo: f.elements.empNo.value.trim(), pin: f.elements.pin.value });
    setSession({ empNo: r.empNo, name: r.name, status: r.status, token: r.token, last: r.last });
    f.reset();
    goHome();
    sync();
  } catch (err) { error.textContent = err.message; }
  finally { btn.disabled = false; btn.textContent = 'Mag-login'; }
};

/* ---------- START ---------- */
goHome();
if (read(QUEUE, []).length) sync(); else refreshMe();
if ('serviceWorker' in navigator) navigator.serviceWorker.register('sw.js').catch(console.warn);
if (!/^https?:\/\//.test(CFG.API_URL)) alert('Hindi pa naka-set ang API_URL sa config.js');
loadModels().catch(console.warn);
})();
EOF_FILE

# Face library at models (naka-pin ang version)
npm pack @vladmandic/face-api@1.7.15 --silent
tar xzf vladmandic-face-api-1.7.15.tgz
sed '/sourceMappingURL/d' package/dist/face-api.js > lib/face-api.js
cp package/LICENSE lib/face-api-LICENSE.txt
for m in tiny_face_detector face_landmark_68 face_recognition; do cp package/model/${m}_model* models/; done
rm -rf package vladmandic-face-api-1.7.15.tgz

# App icons
python3 -m venv /tmp/venv && /tmp/venv/bin/pip -q install pillow
/tmp/venv/bin/python - <<'EOF_FILE'
from PIL import Image,ImageDraw
S=2048;im=Image.new('RGB',(S,S),'#17332b');d=ImageDraw.Draw(im)
d.ellipse([S*.31,S*.24,S*.69,S*.76],outline='#ffffff',width=80)
d.line([(S*.41,S*.51),(S*.48,S*.58),(S*.6,S*.43)],fill='#4fd39c',width=100,joint='curve')
for p in [(.41,.51),(.48,.58),(.6,.43)]:d.ellipse([S*p[0]-50,S*p[1]-50,S*p[0]+50,S*p[1]+50],fill='#4fd39c')
for n in(192,512):im.resize((n,n),Image.LANCZOS).save(f'icon-{n}.png')
EOF_FILE

touch .nojekyll
rm -f setup.sh
