# System Vitals: analiza i propozycja

Data: 2026-12-21. Status: propozycja, czeka na decyzję autora (wariant + zakres MVP).

## 1. Cel

Na własne potrzeby: pasek menu (i opcjonalnie widget), który na bieżąco pokazuje stan Maca:
system, procesy i przede wszystkim **aplikacje**. Jeśli aplikacja działa w wielu procesach lub
instancjach (np. przeglądarka), widać **każdą część osobno i sumę**. Do tego procent całości,
„ile zostało”, wykresy i **alerty po przekroczeniu progów**.

## 2. Co zmierzono na tym Macu (sonda 2026-12-21)

| Fakt | Wynik | Wniosek |
|---|---|---|
| Sprzęt / system | Apple Silicon (arm64), macOS 26.6 | ścieżki Intel/SMC nie są priorytetem |
| Liczba procesów | ok. 1100 | próbkowanie musi być tanie (libproc, nie `ps`) |
| Brave | ok. 300 procesów (główny + helpery) | grupowanie helperów pod aplikację jest kluczowe |
| `ProcessInfo.thermalState` | działa (0 = nominal) | publiczny, oficjalny wskaźnik „przegrzania” |
| Czujniki temperatury (IOHID) | API dostępne bez roota | temperatury CPU/GPU/SoC da się czytać |
| `powermetrics` | wymaga sudo | odpada jako źródło danych |

## 3. Co zbierać i skąd (macOS)

| Metryka | Źródło | Uwagi |
|---|---|---|
| CPU systemu (user/system/idle, per rdzeń P/E) | `host_processor_info` | delta między próbkami |
| Pamięć: użyta, wired, skompresowana, swap, **ciśnienie pamięci** | `host_statistics64`, `sysctl vm.swapusage`, `kern.memorystatus_level` | „ile zostało” = dostępna + ciśnienie, nie samo „free” |
| CPU i pamięć procesu | `proc_pid_rusage` (`ri_phys_footprint`, czasy CPU) | footprint = ta sama liczba co „Pamięć” w Monitorze aktywności |
| Grupowanie w aplikacje | `NSRunningApplication` + „responsible PID” + drzewo rodzic→dziecko + bundle ID | helpery (Renderer, GPU, Plugin) trafiają pod aplikację |
| Temperatury | IOHID event system (prywatne API, jak w aplikacji Stats) | Apple Silicon: kilkanaście czujników, liczymy max/średnią na grupę |
| Wentylatory | SMC (IOKit) | nie każdy Mac ma wentylator (MacBook Air nie ma) |
| GPU (użycie, pamięć) | IOKit `IOAccelerator` → `PerformanceStatistics` | bez roota |
| Dysk: wolne miejsce, odczyt/zapis | `URLResourceValues` (volumeAvailableCapacityForImportantUsage), IOKit `IOBlockStorageDriver` | „ile zostało” w GB i % |
| Sieć: ruch in/out, per proces (opcja) | `getifaddrs`; per proces `nettop` / NetworkStatistics | per proces dopiero w etapie 2 |
| Bateria: %, czas do rozładowania, cykle, kondycja | `IOPSCopyPowerSourcesInfo`, `AppleSmartBattery` | prawdziwe „ile jeszcze zostało” |
| Energia (W) per proces | `proc_pid_rusage` (`ri_energy_nj`), IOReport | opcja, etap 2 |

### Ważne ograniczenie: „okna przeglądarki”

Kilka **okien** przeglądarki to zwykle **jeden proces główny**, a karty to procesy Renderer
przydzielane przez przeglądarkę, nie przez okno. System nie mówi, który renderer należy do
którego okna. Realnie da się pokazać:

- **aplikację jako sumę** (główny + wszystkie helpery): CPU, RAM, energia;
- **każdy proces osobno** w rozwinięciu (Renderer, GPU, Network, Extension...) z typem helpera;
- **osobne instancje**, gdy aplikacja naprawdę działa wielokrotnie (np. dwa profile Chrome
  uruchomione osobno, `open -n`, kilka okien Terminala z różnymi procesami, kilka instancji
  aplikacji Electron): każda instancja osobno + suma;
