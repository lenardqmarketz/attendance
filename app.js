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
  show('home');
  renderHome();
  refreshMe();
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
setInterval(() => { if (current === 'home' && !document.hidden) refreshMe(); }, 300000);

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
      say(faces.length ? 'Isang mukha lang dapat ang nasa camera.' : tooDark() ? 'Masyadong madilim. Itodo ang brightness ng phone at lumapit.' : 'Ilagay ang mukha sa loob ng bilog.');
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
    tellPhone();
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

/* ---------- MGA LOG ---------- */
const monthOf = t => new Date(t).toLocaleDateString('en-CA', { timeZone: 'Asia/Manila' }).slice(0, 7);
let month = '';
const NOTES = { 'For Review': 'Nire-review ng admin', 'Late Sync': 'Offline scan, na-late ang padala' };

function drawLogs(logs) {
  const mine = read(QUEUE, []).filter(q => session && q.empNo === session.empNo && monthOf(q.capturedAt) === month)
    .map(q => ({ type: q.type === 'IN' ? 'Time In' : 'Time Out', time: q.capturedAt, location: '', status: 'Hindi pa naipapadala' }));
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
  $('logsMsg').textContent = 'Kinukuha ang mga log…';
  drawLogs([]);
  try {
    const r = await api('logs', { empNo: session.empNo, token: session.token, month: m });
    if (month !== mine || !session) return;
    $('logsMsg').textContent = drawLogs(r.logs) ? '' : 'Walang log sa buwang ito.';
  } catch (err) {
    if (month !== mine) return;
    $('logsMsg').textContent = err.message;
    if (current === 'logs' && (err.code === 'AUTH' || err.code === 'INACTIVE')) { setSession(null); goHome(); alert(err.message); }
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
tellPhone();
goHome();
if (read(QUEUE, []).length) sync();
if ('serviceWorker' in navigator) navigator.serviceWorker.register('sw.js').catch(console.warn);
if (!/^https?:\/\//.test(CFG.API_URL)) alert('Hindi pa naka-set ang API_URL sa config.js');
loadModels().catch(console.warn);
})();
