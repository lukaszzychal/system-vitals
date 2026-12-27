import SystemVitalsCore

/// Every explanation shown in the info bubbles, in one place (UI language: Polish).
enum Glossary {
    static let cpu =
        "CPU: jaka część mocy całego procesora jest zajęta, wszystkie rdzenie razem. "
        + "100% znaczy, że wszystkie rdzenie pracują na pełnych obrotach."

    static let cores =
        "Rdzenie: procesory Apple mają rdzenie wydajnościowe (P) do ciężkiej pracy i energooszczędne (E) "
        + "do zadań w tle. Każdy słupek to jeden rdzeń, a wypełnienie to jego obciążenie."

    static let ram =
        "RAM: pamięć operacyjna. „Użyte” liczymy jak Monitor aktywności: pamięć aplikacji + pamięć "
        + "zarezerwowana przez system + pamięć skompresowana. „Wolne” to zapas, zanim macOS zacznie mocniej "
        + "kompresować i używać swapu. Pamięci podręcznej plików nie liczymy jako użytej, bo macOS oddaje ją "
        + "aplikacjom, gdy jej potrzebują."

    static let compressed =
        "Pamięć skompresowana: macOS ściska rzadko używane dane w RAM, zamiast od razu zapisywać je na dysk. "
        + "Oszczędza miejsce kosztem odrobiny pracy procesora."

    static let pressure =
        "Ciśnienie pamięci: jak bardzo macOS brakuje RAM. Zielone: w normie. Żółte: system intensywnie "
        + "kompresuje pamięć i używa swapu, Mac może zwalniać. Czerwone: krytycznie, aplikacje mogą być "
        + "zamykane. To lepsza miara niż procent użycia, bo macOS celowo zajmuje wolny RAM na pamięć podręczną."

    static let swap =
        "Swap: dane wypchnięte z RAM do pliku na dysku SSD, gdy brakuje pamięci. Dysk jest wolniejszy niż RAM, "
        + "więc dużo swapu może spowalniać przełączanie aplikacji. macOS sam powiększa i zmniejsza pliki swapu, "
        + "dlatego nie ma stałego limitu, a liczy się ilość w GB i ciśnienie pamięci. Dane odłożone wcześniej "
        + "zostają na dysku, dopóki program ich nie potrzebuje, także gdy RAM jest już wolny."

    static let temperature =
        "Temperatura: najcieplejszy czujnik samego układu (procesor, grafika i pamięć w jednej kości). "
        + "Apple Silicon podaje strefy termiczne, a nie temperatury pojedynczych rdzeni. Zwykle 40–70 °C, "
        + "pod dużym obciążeniem nawet 90 °C i więcej to nadal normalna praca."

    static let thermalState =
        "Stan termiczny: ocena samego macOS. „W normie” to brak ograniczeń. Przy stanie „wysoki” "
        + "i „krytyczny” system zwalnia procesor, żeby go schłodzić."

    static let battery =
        "Bateria: poziom taki sam jak w macOS. Podłączony Mac nie zawsze ładuje: macOS często zatrzymuje poziom "
        + "na 80%, żeby oszczędzać baterię. Kondycja to dzisiejsza pojemność w porównaniu z fabryczną; poniżej 80% "
        + "Apple zaleca rozważyć wymianę. Cykl to zużycie łącznie 100% pojemności, także w kilku częściach."

    static let batteryConsumers =
        "Aplikacje, które od odłączenia zasilacza najwięcej używały procesora, i ich udział w pracy wszystkich "
        + "aplikacji. To szacunek: macOS nie podaje zużycia energii bez uprawnień administratora, a ekran i grafika "
        + "też zużywają baterię. Po podłączeniu zasilacza liczenie zaczyna się od nowa."

    static let disk =
        "Dysk: wolne miejsce na dysku systemowym, liczone jak Finder, razem z tym, co macOS sam może "
        + "usunąć (np. kopie plików z iCloud). Swap leży na tym samym dysku, więc przy pełnym dysku Mac "
        + "nie ma gdzie odłożyć danych z RAM-u."

    static let menuBar =
        "Wybierz, co widać w pasku menu. „Przy alercie” pokazuje wartość tylko wtedy, gdy dotyczy jej alert. "
        + "Gdy nie ma nic do pokazania, zostaje mała ikona, żeby dało się otworzyć ten panel. Gdy menu programu "
        + "nie zostawia miejsca, macOS chowa całą ikonę. „Zmniejszaj” temu zapobiega: znikają kolejne wartości, "
        + "a na końcu zostaje sama ikona; pełny widok wraca, gdy jest miejsce. Wyłączone: zawsze pełna szerokość. Systemową ikonę "
        + "baterii ukryjesz w Ustawieniach systemowych, w części o pasku menu."

    static let apps =
        "Aplikacje: każdy program razem ze wszystkimi swoimi procesami (np. kartami przeglądarki). "
        + "„N proc.” to liczba procesów zsumowanych w wierszu, „×N” to liczba uruchomionych kopii "
        + "(osobnych instancji tej samej aplikacji). Wiersze z ikoną zębatki to programy bez okna, "
        + "np. node czy python uruchomione z terminala, zgrupowane po nazwie. CPU: udział w całym procesorze, więc suma aplikacji zgadza się "
        + "z CPU w pasku. Pamięć: jak w Monitorze aktywności, razem z częścią skompresowaną i w swapie, "
        + "dlatego suma może przekroczyć fizyczny RAM. Rozwiń wiersz, żeby zobaczyć role i procesy. "
        + "Prawy klik: zakończ."

