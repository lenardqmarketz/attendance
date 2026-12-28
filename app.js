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
const setSession = s => { session = s; if (s) write(SESSION, s); else localStorage.removeItem(SESSION); tellPhone(); };

/** Sa Android app lang: ipinapasa ang huling record para sa 6:10 PM na paalala. Kasama ang mga hindi pa naipapadala. */
function tellPhone() {
  const phone = window.AttendanceApp;
  if (!phone) return;
  const all = !session ? [] : read(QUEUE, []).filter(q => q.empNo === session.empNo)
    .map(q => ({ type: q.type === 'IN' ? 'Time In' : 'Time Out', time: q.capturedAt }));
  if (session && session.last) all.push(session.last);
  const last = all.sort((a, b) => b.time - a.time)[0] || { type: '', time: 0 };
  phone.setLast(last.type, last.time);
  if (session && session.status === 'Active') phone.askNotifications();
}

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
    throw new ApiError('NETWORK', 'Can\'t reach the server. Check your internet.');
  } finally { clearTimeout(timer); }
}

/* ---------- POPUP ---------- */
/** Sariling popup para walang lumabas na web address. May Cancel lang kapag may "yes" na label. */
function popup(title, text, yes) {
  const box = $('popup');
  if (box.open) box.close('');
  $('popupTitle').textContent = title;
  $('popupText').textContent = text;
  $('popupYes').textContent = yes || 'OK';
  $('popupNo').hidden = !yes;
  $('popupYes').onclick = () => box.close('yes');
  $('popupNo').onclick = () => box.close('');
  box.returnValue = '';
  box.showModal();
  return new Promise(done => { box.addEventListener('close', () => done(box.returnValue === 'yes'), { once: true }); });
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
  show('home');
  renderHome();
  update();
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
  $('lastPunch').textContent = last ? `Last record: ${last.type}, ${fmtDate(last.time)}, ${fmtTime(last.time)}` : '';
  const n = read(QUEUE, []).length;
  $('queueBox').hidden = !n;
  $('queueText').textContent = `${n} ${n === 1 ? 'record' : 'records'} not sent yet`;
  tick();
}
function tick() {
  if (current && current !== 'home') return;
  $('clock').textContent = fmtTime(Date.now());
  $('today').textContent = fmtDate(Date.now());
}
setInterval(tick, 1000);
setInterval(() => { if (current === 'home' && !document.hidden) update(); }, 300000);

const update = () => { if (session && read(QUEUE, []).length) sync(); else refreshMe(); };

async function refreshMe() {
  if (!session) return;
  const mine = session;
  try {
    const me = await api('me', { empNo: mine.empNo, token: mine.token });
    // Huwag gamitin ang lumang sagot kung may bagong record o nag-logout habang naghihintay
    if (session !== mine) return;
    setSession({ ...session, name: me.name, status: me.status, last: me.last });
  } catch (err) {
    if (session !== mine) return;
    if (err.code === 'AUTH' || err.code === 'INACTIVE') {
      // Hindi binubura ang mga naka-queue na record
      setSession(null);
      if (current === 'home') { goHome(); popup('Please note', err.message); }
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
  say('Opening the camera…');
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
      ? 'The camera is blocked. Allow it in your phone settings, then try again.'
      : 'The camera didn\'t open. Close other apps that use it, then try again.');
  }
  say('Preparing the face scan…');
  try { await loadModels(); } catch (err) {
    console.error(err);
    if (id === scanId) say('The face scan didn\'t load. Check your internet, then reopen the app.');
    return;
  }
  try { await runScan(id); } catch (err) {
    console.error(err);
    if (id === scanId) say('The scan ran into a problem. Close it and try again.');
  }
}

