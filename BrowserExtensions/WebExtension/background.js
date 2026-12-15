const api = typeof browser !== "undefined" ? browser : chrome;
const NATIVE_HOST_ID = "com.scrollbreak.host";
const ALARM_NAME = "scrollbreak-sync";
const DEFAULT_DOMAINS = [
  "instagram.com",
  "www.instagram.com",
  "tiktok.com",
  "www.tiktok.com",
  "youtube.com",
  "www.youtube.com",
  "m.youtube.com",
  "youtu.be"
];

let lastSyncMs = 0;

function sendNative(payload) {
  return new Promise((resolve) => {
    try {
      // Safari uses sendNativeMessage("application.id", msg) or accepts NATIVE_HOST_ID
      api.runtime.sendNativeMessage(NATIVE_HOST_ID, payload, (response) => {
        if (api.runtime.lastError) {
          resolve({ error: api.runtime.lastError.message });
        } else {
          resolve(response || {});
        }
      });
    } catch (err) {
      resolve({ error: String(err) });
    }
  });
}

function normalizeHost(urlString) {
  try {
    return new URL(urlString).hostname.toLowerCase();
  } catch {
    return "";
  }
}

function matchesAnyDomain(hostname, domains) {
  if (!hostname) return false;
  return domains.some((domain) => {
    const clean = domain.toLowerCase().trim();
    return hostname === clean || hostname.endsWith("." + clean);
  });
}

async function applyBlockingRules(state) {
  const existingRules = await api.declarativeNetRequest.getDynamicRules();
  const removeRuleIds = existingRules.map((r) => r.id);

  if (!state || !state.isBlockingActive) {
    if (removeRuleIds.length > 0) {
      await api.declarativeNetRequest.updateDynamicRules({ removeRuleIds, addRules: [] });
    }
    return;
  }

  const domains = Array.isArray(state.blockedDomains) && state.blockedDomains.length > 0
    ? [...new Set(state.blockedDomains.map((d) => d.toLowerCase().trim()).filter(Boolean))]
    : DEFAULT_DOMAINS;

  const addRules = [];
  let nextId = 1;

  for (const domain of domains) {
    // Redirect top-level page navigations to the ScrollBreak blocked page
    addRules.push({
      id: nextId++,
      priority: 10,
      action: {
        type: "redirect",
        redirect: { extensionPath: `/blocked.html?domain=${encodeURIComponent(domain)}` }
      },
      condition: {
        urlFilter: `||${domain}^`,
        resourceTypes: ["main_frame"]
      }
    });

    // Block sub-resources (iframes, API calls, media, scripts) so feeds cannot load in embeds
    addRules.push({
      id: nextId++,
      priority: 10,
      action: { type: "block" },
      condition: {
        urlFilter: `||${domain}^`,
        resourceTypes: ["sub_frame", "xmlhttprequest", "script", "media", "image", "websocket", "other"]
      }
    });
  }

  await api.declarativeNetRequest.updateDynamicRules({
    removeRuleIds,
    addRules
  });

  // Immediately redirect any already-open tabs matching blocked domains
  const tabs = await api.tabs.query({});
  const blockedBaseUrl = api.runtime.getURL("blocked.html");
  for (const tab of tabs) {
    if (!tab.id || !tab.url || tab.url.startsWith(blockedBaseUrl)) continue;
    const host = normalizeHost(tab.url);
    if (matchesAnyDomain(host, domains)) {
      const target = `${blockedBaseUrl}?domain=${encodeURIComponent(host)}`;
      api.tabs.update(tab.id, { url: target }).catch(() => {});
    }
  }
}

async function syncState(force = false) {
  const now = Date.now();
  if (!force && now - lastSyncMs < 2500) {
    return;
  }
  lastSyncMs = now;

  const response = await sendNative({ type: "getState", browser: typeof browser !== "undefined" ? "safari" : "chrome" });
  if (response && !response.error && typeof response.isBlockingActive === "boolean") {
    await api.storage.local.set({
      scrollbreakState: response,
      bridgeConnected: true,
      bridgeError: null,
      lastSyncedAt: new Date().toISOString()
    });
    await applyBlockingRules(response);
  } else {
    const cached = await api.storage.local.get(["scrollbreakState"]);
    await api.storage.local.set({
      bridgeConnected: false,
      bridgeError: response?.error || "Unable to reach ScrollBreak Mac app"
    });
    if (cached.scrollbreakState) {
      await applyBlockingRules(cached.scrollbreakState);
    }
  }
}

api.runtime.onInstalled.addListener(() => {
  api.alarms.create(ALARM_NAME, { periodInMinutes: 0.5 });
  syncState(true);
});

api.runtime.onStartup.addListener(() => {
  api.alarms.create(ALARM_NAME, { periodInMinutes: 0.5 });
  syncState(true);
});

api.alarms.onAlarm.addListener((alarm) => {
  if (alarm.name === ALARM_NAME) {
    syncState(true);
  }
});

api.tabs.onUpdated.addListener((tabId, changeInfo, tab) => {
  if (changeInfo.url || changeInfo.status === "loading") {
    syncState(false);
  }
});

api.runtime.onMessage.addListener((message, _sender, sendResponse) => {
  if (message?.type === "syncNow") {
    syncState(true).then(async () => {
      const stored = await api.storage.local.get(["scrollbreakState", "bridgeConnected", "bridgeError"]);
      sendResponse(stored);
    });
    return true;
  }

  if (message?.type === "recordBlockedAttempt") {
    sendNative({
      type: "recordBlockedAttempt",
      browser: typeof browser !== "undefined" ? "safari" : "chrome",
      domain: message.domain || ""
    }).then((resp) => {
      if (resp && !resp.error) {
        api.storage.local.set({ scrollbreakState: resp, bridgeConnected: true });
      }
      sendResponse(resp);
    });
    return true;
  }
});

syncState(true);
