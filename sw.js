// EduKongo : garde l'application disponible sans réseau (les données restent gérées par l'app).
const CACHE = "edukongo-v3";

self.addEventListener("install", event => {
  event.waitUntil((async () => {
    const cache = await caches.open(CACHE);
    const page = await fetch("/", { cache: "reload" });
    const html = await page.clone().text();
    const assets = [...html.matchAll(/(?:src|href)=["']([^"']+\.(?:js|css))(?:\?[^"']*)?["']/g)]
      .map(match => new URL(match[1], self.location.origin).href)
      .filter(url => new URL(url).origin === self.location.origin);
    await cache.put("/", page);
    await cache.addAll(assets);
    await self.skipWaiting();
  })());
});

self.addEventListener("activate", event => {
  event.waitUntil((async () => {
    for (const key of await caches.keys()) if (key !== CACHE) await caches.delete(key);
    await self.clients.claim();
  })());
});

// Un clic sur une notification ramène l’utilisateur dans EduKongo.
self.addEventListener("notificationclick", event => {
  event.notification.close();
  event.waitUntil((async () => {
    const windows = await self.clients.matchAll({ type: "window", includeUncontrolled: true });
    for (const client of windows) {
      if ("focus" in client) return client.focus();
    }
    if (self.clients.openWindow) return self.clients.openWindow("/");
  })());
});

// Réseau d'abord (les mises à jour arrivent), cache en secours.
self.addEventListener("fetch", event => {
  const { request } = event;
  if (request.method !== "GET" || new URL(request.url).origin !== self.location.origin) return;
  event.respondWith((async () => {
    const cache = await caches.open(CACHE);
    try {
      const response = await fetch(request);
      if (response.ok) await cache.put(request.mode === "navigate" ? "/" : request, response.clone());
      return response;
    } catch {
      return (await cache.match(request.mode === "navigate" ? "/" : request)) ?? Response.error();
    }
  })());
});