/** Sinusukat ang liwanag sa gitna ng camera (0 hanggang 255) */
const probe = document.createElement('canvas').getContext('2d', { willReadFrequently: true });
function tooDark() {
  const w = video.videoWidth, h = video.videoHeight;
  probe.drawImage(video, w * 0.25, h * 0.2, w * 0.5, h * 0.6, 0, 0, 24, 24);
  const px = probe.getImageData(0, 0, 24, 24).data;
  let sum = 0;
  for (let i = 0; i < px.length; i += 4) sum += px[i] * 0.299 + px[i + 1] * 0.587 + px[i + 2] * 0.114;
  return sum / 576 < 50;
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
      say(faces.length ? 'Only one face should be in view.' : tooDark() ? 'Too dark. Move to a brighter spot or raise your screen brightness.' : 'Place your face inside the oval.');
      continue;
    }
    lostAt = 0;
    const face = faces[0], box = face.detection.box;
    const size = box.width / Math.min(video.videoWidth, video.videoHeight);
    const cx = (box.x + box.width / 2) / video.videoWidth;
    if (size < 0.28) { samples = []; say('Move a little closer.'); continue; }
    if (size > 0.85) { samples = []; say('Move back a little.'); continue; }
    if (cx < 0.25 || cx > 0.75) { samples = []; say('Center your face.'); continue; }

    const y = yaw(face.landmarks), front = y > 0.38 && y < 0.62;
    if (step === 'front') {
      say('Look straight at the camera.', front);
      if (front) step = 'turn';
    } else if (step === 'turn') {
      say(turnLeft ? 'Slowly turn your head to your left.' : 'Slowly turn your head to your right.', true);
      if (turnLeft ? y > 0.67 : y < 0.33) step = 'final';
    } else {
      say('Face forward again and hold still.', front);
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
    $('gpsText').textContent = 'Getting your location…';
    gps.then(g => {
      if (shot !== mine) return;
      $('gpsText').textContent = g ? `Location found (±${Math.round(g.acc)} m)` : 'No GPS. Turn on location and tap Retry, or submit for admin review.';
    });
  }
}

function setBusy(on) {
  busy = on;
  ['submitBtn', 'retryBtn', 'reviewBtn'].forEach(b => { $(b).disabled = on; });
  document.querySelector('#preview .back').disabled = on;
  $('submitBtn').textContent = on ? 'Sending…' : 'Submit';
}

async function submit(allowReview) {
  if (busy || !shot) return;
  if (Date.now() - shot.at > PREVIEW_LIMIT) {
    $('previewError').textContent = 'This scan has expired. Tap Retry.';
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
    if (err.code === 'AUTH' || err.code === 'INACTIVE') { popup('Please note', err.message); setSession(null); goHome(); }
  } finally { setBusy(false); }
}