- **liczbę okien** aplikacji (`CGWindowListCopyWindowInfo`, bez uprawnień nagrywania ekranu),
  ale bez przypisania CPU do konkretnego okna.

Rozbicie na pojedyncze **karty** (z tytułem) wymagałoby rozszerzenia przeglądarki; to poza MVP.

## 4. Funkcje

**Pasek menu (zawsze widoczny):** 1-3 kompaktowe wskaźniki do wyboru (np. CPU %, ciśnienie
pamięci, temperatura), kolor ostrzegawczy po przekroczeniu progu.

**Panel po kliknięciu:**
- podsumowanie: CPU, RAM (użyte / zostało / %), swap, dysk, temperatura, bateria, thermal state;
- lista aplikacji posortowana po CPU lub RAM, z **sumą i rozwinięciem na procesy/instancje**,
  udział w całości (% CPU wszystkich rdzeni, % RAM fizycznego);
- wykresy z ostatnich 5 min / 1 h / 24 h (Swift Charts);
- „top 5 pożeraczy” z ostatniej godziny (nie tylko teraz).

**Alerty:**
- progi per metryka i per aplikacja (np. „Brave > 8 GB”, „CPU > 90%”, „temperatura > 95°C”,
  „dysk < 20 GB”, „bateria < 15%”, „swap > 4 GB”);
- **czas trwania + histereza** (np. „> 90% przez 60 s”, wyłączenie dopiero < 80%), żeby nie
  spamowały przy chwilowych skokach;
- kanały: powiadomienie macOS, kolor ikony, opcjonalnie ntfy na telefon (jak w Agent Status);
- cisza na N minut / do jutra dla danego alertu.

**Widget (etap 2):** WidgetKit na pulpicie / w Centrum powiadomień. Uwaga: system odświeża widgety
z limitem (co kilka minut, nie co sekundę), więc widget to „rzut oka”, a pasek menu to podgląd
na żywo. Dane do widgetu podaje główna aplikacja przez App Group.

**Historia:** bufor w pamięci na ostatnie minuty + SQLite z próbkami zagęszczanymi
(10 s → 1 min → 15 min), retencja np. 7 dni. Eksport CSV na żądanie.

## 5. Warianty technologii

### Wariant A: natywnie Swift + SwiftUI (rekomendowany)

- `MenuBarExtra` (SwiftUI) + Swift Charts + WidgetKit + UserNotifications.
- Ten sam stos i układ co Agent Status: czysty rdzeń domenowy (agregacja, progi, histereza) bez
  I/O, adaptery na brzegach (libproc, IOKit, SQLite, powiadomienia), testy TDD rdzenia.
- **Plusy:** najmniejszy narzut (cel < 0,5% CPU, < 40 MB RAM), pełny dostęp do IOKit/libproc,
  jedyna droga do prawdziwego widgetu macOS, znany Ci stos.
- **Minusy:** tylko macOS. Widget wymaga rozszerzenia aplikacji, czyli projektu Xcode
  (np. generowanego XcodeGen-em), nie samego SwiftPM jak w Agent Status. Bez sandboxa
  (sandbox blokuje odczyt cudzych procesów), więc dystrybucja poza App Store; do własnego
  użytku wystarczy podpis ad-hoc.

### Wariant B: Tauri 2 (Rust `sysinfo` + webowy UI), wieloplatformowy

- Ikona w tray na macOS, Windows i Linux, panel jako okno webview.
- **Plusy:** jeden kod na 3 systemy, wygodny UI w React/Svelte.
- **Minusy:** brak widgetu macOS; temperatury na Apple Silicon i grupowanie helperów i tak trzeba
  dopisać osobno dla macOS (FFI do IOKit), więc „uniwersalność” jest częściowa; webview zjada
  30-80 MB RAM, czyli więcej niż sam monitor powinien.

### Wariant C: rdzeń w Rust (lub Go) jako demon + cienkie natywne nakładki

- Demon zbiera dane i udostępnia je lokalnie (unix socket / localhost), a pasek menu macOS
  (Swift) i ewentualnie tray Windows/Linux tylko je wyświetlają. Bonus: łatwy dashboard webowy
  i eksport do Prometheus/Homepage (masz już Kuma/Homepage w Portfolio360).
