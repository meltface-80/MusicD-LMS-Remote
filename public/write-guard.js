// EVERY WRITE SAYS IT IS THE PAGE'S OWN (bug-list item 276a). Lyrion never checks a plugin's raw route for cross-site
// requests, so the plugin refuses a write that a form on another site could have sent (WriteGuard.pm). This page's own
// writes carry X-Requested-With, which no other site can add without the browser asking Lyrion first. Loaded first on
// every page (index.html, shelf.html, display.html): it wraps fetch before anything else uses it.
(function () {
  "use strict";
  if (typeof window === "undefined" || typeof window.fetch !== "function" || window.fetch.__writeGuard) return;
  const base = window.fetch.bind(window);
  const READS = { GET: 1, HEAD: 1, OPTIONS: 1 };
  function sameOrigin(url) {
    try { return new URL(url, window.location.href).origin === window.location.origin; } catch (_) { return false; }
  }
  function guarded(input, init) {
    const isReq = typeof Request !== "undefined" && input instanceof Request;
    const url = isReq ? input.url : String(input);
    const method = String((init && init.method) || (isReq ? input.method : "GET")).toUpperCase();
    if (READS[method] || !sameOrigin(url)) return base(input, init);
    const headers = new Headers((init && init.headers) || (isReq ? input.headers : undefined));
    if (!headers.has("X-Requested-With")) headers.set("X-Requested-With", "XMLHttpRequest");
    return base(input, Object.assign({}, init || {}, { headers }));
  }
  guarded.__writeGuard = true;
  window.fetch = guarded;
})();
