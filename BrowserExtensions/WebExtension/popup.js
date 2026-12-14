const api = typeof browser !== "undefined" ? browser : chrome;

function render(stored) {
  const state = stored?.scrollbreakState;
  const connected = stored?.bridgeConnected;
  const pill = document.getElementById("status-pill");
  const reasonEl = document.getElementById("reason-text");
  const focusedEl = document.getElementById("focused-text");
  const blockedEl = document.getElementById("blocked-text");
  const bridgeNote = document.getElementById("bridge-note");

  if (state) {
    pill.textContent = state.isBlockingActive ? "Protected" : "Standby";
    pill.className = "status-pill " + (state.isBlockingActive ? "active" : "idle");
    reasonEl.textContent = state.reason || "Idle";
    focusedEl.textContent = `${state.todayFocusedMinutes ?? 0} min`;
    blockedEl.textContent = String(state.todayBlockedAttempts ?? 0);
  } else {
    pill.textContent = "Standby";
    pill.className = "status-pill idle";
  }

  if (connected) {
    bridgeNote.textContent = "Connected to ScrollBreak Mac app";
    bridgeNote.className = "bridge-note ok";
  } else {
    bridgeNote.textContent = stored?.bridgeError || "Open ScrollBreak on Mac and install the browser bridge.";
    bridgeNote.className = "bridge-note warn";
  }
}

function refresh() {
  api.runtime.sendMessage({ type: "syncNow" }, (stored) => {
    render(stored);
  });
}

document.getElementById("refresh-btn").addEventListener("click", refresh);
refresh();
