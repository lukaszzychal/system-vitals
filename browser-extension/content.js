// Runs in every web page. It measures only numbers: the page's JavaScript heap, its element count and how
// long its main thread was blocked. It never reads page content.
(() => {
  if (globalThis.__systemVitalsMeasure) return; // injected twice (install and page load)
  let busyMs = 0;
  let since = performance.now();
  try {
    new PerformanceObserver((list) => {
      for (const entry of list.getEntries()) busyMs += entry.duration;
    }).observe({ type: "longtask", buffered: true });
  } catch (_) {
    // Long tasks are not observable on this page; busyShare stays unknown.
  }

  globalThis.__systemVitalsMeasure = () => {
    const now = performance.now();
    const elapsed = Math.max(now - since, 1);
    const busyShare = Math.min(busyMs / elapsed, 1);
    busyMs = 0;
    since = now;
    return {
      jsHeapBytes: performance.memory ? performance.memory.usedJSHeapSize : null,
      domNodes: document.getElementsByTagName("*").length,
      busyShare,
    };
  };

  chrome.runtime.onMessage.addListener((message, _sender, sendResponse) => {
    if (message && message.type === "systemVitalsMeasure") sendResponse(globalThis.__systemVitalsMeasure());
  });
})();
