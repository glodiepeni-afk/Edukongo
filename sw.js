// EduKongo : garde l'application disponible sans réseau (les données restent gérées par l'app).
const CACHE = "edukongo-v1";

self.addEventListener("install", event => {
  event.waitUntil((async () => {
    const cache = await caches.open(CACHE);
    const page = await fetch("/", { cache: "reload" });
    const html = await page.clone().text();
    const assets = [...html.matchAll(/(?:src|href)="\.?(\/[^"/][^"]*\.(?:js|css))"/g)].map(m => m[1]);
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