    static let roles =
        "Role procesów odczytujemy z parametrów ich uruchomienia. Przeglądarka nie zdradza na zewnątrz, "
        + "która karta działa w którym procesie, a jeden proces może obsługiwać kilka kart tej samej strony. "
        + "Dokładny podział na karty pokazuje menedżer zadań samej przeglądarki "
        + "(w Brave i Chrome: menu Okno → Menedżer zadań)."

    static let denied =
        "Procesy systemowe działające jako administrator (root) można odczytać tylko z uprawnieniami "
        + "administratora. Aplikacja ich nie prosi o nie, więc tych procesów nie liczy."

    /// Built from the author's current rules, so the bubble never shows a threshold the app does not use.
    static let browserTabs =
        "Karty pochodzą z rozszerzenia System Vitals w przeglądarce. Waga to szacunek z wnętrza strony: "
        + "pamięć JavaScriptu (strony jednej witryny mogą ją dzielić), liczba elementów strony i część czasu, "
        + "w której strona blokowała procesor. Przeglądarka nie daje rozszerzeniom prawdziwej pamięci karty; "
        + "dokładne liczby pokazuje jej Menedżer zadań (Shift+Esc). Czerwona: JS od 200 MB, zajęta od 10% albo "
        + "od 50 tys. elementów; pomarańczowa: od 50 MB, 2% albo 10 tys. Uśpiona karta zwalnia pamięć, zostaje "
        + "na pasku i wczytuje się po kliknięciu. Aktywna, przypięta i grająca karta nie jest usypiana hurtem. "
        + "Kolejność idzie za przełącznikiem CPU / Pamięć nad listą aplikacji."

    static let browserTabsMissing =
        "Zainstaluj rozszerzenie System Vitals, żeby zobaczyć tu karty z szacunkową wagą i usypiać je "
        + "(instrukcja w README, sekcja „Browser extension”)."

    static let history =
        "Historia jest zapisywana tylko na tym Macu (plik history.sqlite w Application Support) i trzyma 7 dni. "
        + "Odczyty systemu co 15 sekund, a co minutę aplikacje, które najwięcej zużywały CPU i pamięci. "
        + "Średnie w tabeli liczą każdą zapisaną minutę, więc aplikacja zajęta przez chwilę nie wygląda jak zajęta "
        + "cały czas. Przerwy na wykresie to czas, gdy Mac spał albo aplikacja nie działała."

    static func alerts(_ settings: AlertSettings) -> String {
        let rules = settings.rules
        func percent(_ value: Double?) -> String { "\(Int(((value ?? 0) * 100).rounded()))%" }
        func minutes(_ seconds: Double) -> String { "\(Int((seconds / 60).rounded())) min" }
        let growth = Int(((rules.appGrowth.warning ?? 0) / Double(1 << 30)).rounded())
        return "Alerty sprawdzamy co 15 s. Ostrzeżenie (pomarańczowe) i stan krytyczny (czerwony):\n"
            + "• ciśnienie pamięci żółte przez \(minutes(rules.memoryPressure.warningAfter)), czerwone od razu;\n"
            + "• swap ponad \(percent(rules.swap.warning)) RAM-u przez \(minutes(rules.swap.warningAfter)), "
            + "ponad \(percent(rules.swap.critical)) przez \(minutes(rules.swap.criticalAfter)), "
            + "tylko przy podwyższonym ciśnieniu pamięci;\n"
            + "• CPU ponad \(percent(rules.cpu.warning)) przez \(minutes(rules.cpu.warningAfter));\n"
            + "• stan termiczny wysoki lub krytyczny;\n"
            + "• bateria: zostało \(percent(1 - (rules.battery.warning ?? 1))) lub mniej, krytycznie "
            + "\(percent(1 - (rules.battery.critical ?? 1))), tylko bez zasilacza;\n"
            + "• dysk zajęty w \(percent(rules.disk.warning)), krytycznie w \(percent(rules.disk.critical));\n"
            + "• aplikacja zajmuje ponad \(percent(rules.appMemory.warning)) RAM-u przez "
            + "\(minutes(rules.appMemory.warningAfter)), ponad \(percent(rules.appMemory.critical)) przez "
            + "\(minutes(rules.appMemory.criticalAfter));\n"
            + "• aplikacja zajmuje ponad cały rdzeń przez \(minutes(rules.appCPU.warningAfter));\n"
            + "• pamięć aplikacji rośnie o ponad \(growth) GB na godzinę.\n"
            + "Alert gaśnie dopiero, gdy wartość spadnie wyraźnie poniżej progu. Każdy alert powiadamia raz, "
            + "a ten sam alert w ciągu godziny już nie powiadamia. Wartości w pasku pod alertem zmieniają kolor."
            + (settings.disabled.isEmpty ? "" : "\nWyłączone: \(settings.disabled.count) rodzaj(e) alertów.")
            + (settings.mutedApps.isEmpty
                ? "" : "\nWyciszone aplikacje: \(settings.mutedApps.values.sorted().joined(separator: ", ")).")
            + "\nProgi zmienisz w ustawieniach alertów (koło zębate)."
    }
}
