// Guarda la app en el equipo para que abra aunque no haya internet.
// Primero intenta la red (para tener siempre la última versión) y si no hay, usa la copia guardada.
// Solo borra sus propias copias viejas: comparte el dominio con la Libreta de fiado.
const CACHE = 'docs-vehiculos-v20';
const ARCHIVOS = ['./', './index.html', './ver.html', './subir.html', './comun.js?v=2', './vendor/pdfjs/pdf.min.js', './vendor/pdfjs/pdf.worker.min.js', './config.js?v=5', './manifest.webmanifest', './icono.svg', './icono-192.png', './icono-512.png', './vendor/fonts/inter.woff2'];

self.addEventListener('install', e => {
  e.waitUntil(caches.open(CACHE).then(c => c.addAll(ARCHIVOS)).catch(() => {}));
  self.skipWaiting();
});
self.addEventListener('activate', e => {
  e.waitUntil(caches.keys().then(ks => Promise.all(ks.filter(k => k.startsWith('docs-vehiculos-') && k !== CACHE).map(k => caches.delete(k)))));
  self.clients.claim();
});
self.addEventListener('fetch', e => {
  const u = new URL(e.request.url);
  if (e.request.method !== 'GET' || u.origin !== location.origin) return;   // Supabase y otros sitios no pasan por aquí
  e.respondWith(
    fetch(e.request)
      .then(r => { if (r.ok) { const copia = r.clone(); caches.open(CACHE).then(c => c.put(e.request, copia)); } return r; })
      .catch(() => caches.match(e.request, { ignoreSearch: true }).then(r => r || caches.match('./index.html')))
  );
});
