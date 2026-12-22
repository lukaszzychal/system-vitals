// Sends the tab list with estimated weights to the System Vitals app every 30 seconds and puts tabs to
// sleep when the app asks. Everything goes through the native host on this Mac; nothing is sent online.
const HOST = "dev.lukaszzychal.system_vitals";
const REPORT_EVERY_MINUTES = 0.5;
const MEASURE_TIMEOUT_MS = 1000;

let port = null;
let lastError = null;

function connect() {
  if (port) return port;
  try {
    port = chrome.runtime.connectNative(HOST);
  } catch (error) {
    lastError = String(error);
    return null;
  }
  lastError = null;
  port.onMessage.addListener(onHostMessage);
  port.onDisconnect.addListener(() => {
    lastError = chrome.runtime.lastError ? chrome.runtime.lastError.message : "rozłączono";
    port = null;
  });
  return port;
}

async function onHostMessage(message) {
  if (!message || !Array.isArray(message.discard)) return;
  for (const tabId of message.discard) {
    try {
      await chrome.tabs.discard(tabId); // the browser refuses the active tab by itself
    } catch (_) {
      // The tab is gone or cannot sleep; the next report shows its real state.
    }
  }
  setTimeout(report, 500);
}

function measure(tab) {
  const eligible = !tab.discarded && /^https?:/.test(tab.url || "") && tab.status === "complete";
  if (!eligible) return Promise.resolve(null);
  const timeout = new Promise((resolve) => setTimeout(() => resolve(null), MEASURE_TIMEOUT_MS));
  const answer = chrome.tabs.sendMessage(tab.id, { type: "systemVitalsMeasure" }).catch(() => null);
  return Promise.race([answer, timeout]);
}

async function report() {
  const target = connect();
  if (!target) return;
  const tabs = await chrome.tabs.query({});
  const measured = await Promise.all(tabs.map(measure));
  const payload = tabs.map((tab, index) => ({
    id: tab.id,
    windowId: tab.windowId,
    title: tab.title || "",
    url: tab.url || "",
    active: tab.active,
    discarded: tab.discarded,
    audible: Boolean(tab.audible),
    pinned: tab.pinned,
    lastAccessed: tab.lastAccessed ?? null,
    jsHeapBytes: measured[index]?.jsHeapBytes ?? null,
    domNodes: measured[index]?.domNodes ?? null,
    busyShare: measured[index]?.busyShare ?? null,
  }));
  try {
    target.postMessage({ tabs: payload });
  } catch (error) {
    lastError = String(error);
    port = null;
  }
}

// Tabs opened before the extension was installed have no content script yet.
async function injectIntoOpenTabs() {
  const tabs = await chrome.tabs.query({ url: ["http://*/*", "https://*/*"] });
  for (const tab of tabs) {
    if (tab.discarded) continue;
    chrome.scripting.executeScript({ target: { tabId: tab.id }, files: ["content.js"] }).catch(() => {});
  }
}

chrome.runtime.onInstalled.addListener(() => {
  injectIntoOpenTabs();
  chrome.alarms.create("report", { periodInMinutes: REPORT_EVERY_MINUTES });
  report();
});
chrome.runtime.onStartup.addListener(() => {
  chrome.alarms.create("report", { periodInMinutes: REPORT_EVERY_MINUTES });
  report();
});
chrome.alarms.onAlarm.addListener((alarm) => {
  if (alarm.name === "report") report();
});
chrome.runtime.onMessage.addListener((message, _sender, sendResponse) => {
  if (message && message.type === "systemVitalsStatus") {
    chrome.tabs.query({}).then((tabs) =>
      sendResponse({ connected: Boolean(port), lastError, tabs: tabs.length, asleep: tabs.filter((t) => t.discarded).length })
    );
    return true;
  }
});
