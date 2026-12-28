#!/bin/bash
set -euo pipefail
git apply --unidiff-zero <<'PATCH'
diff --git a/app.js b/app.js
--- a/app.js
+++ b/app.js
@@ -12 +12,13 @@ let session = read(SESSION, null);
-const setSession = s => { session = s; if (s) write(SESSION, s); else localStorage.removeItem(SESSION); };
+const setSession = s => { session = s; if (s) write(SESSION, s); else localStorage.removeItem(SESSION); tellPhone(); };
+
+/** Sa Android app lang: ipinapasa ang huling record para sa 6:10 PM na paalala. Kasama ang mga hindi pa naipapadala. */
+function tellPhone() {
+  const phone = window.AttendanceApp;
+  if (!phone) return;
+  const all = !session ? [] : read(QUEUE, []).filter(q => q.empNo === session.empNo)
+    .map(q => ({ type: q.type === 'IN' ? 'Time In' : 'Time Out', time: q.capturedAt }));
+  if (session && session.last) all.push(session.last);
+  const last = all.sort((a, b) => b.time - a.time)[0] || { type: '', time: 0 };
+  phone.setLast(last.type, last.time);
+  if (session && session.status === 'Active') phone.askNotifications();
+}
@@ -48 +59,0 @@ function goHome() {
-  renderHome();
@@ -49,0 +61 @@ function goHome() {
+  renderHome();
@@ -318,0 +331 @@ async function submitPunch(allowReview) {
+    tellPhone();
@@ -359,0 +373,48 @@ document.addEventListener('visibilitychange', () => { if (!document.hidden && cu
+/* ---------- MGA LOG ---------- */
+const monthOf = t => new Date(t).toLocaleDateString('en-CA', { timeZone: 'Asia/Manila' }).slice(0, 7);
+let month = '';
+const NOTES = { 'For Review': 'Nire-review ng admin', 'Late Sync': 'Offline scan, na-late ang padala' };
+
+function drawLogs(logs) {
+  const mine = read(QUEUE, []).filter(q => session && q.empNo === session.empNo && monthOf(q.capturedAt) === month)
+    .map(q => ({ type: q.type === 'IN' ? 'Time In' : 'Time Out', time: q.capturedAt, location: '', status: 'Hindi pa naipapadala' }));
+  const all = [...logs, ...mine].sort((a, b) => a.time - b.time);
+  const days = new Map();
+  all.forEach(l => { const d = fmtDate(l.time); days.set(d, [...(days.get(d) || []), l]); });
+  const make = (tag, cls, text) => Object.assign(document.createElement(tag), { className: cls, textContent: text });
+  $('logsList').replaceChildren(...[...days].reverse().map(([day, items]) => {
+    const card = make('section', 'day', '');
+    card.append(make('h3', '', day), ...items.map(l => {
+      const row = make('div', 'log', '');
+      row.append(make('span', '', l.type), make('b', '', fmtTime(l.time)));
+      const note = [l.location, l.status === 'OK' ? '' : NOTES[l.status] || l.status].filter(Boolean).join('. ');
+      if (note) row.append(make('small', '', note));
+      return row;
+    }));
+    return card;
+  }));
+  return all.length;
+}
+
+async function loadLogs(m) {
+  const mine = month = m;
+  $('monthName').textContent = new Date(m + '-15T00:00:00Z').toLocaleDateString('en-PH', { month: 'long', year: 'numeric', timeZone: 'UTC' });
+  $('nextMonth').disabled = m >= monthOf(Date.now());
+  $('logsMsg').textContent = 'Kinukuha ang mga log…';
+  drawLogs([]);
+  try {
+    const r = await api('logs', { empNo: session.empNo, token: session.token, month: m });
+    if (month !== mine || !session) return;
+    $('logsMsg').textContent = drawLogs(r.logs) ? '' : 'Walang log sa buwang ito.';
+  } catch (err) {
+    if (month !== mine) return;
+    $('logsMsg').textContent = err.message;
+    if (current === 'logs' && (err.code === 'AUTH' || err.code === 'INACTIVE')) { setSession(null); goHome(); alert(err.message); }
+  }
+}
+function moveMonth(step) {
+  const d = new Date(month + '-15T00:00:00Z');
+  d.setUTCMonth(d.getUTCMonth() + step);
+  loadLogs(d.toISOString().slice(0, 7));
+}
+
@@ -360,0 +422,3 @@ document.addEventListener('visibilitychange', () => { if (!document.hidden && cu
+$('logsBtn').onclick = () => { show('logs', true); loadLogs(monthOf(Date.now())); };
+$('prevMonth').onclick = () => moveMonth(-1);
+$('nextMonth').onclick = () => moveMonth(1);
@@ -405,0 +470 @@ $('loginForm').onsubmit = async e => {
+tellPhone();
diff --git a/index.html b/index.html
--- a/index.html
+++ b/index.html
@@ -72,0 +73 @@
+      <button class="btn ghost" id="logsBtn">Mga log ko</button>
@@ -82,0 +84,11 @@
+<main id="logs" class="screen" hidden>
+  <header class="bar"><button class="back" data-home aria-label="Bumalik">&#8592;</button><h2>Mga log ko</h2></header>
+  <div class="months">
+    <button class="back" id="prevMonth" aria-label="Nakaraang buwan">&#8249;</button>
+    <strong id="monthName" aria-live="polite"></strong>
+    <button class="back" id="nextMonth" aria-label="Susunod na buwan">&#8250;</button>
+  </div>
+  <p id="logsMsg" class="hint center" role="status"></p>
+  <div id="logsList"></div>
+</main>
+
diff --git a/style.css b/style.css
--- a/style.css
+++ b/style.css
@@ -45,0 +46,8 @@ input:not([type=checkbox]) { display: block; width: 100%; margin-top: 6px; paddi
+.months { display: flex; align-items: center; justify-content: space-between; padding: 0 12px 8px; font-size: 18px; }
+.months .back:disabled { opacity: .3; }
+#logsList { padding: 0 24px 32px; }
+.day { background: var(--paper); border: 1px solid var(--line); border-radius: 14px; padding: 14px 16px; margin-top: 12px; }
+.day h3 { margin: 0; font-size: 16px; }
+.log { display: grid; grid-template-columns: 84px 1fr; gap: 2px 12px; margin-top: 10px; }
+.log b { font-variant-numeric: tabular-nums; text-align: right; }
+.log small { grid-column: 1 / -1; font-size: 14px; color: var(--muted); }
diff --git a/sw.js b/sw.js
--- a/sw.js
+++ b/sw.js
@@ -2 +2 @@
-const CACHE = 'face-attendance-v2';
+const CACHE = 'face-attendance-v3';
PATCH
rm -f setup.sh
