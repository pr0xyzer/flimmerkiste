<p align="center"><img src="icon.png" width="160" alt="Flimmerkiste"></p>

<h1 align="center">Flimmerkiste</h1>

<p align="center">Een kleine Mac-app voor live-tv van je eigen <b>tvheadend</b>-server – met favorieten, programma-info en 30 minuten timeshift.</p>

<p align="center">🇩🇪 <a href="README.md">Deutsch</a> · 🇬🇧 <a href="README.en.md">English</a> · 🇫🇷 <a href="README.fr.md">Français</a> · 🇳🇱 <a href="README.nl.md">Nederlands</a> · 🇮🇹 <a href="README.it.md">Italiano</a> · 🇪🇸 <a href="README.es.md">Español</a> · 🇵🇱 <a href="README.pl.md">Polski</a></p>

<p align="center"><img src="screenshot.png" width="720" alt="Flimmerkiste"></p>

> 🤖 Deze pagina en de vertaling van de app zijn met AI gemaakt. Verbeteringen zijn welkom – als issue of pull request. De volledige documentatie staat in het [Engels](README.en.md).

*Flimmerkiste* is Duits voor „flikkerkist”, een oude bijnaam voor de tv. De app volgt de taal van je Mac.

## Functies

- Live-tv in een klein venster, altijd 16:9, desgewenst altijd op de voorgrond
- Zenderlijst rechtstreeks van tvheadend, tot 6 favorieten in de bovenste balk
- Info over het huidige en volgende programma, met voortgangsbalk
- Programmagids voor 7 dagen – een programma of hele serie met één klik opnemen
- Opnames (klaar en gepland) doorzoeken, afspelen en verwijderen
- Timeshift: pauzeren, terugspoelen en met 1,5× snelheid live inhalen
- Afspelen met VLCKit: MPEG-2, H.264 en Dolby werken zonder transcoderen
- Audiospoor en ondertiteling kiezen, mediatoetsen, zenderlogo's; het scherm blijft aan tijdens het kijken
- Beeld-in-beeld (⌥⌘P), zoeken in de hele gids, herinneringen voordat een programma begint
- Automatische controle op updates

## Downloaden

1. Download de ZIP onder [Releases](https://github.com/pr0xyzer/flimmerkiste/releases/latest), pak hem uit en sleep **Flimmerkiste.app** naar **Programma's**.
2. De app is niet door Apple genotariseerd: kies de eerste keer **rechtsklik → Open → Open**.
3. Meldt macOS dat de app „beschadigd” is, voer dan één keer in Terminal uit:
   `xattr -dr com.apple.quarantine /Applications/Flimmerkiste.app`

Werkt op macOS 13 of nieuwer, op Apple Silicon en Intel.

## Eerste start

1. Vul het adres van je tvheadend-server in (bijv. `192.168.1.20`). Zonder poort wordt 9981 gebruikt. Gebruikersnaam en wachtwoord alleen als tvheadend om een login vraagt.
2. Sta **toegang tot het lokale netwerk** toe, anders blijft het beeld zwart.
3. De eerste vier zenders van de server worden je favorieten – aan te passen met **⌘E**.

Om op te nemen heeft de tvheadend-gebruiker het recht „Videorecorder – Basis” nodig.

## Vertaling verbeteren

De teksten staan in `Sprachen/nl.json`: links het Duitse origineel, rechts het Nederlands. Pas gewoon de rechterkant aan en stuur een pull request.

## Steunen

Flimmerkiste is gratis. Vind je het leuk, dan ben ik blij met een kop koffie via [PayPal](https://paypal.me/svenschaefer1979).

## Licentie

Flimmerkiste © 2026 Mara ([mail@mara-schaefer.com](mailto:mail@mara-schaefer.com)) – [CC BY-NC 4.0](https://creativecommons.org/licenses/by-nc/4.0/deed.nl): gebruiken, aanpassen en delen mag met naamsvermelding, niet commercieel. Afspelen met [VLCKit](https://code.videolan.org/videolan/VLCKit) (LGPL 2.1).
