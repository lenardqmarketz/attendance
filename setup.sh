#!/bin/bash
set -euo pipefail
export LC_ALL=C
T=$(mktemp -d)
npm pack @mediapipe/face_mesh@0.4.1633559619 --pack-destination "$T"
tar xzf "$T"/*.tgz -C "$T"
mkdir -p lib/mesh
cp "$T"/package/face_mesh.js "$T"/package/face_mesh.binarypb "$T"/package/face_mesh_solution_* lib/mesh/
chmod 644 lib/mesh/*
(cd lib/mesh && cat * | sha256sum) | grep -q c0a79e275b4a1ed2e76b320b13924c70dd7d72565051c357a68fad4500207f23
git apply --unidiff-zero <<'PATCH'
diff --git a/app.js b/app.js
--- a/app.js
+++ b/app.js
@@ -143,0 +144,50 @@
+/* ---------- BLINK MODEL ---------- */
+let mesh = null, meshReady = null, meshFace = null;
+/** Sinusundan ang mata para makita ang pagpikit. Kapag ayaw mag-load, pagtingin sa gilid ang gagamitin. */
+function loadMesh() {
+  meshReady ??= (async () => {
+    const m = new FaceMesh({ locateFile: f => 'lib/mesh/' + f });
+    m.setOptions({ maxNumFaces: 1, refineLandmarks: true, minDetectionConfidence: 0.5, minTrackingConfidence: 0.5 });
+    m.onResults(r => { meshFace = r.multiFaceLandmarks && r.multiFaceLandmarks[0]; });
+    await m.initialize();
+    mesh = m;
+  })().catch(err => { meshReady = null; throw err; });
+  return meshReady;
+}
+
+/** Bukas ng mata: taas hati sa lapad. Mga 0.25 kapag dilat, mga 0.06 kapag pikit. */
+function eyes(p) {
+  const w = video.videoWidth, h = video.videoHeight;
+  const d = (a, b) => Math.hypot((p[a].x - p[b].x) * w, (p[a].y - p[b].y) * h);
+  return {
+    open: Math.max((d(160, 144) + d(158, 153)) / (2 * d(33, 133)), (d(385, 380) + d(387, 373)) / (2 * d(362, 263))),
+    shape: d(10, 152) / d(234, 454),
+    size: d(234, 454) / Math.min(w, h),
+    cx: p[1].x
+  };
+}
+
+/** Naghihintay ng dilat, pikit, tapos dilat ulit. Hindi binibilang kapag gumalaw lang ang buong litrato. */
+function blinkCheck() {
+  let seen = [], closedAt = 0;
+  return {
+    reset() { seen = []; closedAt = 0; },
+    add(e) {
+      const mid = k => seen.map(x => x[k]).sort((a, b) => a - b)[seen.length >> 1];
+      if (seen.length >= 4) {
+        const open = mid('open');
+        if (Math.abs(e.shape / mid('shape') - 1) > 0.15) { this.reset(); return false; }
+        if (closedAt) {
+          if (Date.now() - closedAt > 4000) this.reset();
+          else if (e.open > open * 0.75) return true;
+          return false;
+        }
+        if (e.open < open * 0.6) { closedAt = Date.now(); return false; }
+      }
+      if (e.open > 0.12) seen.push(e);
+      if (seen.length > 12) seen.shift();
+      return false;
+    }
+  };
+}
+
@@ -187 +237 @@
-  try { await loadModels(); } catch (err) {
+  try { await Promise.all([loadModels(), Promise.race([loadMesh(), wait(30000)]).catch(console.warn)]); } catch (err) {
@@ -214,0 +265,6 @@
+const opts = new faceapi.TinyFaceDetectorOptions({ inputSize: 224, scoreThreshold: 0.5 });
+const lost = () => say(tooDark() ? 'Too dark. Move to a brighter spot or raise your screen brightness.' : 'Place your face inside the oval.');
+
+/** Ibinabalik ang problema sa puwesto ng mukha, o '' kapag maayos */
+const placing = (size, cx) => size < 0.25 ? 'Move a little closer.' : size > 0.9 ? 'Move back a little.' : cx < 0.22 || cx > 0.78 ? 'Center your face.' : '';
+
@@ -216,3 +271,0 @@
-  const opts = new faceapi.TinyFaceDetectorOptions({ inputSize: 224, scoreThreshold: 0.5 });
-  const turnLeft = Math.random() < 0.5;
-  let step = 'front', lostAt = 0, samples = [], photo = '';
@@ -220,2 +273,12 @@
-    await wait(30);
-    if (id !== scanId) return;
+    if (!await (mesh ? waitBlink(id) : waitTurn(id))) return;
+    if (await capture(id)) return showPreview();
+  }
+}
+
+async function waitBlink(id) {
+  const blink = blinkCheck();
+  const start = Date.now();
+  let lostAt = 0;
+  while (id === scanId) {
+    await wait(0);
+    if (id !== scanId) return false;
@@ -223,2 +286,20 @@
-    const faces = await faceapi.detectAllFaces(video, opts).withFaceLandmarks();
-    if (id !== scanId) return;
+    meshFace = null;
+    try { await mesh.send({ image: video }); } catch (err) {
+      console.error(err);
+      mesh = null;
+      return waitTurn(id);
+    }
+    if (id !== scanId) return false;
+    if (!meshFace) {
+      lostAt ||= Date.now();
+      if (Date.now() - lostAt > 400) { blink.reset(); lost(); }
+      continue;
+    }
+    lostAt = 0;
+    const e = eyes(meshFace), problem = placing(e.size, e.cx);
+    if (problem) { blink.reset(); say(problem); continue; }
+    say(Date.now() - start < 7000 ? 'Blink your eyes.' : 'Close your eyes for a second, then open them.', true);
+    if (blink.add(e)) return true;
+  }
+  return false;
+}
@@ -226,2 +307,10 @@
-    if (faces.length !== 1) {
-      // Uulit sa simula kapag nawala ang mukha, para hindi mapalitan ng ibang tao sa gitna ng scan
+/** Pamalit kapag hindi gumana ang blink model sa phone: lumingon nang bahagya, kahit saang gilid */
+async function waitTurn(id) {
+  let front = false, lostAt = 0;
+  while (id === scanId) {
+    await wait(30);
+    if (id !== scanId) return false;
+    if (video.readyState < 2) continue;
+    const face = await faceapi.detectSingleFace(video, opts).withFaceLandmarks();
+    if (id !== scanId) return false;
+    if (!face) {
@@ -229,2 +318,2 @@
-      if (faces.length > 1 || Date.now() - lostAt > 1500) { step = 'front'; samples = []; }
-      say(faces.length ? 'Only one face should be in view.' : tooDark() ? 'Too dark. Move to a brighter spot or raise your screen brightness.' : 'Place your face inside the oval.');
+      if (Date.now() - lostAt > 1500) front = false;
+      lost();
@@ -234,28 +323,26 @@
-    const face = faces[0], box = face.detection.box;
-    const size = box.width / Math.min(video.videoWidth, video.videoHeight);
-    const cx = (box.x + box.width / 2) / video.videoWidth;
-    if (size < 0.28) { samples = []; say('Move a little closer.'); continue; }
-    if (size > 0.85) { samples = []; say('Move back a little.'); continue; }
-    if (cx < 0.25 || cx > 0.75) { samples = []; say('Center your face.'); continue; }
-
-    const y = yaw(face.landmarks), front = y > 0.38 && y < 0.62;
-    if (step === 'front') {
-      say('Look straight at the camera.', front);
-      if (front) step = 'turn';
-    } else if (step === 'turn') {
-      say(turnLeft ? 'Slowly turn your head to your left.' : 'Slowly turn your head to your right.', true);
-      if (turnLeft ? y > 0.67 : y < 0.33) step = 'final';
-    } else {
-      say('Face forward again and hold still.', front);
-      if (!front) { samples = []; continue; }
-      const full = await faceapi.detectSingleFace(video, opts).withFaceLandmarks().withFaceDescriptor();
-      if (id !== scanId) return;
-      if (!full) { samples = []; continue; }
-      const fy = yaw(full.landmarks);
-      if (fy <= 0.38 || fy >= 0.62) { samples = []; continue; }
-      samples.push(full.descriptor);
-      if (samples.length === 1) photo = grabPhoto();
-      if (samples.length < 3) continue;
-      const descriptor = Array.from(samples[0], (_, i) => (samples[0][i] + samples[1][i] + samples[2][i]) / 3);
-      shot = { descriptor, photo, at: Date.now(), recordId: newId() };
-      return showPreview();
+    const box = face.detection.box, y = yaw(face.landmarks);
+    const problem = placing(box.width / Math.min(video.videoWidth, video.videoHeight), (box.x + box.width / 2) / video.videoWidth);
+    if (problem) { say(problem); continue; }
+    if (y > 0.38 && y < 0.62) front = true;
+    say(front ? 'Turn your head slightly to one side.' : 'Look straight at the camera.', front);
+    if (front && (y > 0.67 || y < 0.33)) return true;
+  }
+  return false;
+}
+
+/** Kinukuha ang photo at face data. Bumabalik sa simula kapag nawala ang mukha o may ibang tao. */
+async function capture(id) {
+  const need = job.kind === 'register' ? 3 : 2, samples = [], until = Date.now() + 8000;
+  let photo = '', lostAt = 0;
+  while (id === scanId && Date.now() < until) {
+    say('Look at the camera and hold still.', true);
+    await wait(30);
+    if (id !== scanId) return false;
+    const frame = grabPhoto();
+    const faces = await faceapi.detectAllFaces(video, opts).withFaceLandmarks().withFaceDescriptors();
+    if (id !== scanId) return false;
+    if (faces.length > 1) { say('Only one face should be in view.'); await wait(800); return false; }
+    if (!faces.length) {
+      lostAt ||= Date.now();
+      if (Date.now() - lostAt > 1000) return false;
+      continue;
@@ -262,0 +350,9 @@
+    lostAt = 0;
+    const y = yaw(faces[0].landmarks);
+    if (y <= 0.35 || y >= 0.65) continue;
+    samples.push(faces[0].descriptor);
+    photo ||= frame;
+    if (samples.length < need) continue;
+    const descriptor = Array.from(samples[0], (_, i) => samples.reduce((t, d) => t + d[i], 0) / need);
+    shot = { descriptor, photo, at: Date.now(), recordId: newId() };
+    return true;
@@ -263,0 +360 @@
+  return false;
@@ -502 +599 @@
-loadModels().catch(console.warn);
+loadModels().then(loadMesh).catch(console.warn);
diff --git a/index.html b/index.html
--- a/index.html
+++ b/index.html
@@ -134,0 +135 @@
+<script src="lib/mesh/face_mesh.js" defer></script>
diff --git a/sw.js b/sw.js
--- a/sw.js
+++ b/sw.js
@@ -2 +2 @@
-const CACHE = 'face-attendance-v6';
+const CACHE = 'face-attendance-v7';
@@ -5,0 +6,2 @@
+  'lib/mesh/face_mesh.js', 'lib/mesh/face_mesh.binarypb', 'lib/mesh/face_mesh_solution_packed_assets_loader.js',
+  'lib/mesh/face_mesh_solution_packed_assets.data', 'lib/mesh/face_mesh_solution_simd_wasm_bin.js', 'lib/mesh/face_mesh_solution_simd_wasm_bin.wasm',
PATCH
rm -f setup.sh
