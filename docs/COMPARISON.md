# Porównanie: Stats, MissionBar, iStat Menus

Data: 2026-12-21. Źródła: README i wydania github.com/exelban/stats, onmymenubar.app/missionbar
(katalog zewnętrzny), bjango.com/mac/istatmenus i istat-menus.macupdate.com. Opisy pochodzą ze
stron producentów i katalogów; aplikacji nie instalowałem.

## 1. W skrócie

| | Stats | MissionBar | iStat Menus |
|---|---|---|---|
| Licencja / cena | MIT, darmowy | MIT, darmowy | płatny (ok. 12 USD jednorazowo, Setapp, 14 dni próby) |
| Wersja / aktywność | 3.1.5 (20.12.2026), wydania co tydzień, 44 tys. gwiazdek, jeden autor | 1.0.0 (07.2025), od tego czasu brak commitów | 7.5 (Bjango), rozwijany od lat |
| macOS | 12+ | 15+ | 13.5+ (Bjango) |
| Moduły | CPU, GPU, RAM, dysk, sieć, bateria, czujniki (temp/napięcie/moc), Bluetooth, zegary, wentylatory (porzucone) | tylko lista procesów + lista zainstalowanych aplikacji | CPU/GPU, RAM, dyski, sieć, czujniki, wentylatory, bateria i zasilanie, Bluetooth, czas, pogoda, astronomia |
| Top procesy | RAM, dysk, sieć, GPU | wszystkie procesy, sortowanie, szukanie | CPU, RAM, sieć, dysk („top apps”) |
| Grupowanie helperów w aplikację | nie (brak w opisie) | nie | nie opisane |
| Alerty | brak w opisie | brak | reguły z czasem trwania, np. „CPU > 60% dłużej niż 10 s”, dysk, sieć, czujniki, bateria |
| Historia | zapis trwały, agregacja minutowa, 24 h, wybór zakresu | brak | wykresy historii CPU/RAM/sieci |
| Tryb łączony w pasku | tak (jedna ikona, kilka metryk) | — | tak („combined mode”) |
| Widgety macOS | tak, domyślnie wyłączone | nie | brak w opisie |
| Zamykanie procesów | nie | przyciski są, ale jeszcze nie działają | nie opisane |
| Narzut własny | moduły Sensors i Bluetooth najdroższe (wyłączenie: do −50% CPU) | „< 0,1% CPU, ok. 50 MB RAM” | brak danych |
| Prywatność | bez telemetrii; łączy się po aktualizacje i publiczne IP | — | bez reklam i analityki |

## 2. Najważniejsze wnioski

1. **Grupowania aplikacji jako sumy procesów i instancji nie ma żadna z trzech.** Wszystkie pokazują
   listy „top procesów”. To nadal główny wyróżnik `system-vitals`.
2. **Alerty z czasem trwania ma tylko iStat Menus** (płatny). Stats ich nie opisuje. Nasze progi
   z czasem trwania i histerezą, dodatkowo per aplikacja, to druga rzecz, której nie ma za darmo.
3. **Temperatury Apple Silicon są kruche.** Stats pisze, że Apple zmienia klucze czujników z każdym
   nowym chipem, a nazwy CPU/GPU to strefy termiczne, nie pojedyncze rdzenie. Wniosek: pokazujemy
   strefy (CPU, GPU, SoC, bateria) i maksimum, bez obietnicy „temperatura rdzenia”, a brak
   odczytu wyświetlamy jako „—”.
4. **Czujniki są najdroższe w odczycie** (doświadczenie Stats). Wniosek: temperatura co 5–10 s,
   CPU/RAM co 2 s, lista procesów tylko przy otwartym panelu lub przy aktywnym alercie per aplikacja.
5. **Tryb łączony** to standard w obu dojrzałych aplikacjach i pasuje do Twojego wyboru
   (CPU, RAM, temperatura): jeden element w pasku zamiast trzech.
6. **macOS 26 potrafi ukryć ikonę z paska**, dopóki nie zezwolisz na nią w Ustawieniach → Pasek
   menu (FAQ Stats). Trzeba to opisać w instrukcji i wykryć przy pierwszym uruchomieniu.
7. **Historia 24 h z agregacją minutową** (Stats) to rozsądny i tani wzorzec. Przyjmujemy go,
   z dłuższą retencją zagęszczonych danych.
8. **Cel wydajności:** MissionBar deklaruje < 0,1% CPU i ok. 50 MB RAM. Nasz cel: < 0,5% CPU przy
   zamkniętym panelu, < 60 MB RAM.

## 3. Co przejmujemy

| Pomysł | Skąd | Etap |
|---|---|---|
| Tryb łączony: CPU · RAM · temp w jednym elemencie paska | Stats, iStat | MVP |
| Rdzenie E i P osobno (wydajnościowe i energooszczędne) | iStat | MVP |
| RAM: ciśnienie pamięci, skompresowana, swap | iStat | MVP |
| Reguły alertów „metryka > próg przez N s” | iStat | MVP (+ nasza histereza i progi per aplikacja) |
| Wyszukiwarka i sortowanie listy procesów/aplikacji | MissionBar | MVP |
| Zamknij aplikację / wymuś zamknięcie z listy (z potwierdzeniem) | MissionBar (plan), Monitor aktywności | MVP |
| Krótka historia w pamięci (ostatnia godzina) w panelu | Stats | MVP |
| Historia trwała 24 h (minuty) + zagęszczona do 7 dni, wybór zakresu | Stats | etap 2 |
| Style wskaźnika: tekst i mini-wykres (sparkline) | Stats | etap 2 |
| Top aplikacje wg sieci i dysku | Stats, iStat | etap 2–3 |
| Wskaźnik „internet działa / nie działa” | iStat | etap 3 (opcja) |
| Stan S.M.A.R.T. dysku | iStat | etap 3 (opcja) |

## 4. Czego świadomie nie robimy

- **Sterowanie wentylatorami.** W Stats porzucone, wymaga uprzywilejowanego helpera SMC, ryzykowne.
- **Pogoda, zegary, astronomia, Bluetooth, bateria myszki/AirPods.** Poza celem projektu.
- **Lista zainstalowanych aplikacji z rozmiarem** (MissionBar). Inny problem niż monitoring.
- **Zdalny monitoring przez konto w chmurze** (moduł Remote w Stats). Dla nas zero połączeń
  sieciowych domyślnie; ntfy tylko po włączeniu.

## 5. Wniosek

Stats pokrywa „ogólny monitoring” dobrze i za darmo, iStat Menus ma najlepsze reguły alertów,
a MissionBar to w praktyce prosta lista procesów. Sens własnego projektu się potwierdza, o ile
skupimy się na tym, czego nie ma nikt: **aplikacja jako suma procesów i instancji + progi per
aplikacja z czasem trwania i histerezą + historia „kto zjadał zasoby”**, a resztę zrobimy w minimalnej,
lekkiej wersji.