- **Plusy:** najbardziej uniwersalny, dane dostępne dla innych narzędzi.
- **Minusy:** największy nakład (dwa języki, IPC), zbędny, jeśli i tak używasz tylko Maca.

### Rekomendacja

**Wariant A.** Pracujesz na Macu, kluczowe funkcje (temperatury Apple Silicon, grupowanie helperów,
widget) i tak są specyficzne dla macOS, a stos znasz z Agent Status. Rdzeń domenowy piszemy jako
osobny moduł bez I/O, więc jeśli kiedyś zechcesz Windows/Linux, ta logika (agregacja, progi,
alerty) daje się przenieść albo przepisać 1:1 na wariant C.

## 6. Czy nie lepiej użyć gotowca?

| Narzędzie | Co ma | Czego brakuje względem tego projektu |
|---|---|---|
| Monitor aktywności | procesy, energia | brak grupowania helperów w sumę, brak alertów, brak paska |
| Stats (open source, MIT) | pasek menu, CPU/RAM/temp/sieć/dysk | słabe grupowanie per aplikacja, proste alerty |
| iStat Menus (płatny) | bardzo pełny, alerty | płatny, zamknięty, brak „aplikacja = suma procesów” |
| btop / macmon (terminal) | szybki podgląd | terminal, brak alertów i widgetu |

Wartość własnego projektu to: **aplikacja = suma swoich procesów i instancji**, **progi per aplikacja
z histerezą** i **historia „kto zjadał zasoby”**. Kod Stats (MIT) to dobre źródło przykładów
odczytu czujników IOHID/SMC.

## 7. Plan etapów

| Etap | Zakres | Wynik |
|---|---|---|
| 0 | ADR (wybór wariantu), szkielet projektu, CI (build + testy) | puste okno w pasku menu |
| 1 (MVP) | CPU, RAM/ciśnienie/swap, dysk, temperatura + thermal state; lista aplikacji z rozwinięciem na procesy i sumą; progi + powiadomienia; ustawienia | codzienne używanie |
| 2 | historia w SQLite + wykresy 1 h / 24 h, widget WidgetKit, bateria, GPU, sieć | pełny podgląd |
| 3 | energia per aplikacja, sieć per proces, ntfy, eksport CSV, opcjonalnie demon/eksport do Homepage | dodatki |

Rdzeń domenowy (agregacja procesów w aplikacje, procenty, progi z czasem trwania i histerezą)
powstaje test-first; adaptery systemowe testujemy na realnym systemie.

## 8. Ryzyka

- **Prywatne API czujników (IOHID/SMC)** mogą się zmienić w kolejnej wersji macOS; izolujemy je
  w jednym adapterze z bezpiecznym brakiem danych („—”) zamiast awarii.
- **Narzut samego monitora:** ok. 1100 procesów; próbkowanie co 2 s przez libproc, lista
  procesów odświeżana rzadziej, gdy panel jest zamknięty.
- **Procesy innych użytkowników / systemowe:** bez roota część danych będzie niedostępna
  (np. `kernel_task` szczegółowo); pokazujemy to, co wolno, bez helpera z uprawnieniami roota.
- **Widget:** limit odświeżania przez system; nie obiecujemy „na żywo”.

## 9. Decyzje autora (2026-12-21)

1. **Wariant A**: natywnie Swift + SwiftUI.
2. **Pasek menu: CPU, RAM, temperatura**, w trybie łączonym (jeden element).
3. **Widget w etapie 2.**
4. **Nazwa `system-vitals`** zostaje.
5. **Podział na karty przeglądarki** (rozszerzenie do przeglądarki): pomysł na później, po etapie 3.

## 10. Zmiany po porównaniu z innymi aplikacjami

Szczegóły w `docs/COMPARISON.md`. Do MVP dochodzą: rdzenie E/P osobno, wyszukiwarka listy,
zamknij / wymuś zamknięcie aplikacji z potwierdzeniem, historia ostatniej godziny w pamięci.
Temperatury pokazujemy jako strefy (CPU, GPU, SoC, bateria), czujniki czytamy rzadziej niż CPU/RAM.
Bez sterowania wentylatorami i bez połączeń sieciowych domyślnie.
