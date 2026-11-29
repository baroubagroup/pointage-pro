// Watillo Enterprise — Désinstallation propre de l'ancien Service Worker PWA
// Les utilisateurs disposent désormais des 2 applications Android natives Watillo & Watillo Gérant.
self.addEventListener('install', () => {
  self.skipWaiting();
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches.keys()
      .then((keys) => Promise.all(keys.map((key) => caches.delete(key))))
      .then(() => self.registration.unregister())
      .then(() => self.clients.matchAll({ type: 'window' }))
      .then((clients) => {
        clients.forEach((client) => {
          if ('navigate' in client) client.navigate(client.url);
        });
      })
  );
});
