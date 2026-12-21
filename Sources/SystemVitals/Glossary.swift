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
        + "więc dużo swapu oznacza spowolnienia przy przełączaniu aplikacji i dodatkowe zużycie SSD."

    static let temperature =
        "Temperatura: najcieplejszy czujnik samego układu (procesor, grafika i pamięć w jednej kości). "
        + "Apple Silicon podaje strefy termiczne, a nie temperatury pojedynczych rdzeni. Zwykle 40–70 °C, "
        + "pod dużym obciążeniem nawet 90 °C i więcej to nadal normalna praca."

    static let thermalState =
        "Stan termiczny: ocena samego macOS. „W normie” to brak ograniczeń. Przy stanie „wysoki” "
        + "i „krytyczny” system zwalnia procesor, żeby go schłodzić."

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
}