async function submitRegister() {
  const r = await api('register', { empNo: job.empNo, fullName: job.fullName, nickname: job.nickname, pin: job.pin, consent: true, descriptor: shot.descriptor, photo: shot.photo });
  setSession({ empNo: r.empNo, name: r.name, status: r.status, token: r.token, last: null });
  $('registerForm').reset();
  result('', 'You\'re registered', 'Wait for admin approval before you time in.', r.name);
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
    result(color, fmtTime(r.time), [r.location, r.status === 'For Review' ? 'Marked for admin review.' : ''].filter(Boolean).join('. '), label + ' saved');
  } catch (err) {
    if (err.code !== 'NETWORK' && err.code !== 'BUSY') throw err;
    // Offline: itabi sa phone. Mapupunta sa For Review kung hindi tugma ang mukha.
    const q = read(QUEUE, []);
    q.push({ ...rec, allowReview: true });
    if (!write(QUEUE, q)) throw new ApiError('FULL', 'The record was not saved because phone storage is full. Connect to the internet and try again.');
    tellPhone();
    result(color, fmtTime(shot.at), (err.code === 'BUSY' ? 'The server is busy.' : 'Can\'t reach the server.') + ' Saved on this phone for now. It will be sent automatically while the app is open and online.', label + ' not sent yet');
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
      if (rec.empNo !== session.empNo) { problem = `Employee ${rec.empNo} has an unsent record. They need to log in to send it.`; continue; }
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

/* ---------- MGA LOG ---------- */
const monthOf = t => new Date(t).toLocaleDateString('en-CA', { timeZone: 'Asia/Manila' }).slice(0, 7);
let month = '';
const NOTES = { 'For Review': 'Under admin review', 'Late Sync': 'Offline scan, sent late' };

function drawLogs(logs) {
  const mine = read(QUEUE, []).filter(q => session && q.empNo === session.empNo && monthOf(q.capturedAt) === month)
    .map(q => ({ type: q.type === 'IN' ? 'Time In' : 'Time Out', time: q.capturedAt, location: '', status: 'Not sent yet' }));
  const all = [...logs, ...mine].sort((a, b) => a.time - b.time);
  const days = new Map();
  all.forEach(l => { const d = fmtDate(l.time); days.set(d, [...(days.get(d) || []), l]); });
  const make = (tag, cls, text) => Object.assign(document.createElement(tag), { className: cls, textContent: text });
  $('logsList').replaceChildren(...[...days].reverse().map(([day, items]) => {
    const card = make('section', 'day', '');
    card.append(make('h3', '', day), ...items.map(l => {
      const row = make('div', 'log', '');
      row.append(make('span', '', l.type), make('b', '', fmtTime(l.time)));
      const note = [l.location, l.status === 'OK' ? '' : NOTES[l.status] || l.status].filter(Boolean).join('. ');
      if (note) row.append(make('small', '', note));
      return row;
    }));
    return card;
  }));
  return all.length;
}

async function loadLogs(m) {
  const mine = month = m;
  $('monthName').textContent = new Date(m + '-15T00:00:00Z').toLocaleDateString('en-PH', { month: 'long', year: 'numeric', timeZone: 'UTC' });
  $('nextMonth').disabled = m >= monthOf(Date.now());
  $('logsMsg').textContent = 'Loading your logs…';
  drawLogs([]);
  try {
    const r = await api('logs', { empNo: session.empNo, token: session.token, month: m });
    if (month !== mine || !session) return;
    $('logsMsg').textContent = drawLogs(r.logs) ? '' : 'No logs this month.';
  } catch (err) {
    if (month !== mine) return;
    $('logsMsg').textContent = err.message;
    if (current === 'logs' && (err.code === 'AUTH' || err.code === 'INACTIVE')) { setSession(null); goHome(); popup('Please note', err.message); }
  }
}
function moveMonth(step) {
  const d = new Date(month + '-15T00:00:00Z');
  d.setUTCMonth(d.getUTCMonth() + step);
  loadLogs(d.toISOString().slice(0, 7));
}

/* ---------- EVENTS ---------- */
$('logsBtn').onclick = () => { show('logs', true); loadLogs(monthOf(Date.now())); };
$('prevMonth').onclick = () => moveMonth(-1);
$('nextMonth').onclick = () => moveMonth(1);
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
$('switchBtn').onclick = async () => {
  if (read(QUEUE, []).length) return popup('Unsent records', 'Send your unsent records before you log out.');
  if (await popup('Log out?', 'You will need your Employee Number and PIN to log back in.', 'Log out')) { setSession(null); goHome(); }
};

const NAME = /^[A-Za-zÀ-ɏ][A-Za-zÀ-ɏ .,'-]*$/;
$('registerForm').onsubmit = e => {
  e.preventDefault();
  const f = e.target, error = f.querySelector('.error'), v = n => f.elements[n].value.trim();
  const problem = !v('empNo') ? 'Enter your Employee Number.'
    : !NAME.test(v('fullName')) ? 'Enter your full name, letters only.'
    : !NAME.test(v('nickname')) ? 'Enter your nickname, letters only.'
    : !/^\d{6}$/.test(v('pin')) ? 'Your PIN must be 6 digits.'
    : v('pin') !== v('pin2') ? 'The PINs don\'t match.'
    : !f.elements.consent.checked ? 'Please agree to the privacy notice to register.' : '';
  error.textContent = problem;
  if (!problem) startScan({ kind: 'register', title: 'Face registration', empNo: v('empNo'), fullName: v('fullName'), nickname: v('nickname'), pin: v('pin') });
};

$('loginForm').onsubmit = async e => {
  e.preventDefault();
  const f = e.target, error = f.querySelector('.error'), btn = f.querySelector('.btn');
  error.textContent = '';
  btn.disabled = true; btn.textContent = 'Logging in…';
  try {
    const r = await api('login', { empNo: f.elements.empNo.value.trim(), pin: f.elements.pin.value });
    setSession({ empNo: r.empNo, name: r.name, status: r.status, token: r.token, last: r.last });
    f.reset();
    goHome();
    sync();
  } catch (err) { error.textContent = err.message; }
  finally { btn.disabled = false; btn.textContent = 'Log in'; }
};

/* ---------- START ---------- */
tellPhone();
goHome();
if (read(QUEUE, []).length) sync();
if ('serviceWorker' in navigator) navigator.serviceWorker.register('sw.js').catch(console.warn);
if (!/^https?:\/\//.test(CFG.API_URL)) popup('Setup', 'API_URL is not set in config.js');
loadModels().catch(console.warn);
})();
