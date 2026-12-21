# 0001. Natywna aplikacja w Swift + SwiftUI, pakiet SwiftPM

Data: 2026-12-21. Status: przyjęta.

## Kontekst

Osobisty monitor systemu w pasku menu macOS: CPU, RAM, temperatura w pasku, lista aplikacji jako
suma procesów i instancji, alerty z progami, historia, widget w etapie 2. Mac autora: Apple Silicon,
macOS 26. Porównanie wariantów w `docs/PROPOSAL.md` (rozdz. 5) i gotowych aplikacji w
`docs/COMPARISON.md`.

## Opcje

| Opcja | Plusy | Minusy |
|---|---|---|
| A. Swift + SwiftUI | najmniejszy narzut, pełny dostęp do libproc/IOKit, jedyna droga do widgetu macOS, stos znany z Agent Status | tylko macOS |
| B. Tauri 2 (Rust + webview) | Windows/Linux z jednego kodu | brak widgetu, temperatury i grupowanie i tak per system, webview 30–80 MB RAM |
| C. Demon w Rust/Go + nakładki | najbardziej uniwersalny, dane dla innych narzędzi | największy nakład, dwa języki i IPC |

Dla opcji A drugi wybór: sposób budowania.

| Budowanie | Plusy | Minusy |
|---|---|---|
| SwiftPM + skrypt `build-app.sh` | jak w Agent Status, bez dodatkowych narzędzi, szybkie CI | rozszerzenie widgetu (`.appex`) wymaga projektu Xcode |
| XcodeGen / projekt Xcode od razu | widget bez przebudowy | dodatkowe narzędzie i plik projektu teraz, choć widget jest dopiero w etapie 2 (YAGNI) |

## Decyzja

Autor wybrał **wariant A** (2026-12-21). Budowanie: **SwiftPM + skrypt**, jak w Agent Status.
Gdy przyjdzie widget (etap 2), dodajemy projekt generowany XcodeGen-em, który korzysta z tych
samych modułów; osobne ADR przy tej zmianie.

Struktura:
- `SystemVitalsCore`: czysta domena (bez I/O), test-first: formatowanie, później agregacja
  procesów w aplikacje, procenty, reguły alertów z czasem trwania i histerezą.
- `SystemVitals`: adaptery systemowe (libproc, IOKit, powiadomienia) i interfejs SwiftUI.
- Element paska: AppKit `NSStatusItem` ze stałą nazwą (`autosaveName`) i zapisaną pozycją startową,
  panel w SwiftUI (`NSHostingController` w `NSPopover`). Nie SwiftUI `MenuBarExtra`: przy pełnym
  pasku nowy element ląduje pod notchem, a `MenuBarExtra` nie pozwala ustawić pozycji startowej
  (ten sam problem i rozwiązanie co w Agent Status). Daje też kontrolę nad kolorem tekstu przy alertach.
- macOS 14+, bez sandboxa (sandbox blokuje odczyt innych procesów), podpis ad-hoc do własnego użytku.

## Konsekwencje

- Tylko macOS. Logika domeny jest odseparowana, więc da się ją przenieść, gdyby kiedyś powstał wariant C.
- Prywatne API czujników (IOHID/SMC) izolujemy w jednym adapterze, brak odczytu = „—”.
- CI na runnerze macOS: w prywatnym repo minuty liczą się x10, więc CI tylko na PR i push do `main`,
  z anulowaniem starszych przebiegów.
