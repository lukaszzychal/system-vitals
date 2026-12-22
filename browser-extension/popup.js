chrome.runtime.sendMessage({ type: "systemVitalsStatus" }, (state) => {
  const status = document.getElementById("status");
  if (!state) {
    status.textContent = "Brak odpowiedzi rozszerzenia.";
    status.className = "bad";
    return;
  }
  if (state.connected) {
    status.textContent = "Połączono z System Vitals.";
    status.className = "ok";
  } else {
    status.textContent = "Brak połączenia z System Vitals. Uruchom aplikację (wersja z obsługą kart). " +
      (state.lastError ? `Błąd: ${state.lastError}` : "");
    status.className = "bad";
  }
  document.getElementById("tabs").textContent = `Kart: ${state.tabs}, uśpionych: ${state.asleep}.`;
});
