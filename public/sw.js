// Service worker de Veltrix: permite instalar la app, abrirla al instante y usarla sin internet.
// Nunca guarda datos del negocio (Supabase, /api): solo la "cáscara" de la app (páginas y archivos).
const VERSION = 'veltrix-v6';
const SHELL = ['/offline.html', '/icons/icon-192.png', '/icons/icon-512.png', '/app', '/ingresar'];

self.addEventListener('install', (event) => {
  event.waitUntil(caches.open(VERSION).then((c) => c.addAll(SHELL)).then(() => self.skipWaiting()));
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches.keys()
      .then((keys) => Promise.all(keys.filter((k) => k !== VERSION).map((k) => caches.delete(k))))
      .then(() => self.clients.claim()),
  );
});

self.addEventListener('fetch', (event) => {
  const req = event.request;
  if (req.method !== 'GET') return;
  const url = new URL(req.url);
  if (url.origin !== self.location.origin) return; // Supabase y otros: siempre directo a la red
  if (url.pathname.startsWith('/api/')) return;

  // Archivos estáticos con versión en el nombre: primero caché
  if (url.pathname.startsWith('/_next/static/') || url.pathname.startsWith('/icons/')) {
    event.respondWith(
      caches.match(req).then((hit) => hit || fetch(req).then((res) => {
        if (res.ok) { const copy = res.clone(); caches.open(VERSION).then((c) => c.put(req, copy)); }
        return res;
      })),
    );
    return;
  }

  // Páginas: se muestra al instante la última copia guardada y se actualiza en segundo plano.
  // Las páginas son la cáscara de la app (los datos llegan aparte), así que una copia anterior es segura;
  // si se publicó una versión nueva, la app lo detecta (/api/version) y se recarga sola.
  // Sin copia guardada: la red; sin internet, la página "sin conexión".
  if (req.mode === 'navigate') {
    event.respondWith((async () => {
      const cache = await caches.open(VERSION);
      const hit = await cache.match(req);
      const red = fetch(req).then((res) => {
        // Las redirecciones no se guardan: Safari no acepta abrir una página redirigida desde el service worker
        if (res.ok && !res.redirected) cache.put(req, res.clone());
        return res;
      });
      if (hit) { event.waitUntil(red.catch(() => {})); return hit; }
      try { return await red; } catch { return (await cache.match('/offline.html')) || Response.error(); }
    })());
  }
});

// Avisos push de pedidos de la tienda (llegan aunque la app esté cerrada)
self.addEventListener('push', (event) => {
  let d = {};
  try { d = event.data ? event.data.json() : {}; } catch { /* sin datos */ }
  event.waitUntil(self.registration.showNotification(d.title || 'Veltrix', {
    body: d.body || '', tag: d.tag || 'veltrix', icon: '/icons/icon-192.png', badge: '/icons/icon-192.png',
    data: { url: d.url || '/dashboard' }, renotify: true,
  }));
});

self.addEventListener('notificationclick', (event) => {
  event.notification.close();
  const target = (event.notification.data && event.notification.data.url) || '/dashboard';
  event.waitUntil(self.clients.matchAll({ type: 'window', includeUncontrolled: true }).then((list) => {
    for (const c of list) {
      if (c.url.startsWith(self.location.origin) && 'focus' in c) { c.navigate(target); return c.focus(); }
    }
    return self.clients.openWindow(target);
  }));
});
