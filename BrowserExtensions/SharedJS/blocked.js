const api = typeof browser !== "undefined" ? browser : chrome;

async function initBlockedPage() {
  const params = new URLSearchParams(window.location.search);
  const domain = params.get("domain");
  if (domain) {
    document.getElementById("domain-message").textContent =
      `${domain} is blocked during your active ScrollBreak focus window.`;
  }

  api.runtime.sendMessage({ type: "recordBlockedAttempt", domain: domain || "" }, (resp) => {
    if (resp && typeof resp.todayBlockedAttempts === "number") {
      document.getElementById("reason-value").textContent = resp.reason || "Active Focus";
      document.getElementById("attempts-value").textContent = String(resp.todayBlockedAttempts);
    } else {
      api.storage.local.get(["scrollbreakState"], (stored) => {
        const s = stored?.scrollbreakState;
        if (s) {
          document.getElementById("reason-value").textContent = s.reason || "Active Focus";
          document.getElementById("attempts-value").textContent = String(s.todayBlockedAttempts ?? 0);
        }
      });
    }
  });
}

initBlockedPage();
