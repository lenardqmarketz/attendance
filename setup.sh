#!/bin/bash
set -euo pipefail
git apply --unidiff-zero <<'PATCH'
diff --git a/app.js b/app.js
--- a/app.js
+++ b/app.js
@@ -43 +43 @@
-    throw new ApiError('NETWORK', 'Hindi maabot ang server. I-check ang internet.');
+    throw new ApiError('NETWORK', 'Can\'t reach the server. Check your internet.');
@@ -46,0 +47,16 @@
+/* ---------- POPUP ---------- */
+/** Sariling popup para walang lumabas na web address. May Cancel lang kapag may "yes" na label. */
+function popup(title, text, yes) {
+  const box = $('popup');
+  if (box.open) box.close('');
+  $('popupTitle').textContent = title;
+  $('popupText').textContent = text;
+  $('popupYes').textContent = yes || 'OK';
+  $('popupNo').hidden = !yes;
+  $('popupYes').onclick = () => box.close('yes');
+  $('popupNo').onclick = () => box.close('');
+  box.returnValue = '';
+  box.showModal();
+  return new Promise(done => { box.addEventListener('close', () => done(box.returnValue === 'yes'), { once: true }); });
+}
+
@@ -62 +78 @@
-  refreshMe();
+  update();
@@ -76 +92 @@
-  $('lastPunch').textContent = last ? `Huling record: ${last.type}, ${fmtDate(last.time)}, ${fmtTime(last.time)}` : '';
+  $('lastPunch').textContent = last ? `Last record: ${last.type}, ${fmtDate(last.time)}, ${fmtTime(last.time)}` : '';
@@ -79 +95 @@
-  $('queueText').textContent = `${n} record na hindi pa naipapadala`;
+  $('queueText').textContent = `${n} ${n === 1 ? 'record' : 'records'} not sent yet`;
@@ -88 +104,3 @@
-setInterval(() => { if (current === 'home' && !document.hidden) refreshMe(); }, 300000);
+setInterval(() => { if (current === 'home' && !document.hidden) update(); }, 300000);
+
+const update = () => { if (session && read(QUEUE, []).length) sync(); else refreshMe(); };
@@ -103 +121 @@
-      if (current === 'home') { goHome(); alert(err.message); }
+      if (current === 'home') { goHome(); popup('Please note', err.message); }
@@ -154 +172 @@
-  say('Binubuksan ang camera…');
+  say('Opening the camera…');
@@ -165,2 +183,2 @@
-      ? 'Naka-block ang camera. I-allow ito sa permissions ng browser, tapos subukan ulit.'
-      : 'Hindi mabuksan ang camera. Isara ang ibang app na gumagamit nito, tapos subukan ulit.');
+      ? 'The camera is blocked. Allow it in your phone settings, then try again.'
+      : 'The camera didn\'t open. Close other apps that use it, then try again.');
@@ -168 +186 @@
-  say('Inihahanda ang face scan…');
+  say('Preparing the face scan…');
@@ -171 +189 @@
-    if (id === scanId) say('Hindi na-load ang face scan. I-check ang internet, tapos buksan ulit ang app.');
+    if (id === scanId) say('The face scan didn\'t load. Check your internet, then reopen the app.');
@@ -176 +194 @@
-    if (id === scanId) say('Nagka-problema ang scan. Isara at subukan ulit.');
+    if (id === scanId) say('The scan ran into a problem. Close it and try again.');
@@ -212 +230 @@
-      say(faces.length ? 'Isang mukha lang dapat ang nasa camera.' : tooDark() ? 'Masyadong madilim. Itodo ang brightness ng phone at lumapit.' : 'Ilagay ang mukha sa loob ng bilog.');
+      say(faces.length ? 'Only one face should be in view.' : tooDark() ? 'Too dark. Move to a brighter spot or raise your screen brightness.' : 'Place your face inside the oval.');
@@ -219,3 +237,3 @@
-    if (size < 0.28) { samples = []; say('Lumapit nang kaunti.'); continue; }
-    if (size > 0.85) { samples = []; say('Lumayo nang kaunti.'); continue; }
-    if (cx < 0.25 || cx > 0.75) { samples = []; say('Igitna ang mukha.'); continue; }
+    if (size < 0.28) { samples = []; say('Move a little closer.'); continue; }
+    if (size > 0.85) { samples = []; say('Move back a little.'); continue; }
+    if (cx < 0.25 || cx > 0.75) { samples = []; say('Center your face.'); continue; }
@@ -225 +243 @@
-      say('Tumingin nang diretso sa camera.', front);
+      say('Look straight at the camera.', front);
@@ -228 +246 @@
-      say(turnLeft ? 'Dahan-dahang lumingon sa kaliwa mo.' : 'Dahan-dahang lumingon sa kanan mo.', true);
+      say(turnLeft ? 'Slowly turn your head to your left.' : 'Slowly turn your head to your right.', true);
@@ -231 +249 @@
-      say('Humarap ulit at huwag gumalaw.', front);
+      say('Face forward again and hold still.', front);
@@ -273 +291 @@
-    $('gpsText').textContent = 'Kinukuha ang location…';
+    $('gpsText').textContent = 'Getting your location…';
@@ -276 +294 @@
-      $('gpsText').textContent = g ? `Nakuha ang location (±${Math.round(g.acc)} m)` : 'Walang GPS. I-on ang location at mag-Retry, o i-submit para i-review ng admin.';
+      $('gpsText').textContent = g ? `Location found (±${Math.round(g.acc)} m)` : 'No GPS. Turn on location and tap Retry, or submit for admin review.';
@@ -285 +303 @@
-  $('submitBtn').textContent = on ? 'Ipinapadala…' : 'Submit';
+  $('submitBtn').textContent = on ? 'Sending…' : 'Submit';
@@ -291 +309 @@
-    $('previewError').textContent = 'Luma na ang scan na ito. Pindutin ang Retry.';
+    $('previewError').textContent = 'This scan has expired. Tap Retry.';
@@ -307 +325 @@
-    if (err.code === 'AUTH' || err.code === 'INACTIVE') { alert(err.message); setSession(null); goHome(); }
+    if (err.code === 'AUTH' || err.code === 'INACTIVE') { popup('Please note', err.message); setSession(null); goHome(); }
@@ -312 +330 @@
-  const r = await api('register', { empNo: job.empNo, pin: job.pin, consent: true, descriptor: shot.descriptor, photo: shot.photo });
+  const r = await api('register', { empNo: job.empNo, fullName: job.fullName, nickname: job.nickname, pin: job.pin, consent: true, descriptor: shot.descriptor, photo: shot.photo });
@@ -315 +333 @@
-  result('', 'Registered ka na', 'Hintayin ang approval ng admin bago ka makapag-time in.', r.name);
+  result('', 'You\'re registered', 'Wait for admin approval before you time in.', r.name);
@@ -330 +348 @@
-    result(color, fmtTime(r.time), [r.location, r.status === 'For Review' ? 'Naka-tag para sa review ng admin.' : ''].filter(Boolean).join('. '), label + ' saved');
+    result(color, fmtTime(r.time), [r.location, r.status === 'For Review' ? 'Marked for admin review.' : ''].filter(Boolean).join('. '), label + ' saved');
@@ -332 +350 @@
-    if (err.code !== 'NETWORK') throw err;
+    if (err.code !== 'NETWORK' && err.code !== 'BUSY') throw err;
@@ -336 +354 @@
-    if (!write(QUEUE, q)) throw new ApiError('FULL', 'Hindi naitabi ang record. Puno na ang storage. Kumonekta sa internet at subukan ulit.');
+    if (!write(QUEUE, q)) throw new ApiError('FULL', 'The record was not saved because phone storage is full. Connect to the internet and try again.');
@@ -338 +356 @@
-    result(color, fmtTime(shot.at), 'Walang internet. Nakatabi muna ito sa phone at ipapadala kapag may signal at bukas ang app.', label + ' hindi pa naipapadala');
+    result(color, fmtTime(shot.at), (err.code === 'BUSY' ? 'The server is busy.' : 'Can\'t reach the server.') + ' Saved on this phone for now. It will be sent automatically while the app is open and online.', label + ' not sent yet');
@@ -363 +381 @@
-      if (rec.empNo !== session.empNo) { problem = `May record si Employee ${rec.empNo}. Siya dapat ang mag-login para maipadala ito.`; continue; }
+      if (rec.empNo !== session.empNo) { problem = `Employee ${rec.empNo} has an unsent record. They need to log in to send it.`; continue; }
@@ -382 +400 @@
-const NOTES = { 'For Review': 'Nire-review ng admin', 'Late Sync': 'Offline scan, na-late ang padala' };
+const NOTES = { 'For Review': 'Under admin review', 'Late Sync': 'Offline scan, sent late' };
@@ -386 +404 @@
-    .map(q => ({ type: q.type === 'IN' ? 'Time In' : 'Time Out', time: q.capturedAt, location: '', status: 'Hindi pa naipapadala' }));
+    .map(q => ({ type: q.type === 'IN' ? 'Time In' : 'Time Out', time: q.capturedAt, location: '', status: 'Not sent yet' }));
@@ -409 +427 @@
-  $('logsMsg').textContent = 'Kinukuha ang mga log…';
+  $('logsMsg').textContent = 'Loading your logs…';
@@ -414 +432 @@
-    $('logsMsg').textContent = drawLogs(r.logs) ? '' : 'Walang log sa buwang ito.';
+    $('logsMsg').textContent = drawLogs(r.logs) ? '' : 'No logs this month.';
@@ -418 +436 @@
-    if (current === 'logs' && (err.code === 'AUTH' || err.code === 'INACTIVE')) { setSession(null); goHome(); alert(err.message); }
+    if (current === 'logs' && (err.code === 'AUTH' || err.code === 'INACTIVE')) { setSession(null); goHome(); popup('Please note', err.message); }
@@ -444,3 +462,3 @@
-$('switchBtn').onclick = () => {
-  if (read(QUEUE, []).length) return alert('May record pang hindi naipapadala. Ipadala muna ito bago mag-logout.');
-  if (confirm('Mag-logout sa phone na ito? Kakailanganin ang PIN para makabalik.')) { setSession(null); goHome(); }
+$('switchBtn').onclick = async () => {
+  if (read(QUEUE, []).length) return popup('Unsent records', 'Send your unsent records before you log out.');
+  if (await popup('Log out?', 'You will need your Employee Number and PIN to log back in.', 'Log out')) { setSession(null); goHome(); }
@@ -448,0 +467 @@
+const NAME = /^[A-Za-zÀ-ɏ][A-Za-zÀ-ɏ .,'-]*$/;
@@ -452,4 +471,6 @@
-  const problem = !v('empNo') ? 'Ilagay ang Employee Number.'
-    : !/^\d{6}$/.test(v('pin')) ? 'Dapat 6 na numero ang PIN.'
-    : v('pin') !== v('pin2') ? 'Hindi magkapareho ang PIN.'
-    : !f.elements.consent.checked ? 'Kailangan ang consent para makapag-register.' : '';
+  const problem = !v('empNo') ? 'Enter your Employee Number.'
+    : !NAME.test(v('fullName')) ? 'Enter your full name, letters only.'
+    : !NAME.test(v('nickname')) ? 'Enter your nickname, letters only.'
+    : !/^\d{6}$/.test(v('pin')) ? 'Your PIN must be 6 digits.'
+    : v('pin') !== v('pin2') ? 'The PINs don\'t match.'
+    : !f.elements.consent.checked ? 'Please agree to the privacy notice to register.' : '';
@@ -457 +478 @@
-  if (!problem) startScan({ kind: 'register', title: 'Face registration', empNo: v('empNo'), pin: v('pin') });
+  if (!problem) startScan({ kind: 'register', title: 'Face registration', empNo: v('empNo'), fullName: v('fullName'), nickname: v('nickname'), pin: v('pin') });
@@ -464 +485 @@
-  btn.disabled = true; btn.textContent = 'Nagla-login…';
+  btn.disabled = true; btn.textContent = 'Logging in…';
@@ -472 +493 @@
-  finally { btn.disabled = false; btn.textContent = 'Mag-login'; }
+  finally { btn.disabled = false; btn.textContent = 'Log in'; }
@@ -480 +501 @@
-if (!/^https?:\/\//.test(CFG.API_URL)) alert('Hindi pa naka-set ang API_URL sa config.js');
+if (!/^https?:\/\//.test(CFG.API_URL)) popup('Setup', 'API_URL is not set in config.js');
diff --git a/index.html b/index.html
--- a/index.html
+++ b/index.html
@@ -2 +2 @@
-<html lang="fil">
+<html lang="en">
@@ -18 +18 @@
-    <p>Time in at time out gamit ang mukha mo.</p>
+    <p>Time in and out using your face.</p>
@@ -21,2 +21,2 @@
-    <button class="btn primary" data-go="register">Mag-register</button>
-    <button class="btn ghost" data-go="login">Mag-login</button>
+    <button class="btn primary" data-go="register">Register</button>
+    <button class="btn ghost" data-go="login">Log in</button>
@@ -27 +27 @@
-  <header class="bar"><button class="back" data-home aria-label="Bumalik">&#8592;</button><h2>Register</h2></header>
+  <header class="bar"><button class="back" data-home aria-label="Back">&#8592;</button><h2>Register</h2></header>
@@ -30,2 +30,4 @@
-    <label>Gumawa ng 6-digit PIN<input name="pin" type="password" inputmode="numeric" maxlength="6" autocomplete="new-password" required></label>
-    <label>Ulitin ang PIN<input name="pin2" type="password" inputmode="numeric" maxlength="6" autocomplete="new-password" required></label>
+    <label>Full name<input name="fullName" autocomplete="name" autocapitalize="words" maxlength="60" required></label>
+    <label>Nickname (shown in the app)<input name="nickname" autocomplete="nickname" autocapitalize="words" maxlength="20" required></label>
+    <label>Create a 6-digit PIN<input name="pin" type="password" inputmode="numeric" maxlength="6" autocomplete="new-password" required></label>
+    <label>Confirm PIN<input name="pin2" type="password" inputmode="numeric" maxlength="6" autocomplete="new-password" required></label>
@@ -34,3 +36,3 @@
-      <p>Kinokolekta ng <span data-company></span> ang Employee Number, photo, face data (128 na numerong kumakatawan sa mukha mo), GPS location, at oras ng iyong time in at time out.</p>
-      <p>Para lang ito sa attendance at pag-verify ng pagkakakilanlan. Mga awtorisadong admin at HR lang ang may access. Kinukuha lang ang location habang nag-i-scan.</p>
-      <p>Pwede mong hilingin na makita, itama, o burahin ang data mo, o bawiin ang consent mo. Kontakin ang <span data-privacy></span>.</p>
+      <p><span data-company></span> collects your Employee Number, name, nickname, photo, face data (128 numbers that represent your face), GPS location, and the time you clock in and out.</p>
+      <p>This is used only for attendance and to verify your identity. Only authorized admin and HR staff have access. Your location is taken only while you scan.</p>
+      <p>You can ask to see, correct, or delete your data, or withdraw your consent. Contact the <span data-privacy></span>.</p>
@@ -38 +40 @@
-    <label class="check"><input type="checkbox" name="consent"> <span>Nabasa ko ang privacy notice at pumapayag akong gamitin ang mukha at location ko para sa attendance.</span></label>
+    <label class="check"><input type="checkbox" name="consent"> <span>I have read the privacy notice and agree to the use of my face and location for attendance.</span></label>
@@ -40 +42 @@
-    <button class="btn primary">Ituloy sa face scan</button>
+    <button class="btn primary">Continue to face scan</button>
@@ -45 +47 @@
-  <header class="bar"><button class="back" data-home aria-label="Bumalik">&#8592;</button><h2>Login</h2></header>
+  <header class="bar"><button class="back" data-home aria-label="Back">&#8592;</button><h2>Log in</h2></header>
@@ -49 +51 @@
-    <p class="hint">Isang phone lang ang pwedeng naka-login. Mala-logout ang luma mong phone.</p>
+    <p class="hint">You can be logged in on one phone only. Your old phone will be logged out.</p>
@@ -51 +53 @@
-    <button class="btn primary">Mag-login</button>
+    <button class="btn primary">Log in</button>
@@ -66,3 +68,3 @@
-      <strong>Hinihintay ang approval</strong>
-      <p>Kailangan munang i-approve ng admin ang registration mo.</p>
-      <button class="btn ghost" id="refreshBtn">I-check ulit</button>
+      <strong>Waiting for approval</strong>
+      <p>An admin needs to approve your registration first.</p>
+      <button class="btn ghost" id="refreshBtn">Check again</button>
@@ -73 +75 @@
-      <button class="btn ghost" id="logsBtn">Mga log ko</button>
+      <button class="btn ghost" id="logsBtn">My logs</button>
@@ -78 +80 @@
-      <button class="btn ghost" id="syncBtn">Ipadala ngayon</button>
+      <button class="btn ghost" id="syncBtn">Send now</button>
@@ -80 +82 @@
-    <button class="link" id="switchBtn">Mag-logout sa phone na ito</button>
+    <button class="link" id="switchBtn">Log out of this phone</button>
@@ -85 +87 @@
-  <header class="bar"><button class="back" data-home aria-label="Bumalik">&#8592;</button><h2>Mga log ko</h2></header>
+  <header class="bar"><button class="back" data-home aria-label="Back">&#8592;</button><h2>My logs</h2></header>
@@ -87 +89 @@
-    <button class="back" id="prevMonth" aria-label="Nakaraang buwan">&#8249;</button>
+    <button class="back" id="prevMonth" aria-label="Previous month">&#8249;</button>
@@ -89 +91 @@
-    <button class="back" id="nextMonth" aria-label="Susunod na buwan">&#8250;</button>
+    <button class="back" id="nextMonth" aria-label="Next month">&#8250;</button>
@@ -96 +98 @@
-  <header class="bar"><button class="back" data-home aria-label="Ikansela">&#10005;</button><h2 id="scanTitle"></h2></header>
+  <header class="bar"><button class="back" data-home aria-label="Cancel">&#10005;</button><h2 id="scanTitle"></h2></header>
@@ -105,2 +107,2 @@
-  <header class="bar"><button class="back" data-home aria-label="Ikansela">&#10005;</button><h2 id="previewTitle"></h2></header>
-  <img id="previewImg" alt="Nakuhang photo">
+  <header class="bar"><button class="back" data-home aria-label="Cancel">&#10005;</button><h2 id="previewTitle"></h2></header>
+  <img id="previewImg" alt="Captured photo">
@@ -112 +114 @@
-    <button class="link" id="reviewBtn" hidden>Ipadala para i-review ng admin</button>
+    <button class="link" id="reviewBtn" hidden>Send for admin review</button>
@@ -122 +124 @@
-  <div class="stack bottom"><button class="btn primary" data-home>Okay</button></div>
+  <div class="stack bottom"><button class="btn primary" data-home>OK</button></div>
@@ -124,0 +127,6 @@
+<dialog id="popup">
+  <h2 id="popupTitle"></h2>
+  <p id="popupText"></p>
+  <div><button class="btn ghost" id="popupNo">Cancel</button><button class="btn primary" id="popupYes"></button></div>
+</dialog>
+
diff --git a/style.css b/style.css
--- a/style.css
+++ b/style.css
@@ -53,0 +54,6 @@
+dialog { width: calc(100% - 48px); max-width: 400px; border: 0; border-radius: 20px; padding: 24px; color: var(--ink); background: var(--paper); }
+dialog::backdrop { background: rgba(20, 22, 40, .6); }
+dialog h2 { margin: 0; font-size: 20px; }
+dialog p { margin: 8px 0 20px; }
+dialog div { display: flex; gap: 12px; }
+dialog .btn { flex: 1; }
diff --git a/sw.js b/sw.js
--- a/sw.js
+++ b/sw.js
@@ -2 +2 @@
-const CACHE = 'face-attendance-v5';
+const CACHE = 'face-attendance-v6';
PATCH
rm -f setup.sh
