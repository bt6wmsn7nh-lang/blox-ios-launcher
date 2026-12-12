"use strict";
const CACHE = "blox-launcher-pwa-v1";
const SHELL = [
  "./",
  "index.html",
  "manifest.webmanifest",
  "icons/icon-180.png",
  "icons/icon-192.png",
  "icons/icon-512.png",
  "icons/icon-maskable-512.png"
];

self.addEventListener("install", event => {
  event.waitUntil(caches.open(CACHE).then(cache => cache.addAll(SHELL)).then(() => self.skipWaiting()));
});

self.addEventListener("activate", event => {
  event.waitUntil(
    caches.keys()
      .then(keys => Promise.all(keys.filter(k => k !== CACHE).map(k => caches.delete(k))))
      .then(() => self.clients.claim())
  );
});

self.addEventListener("fetch", event => {
  const req = event.request;
  if (req.method !== "GET") return;
  const url = new URL(req.url);
  // Never cache Blox/Bloxnite pages, Firebase auth, Firestore, or any cross-origin response.
  if (url.origin !== self.location.origin) return;

  if (req.mode === "navigate") {
    // Network-first so launcher updates arrive; cached shell only as offline fallback.
    event.respondWith(
      fetch(req)
        .then(res => {
          const copy = res.clone();
          caches.open(CACHE).then(cache => cache.put("index.html", copy));
          return res;
        })
        .catch(async () => {
          const cache = await caches.open(CACHE);
          return (await cache.match("index.html")) || new Response(
            "<!doctype html><meta name=viewport content='width=device-width,initial-scale=1'><title>Blox Launcher offline</title><body style='font-family:-apple-system,sans-serif;background:#16161f;color:#fff;padding:32px'><h1>You are offline</h1><p>Blox needs internet to play. Reconnect and try again.</p></body>",
            { headers: { "Content-Type": "text/html; charset=utf-8" } }
          );
        })
    );
    return;
  }

  const shellPath = url.pathname.split("/").pop();
  const isShell = SHELL.some(p => p.endsWith(shellPath)) || url.pathname.includes("/icons/");
  if (!isShell) return;
  event.respondWith(
    caches.match(req).then(cached => cached || fetch(req).then(res => {
      const copy = res.clone();
      caches.open(CACHE).then(cache => cache.put(req, copy));
      return res;
    }))
  );
});
