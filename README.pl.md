<p align="center"><img src="icon.png" width="160" alt="Flimmerkiste"></p>

<h1 align="center">Flimmerkiste</h1>

<p align="center">Mała aplikacja na Maca do oglądania telewizji na żywo z własnego serwera <b>tvheadend</b> – z ulubionymi, informacjami o programie i 30 minutami timeshiftu.</p>

<p align="center">🇩🇪 <a href="README.md">Deutsch</a> · 🇬🇧 <a href="README.en.md">English</a> · 🇫🇷 <a href="README.fr.md">Français</a> · 🇳🇱 <a href="README.nl.md">Nederlands</a> · 🇮🇹 <a href="README.it.md">Italiano</a> · 🇪🇸 <a href="README.es.md">Español</a> · 🇵🇱 <a href="README.pl.md">Polski</a></p>

<p align="center"><img src="screenshot.png" width="720" alt="Flimmerkiste"></p>

> 🤖 Ta strona i tłumaczenie aplikacji powstały z pomocą AI. Poprawki są mile widziane – jako issue lub pull request. Pełna dokumentacja jest dostępna po [angielsku](README.en.md).

*Flimmerkiste* to po niemiecku „migocące pudło”, dawne potoczne określenie telewizora. Aplikacja używa języka twojego Maca.

## Funkcje

- Telewizja na żywo w małym oknie, zawsze 16:9, opcjonalnie zawsze na wierzchu
- Lista kanałów pobierana prosto z tvheadend, do 6 ulubionych na górnym pasku
- Informacje o bieżącej i następnej audycji z paskiem postępu
- Program TV na 7 dni – nagrywanie audycji lub całej serii jednym kliknięciem
- Przeglądanie, odtwarzanie i usuwanie gotowych oraz zaplanowanych nagrań
- Timeshift: pauza, przewijanie i nadrabianie do transmisji na żywo z prędkością 1,5×
- Odtwarzanie przez VLCKit: MPEG-2, H.264 i Dolby działają bez transkodowania
- Wybór ścieżki dźwiękowej i napisów, klawisze multimedialne, logo kanałów; ekran nie gaśnie podczas oglądania
- Obraz w obrazie (⌥⌘P), wyszukiwanie w całym programie, przypomnienia przed rozpoczęciem audycji
- Automatyczne sprawdzanie aktualizacji

## Pobieranie

1. Pobierz ZIP z [Releases](https://github.com/pr0xyzer/flimmerkiste/releases/latest), rozpakuj go i przeciągnij **Flimmerkiste.app** do folderu **Aplikacje**.
2. Aplikacja nie jest notaryzowana przez Apple: za pierwszym razem wybierz **prawy klik → Otwórz → Otwórz**.
3. Jeśli macOS twierdzi, że aplikacja jest „uszkodzona”, uruchom raz w Terminalu:
   `xattr -dr com.apple.quarantine /Applications/Flimmerkiste.app`

Działa na macOS 13 lub nowszym, na Apple Silicon i Intel.

## Pierwsze uruchomienie

1. Podaj adres serwera tvheadend (np. `192.168.1.20`). Bez portu używany jest 9981. Użytkownik i hasło tylko wtedy, gdy tvheadend wymaga logowania.
2. Zezwól na **dostęp do sieci lokalnej**, inaczej obraz pozostanie czarny.
3. Pierwsze cztery kanały z serwera stają się ulubionymi – można je zmienić skrótem **⌘E**.

Do nagrywania użytkownik tvheadend potrzebuje uprawnienia „Nagrywarka wideo – podstawowe”.

## Popraw tłumaczenie

Teksty znajdują się w `Sprachen/pl.json`: po lewej niemiecki oryginał, po prawej polski. Popraw prawą stronę i wyślij pull request.

## Wsparcie

Flimmerkiste jest darmowy. Jeśli ci się podoba, ucieszę się z kawy przez [PayPal](https://paypal.me/svenschaefer1979).

## Licencja

Flimmerkiste © 2026 Mara ([mail@mara-schaefer.com](mailto:mail@mara-schaefer.com)) – [CC BY-NC 4.0](https://creativecommons.org/licenses/by-nc/4.0/deed.pl): wolno używać, zmieniać i udostępniać z podaniem autorki, ale nie w celach komercyjnych. Odtwarzanie przez [VLCKit](https://code.videolan.org/videolan/VLCKit) (LGPL 2.1).
