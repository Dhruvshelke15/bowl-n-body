// Keeps the app files, so it opens without internet. It never stores what the person typed
const CACHE = "bowl-n-body-__VERSION__"
const FILES = __FILES__

self.addEventListener("install", (event) => {
  event.waitUntil(caches.open(CACHE).then((cache) => cache.addAll(FILES.map((f) => new Request(f, { cache: "reload" })))))
})
self.addEventListener("activate", (event) => {
  event.waitUntil(caches.keys().then((all) => Promise.all(all.filter((k) => k.startsWith("bowl-n-body-") && k !== CACHE).map((k) => caches.delete(k))))
    .then(() => self.clients.claim()))
})
// A new version waits until the person says yes or closes the app
self.addEventListener("message", (event) => { if (event.data === "update") self.skipWaiting() })
self.addEventListener("fetch", (event) => {
  const { request } = event
  if (request.method !== "GET" || new URL(request.url).origin !== self.location.origin) return
  event.respondWith(caches.open(CACHE).then((cache) => cache.match(request.mode === "navigate" ? "/" : request)).then((hit) => hit ?? fetch(request)))
})
