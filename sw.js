// Palitan ang version number kapag may binago sa lib/ o models/.
const CACHE = 'face-attendance-v7';
const FILES = [
  './', 'index.html', 'style.css', 'app.js', 'config.js', 'manifest.webmanifest', 'icon-192.png', 'icon-512.png', 'logo.svg',
  'lib/face-api.js',
  'lib/mesh/face_mesh.js', 'lib/mesh/face_mesh.binarypb', 'lib/mesh/face_mesh_solution_packed_assets_loader.js',
  'lib/mesh/face_mesh_solution_packed_assets.data', 'lib/mesh/face_mesh_solution_simd_wasm_bin.js', 'lib/mesh/face_mesh_solution_simd_wasm_bin.wasm',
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
