// EduKongo PWA — cache versionné et mises à jour automatiques.
const CACHE = "edukongo-pwa-v31";
const APP_SHELL = ["/", "/guide-utilisation.html", "/manifest.webmanifest", "/icons/edukongo-icon.svg"];

self.addEventListener("install", event => {
  event.waitUntil((async () => {
    const cache = await caches.open(CACHE);
    for (const asset of APP_SHELL) {
      try {
        const response = await fetch(asset, { cache: "reload" });
        if (response.ok) await cache.put(asset, response);
      } catch {}
    }
    // Mettre aussi en cache le code et le style, pour fonctionner hors ligne dès la première visite.
    const page = await cache.match("/");
    if (page) {
      const assets = [...(await page.text()).matchAll(/(?:src|href)="\.?(\/assets\/[^"]+)"/g)].map(m => m[1]);
      await Promise.all(assets.map(asset => cache.add(asset).catch(() => {})));
    }
    await self.skipWaiting();
  })());
});
self.addEventListener("activate", event => {
  event.waitUntil((async () => {
    const keys = await caches.keys();
    await Promise.all(keys.filter(key => key.startsWith("edukongo-") && key !== CACHE).map(key => caches.delete(key)));
    await self.clients.claim();
  })());
});
self.addEventListener("notificationclick", event => {
  event.notification.close();
  event.waitUntil((async () => {
    let target;
    try {
      target = new URL(event.notification.data?.url || "/", self.location.origin);
      if (target.origin !== self.location.origin) target = new URL("/", self.location.origin);
    } catch { target = new URL("/", self.location.origin); }
    const windows = await self.clients.matchAll({ type: "window", includeUncontrolled: true });
    for (const client of windows) {
      if (new URL(client.url).origin !== self.location.origin) continue;
      if ("navigate" in client && client.url !== target.href) await client.navigate(target.href);
      if ("focus" in client) return client.focus();
    }
    if (self.clients.openWindow) return self.clients.openWindow(target.href);
  })());
});
self.addEventListener("fetch", event => {
  const request = event.request;
  const url = new URL(request.url);
  if (request.method !== "GET" || url.origin !== self.location.origin) return;
  if (request.mode === "navigate") {
    event.respondWith((async () => {
      try {
        const response = await fetch(request, { cache: "no-store" });
        if (response.ok) await (await caches.open(CACHE)).put(request, response.clone());
        return response;
      } catch { return (await caches.match(request)) || (await caches.match("/")) || Response.error(); }
    })());
    return;
  }
  if (url.pathname === "/sw.js") return;
  event.respondWith((async () => {
    try {
      const response = await fetch(request);
      if (response.ok && (url.pathname.endsWith(".js") || url.pathname.endsWith(".css") || url.pathname.endsWith(".webmanifest") || url.pathname.startsWith("/icons/"))) {
        await (await caches.open(CACHE)).put(request, response.clone());
      }
      return response;
    } catch { return (await caches.match(request)) || Response.error(); }
  })());
});
