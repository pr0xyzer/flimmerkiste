<p align="center"><img src="icon.png" width="160" alt="Flimmerkiste"></p>

<h1 align="center">Flimmerkiste</h1>

<p align="center">Kleine Mac-App für Live-TV vom eigenen <b>tvheadend</b>-Server – mit Favoriten, Programminfo und 30 Minuten Timeshift.</p>

<p align="center">🇩🇪 <a href="README.md">Deutsch</a> · 🇬🇧 <a href="README.en.md">English</a> · 🇫🇷 <a href="README.fr.md">Français</a> · 🇳🇱 <a href="README.nl.md">Nederlands</a> · 🇮🇹 <a href="README.it.md">Italiano</a> · 🇪🇸 <a href="README.es.md">Español</a> · 🇵🇱 <a href="README.pl.md">Polski</a></p>

<p align="center"><img src="screenshot.png" width="720" alt="Flimmerkiste mit Senderleiste, Infoleiste und Timeshift"></p>

## Funktionen

- **Sender vom eigenen Server:** Die Senderliste lädt die App direkt von tvheadend. Neue Sender erscheinen von allein.
- **Favoriten:** Bis zu 6 Sender oben in der Leiste, frei wählbar und mit eigenem Kurznamen („HD“ wird automatisch weggelassen). Alle anderen Sender stehen rechts unter **„Weitere“**.
- **Programminfo:** Die Infoleiste unten zeigt den Titel der laufenden Sendung, Sendezeit, Restzeit und was danach kommt. Eine dünne Linie oben an der Leiste zeigt den Fortschritt der Sendung.
- **Timeshift:** Die App puffert die letzten 30 Minuten des laufenden Senders auf dem Mac. Damit kannst du anhalten, zurückspulen, vorspulen und mit 1,5-facher Geschwindigkeit wieder zu live aufholen.
- **Tonspur und Untertitel:** Originalton, Audiodeskription oder Dolby und Untertitel wählst du über das Sprechblasen-Symbol unten rechts oder im Menü *Ton*.
- **Medientasten:** Play/Pause-Taste, AirPods und das Kontrollzentrum steuern die App. Dort stehen auch Sender, Sendung und Senderlogo.
- **Senderlogos** aus tvheadend in der Leiste, im „Weitere“-Menü und im Programm (abschaltbar unter *Ansicht*).
- **Kein Bildschirmschoner:** Solange etwas läuft, bleibt der Bildschirm an. Abschaltbar über die Tasse ☕ oben rechts.
- **Bild-in-Bild** (⌥⌘P): Das Bild schwebt klein und ohne Leisten über allen Fenstern. Ziehen verschiebt es, Scrollen ändert die Lautstärke, ein Doppelklick holt das große Fenster zurück.
- **Erinnerungen und Mitteilungen:** Eine Sendung im Programm vormerken, dann kommt zwei Minuten vorher eine Mitteilung. Fertige Aufnahmen meldet die App ebenfalls.
- **Lautstärke:** Regler unten rechts, bis 150 %. Die Lautstärke bleibt beim Senderwechsel und Neustart erhalten.
- **Fenster:** Das Bild ist immer 16:9, ohne schwarze Ränder. Das Fenster kann immer im Vordergrund bleiben, drei feste Größen und Vollbild gibt es auch.
- **Stabil:** Bricht die Verbindung zu tvheadend ab, verbindet sich die App von selbst neu. Der Puffer bleibt dabei erhalten.
- **Programm (EPG):** Das Programm der nächsten 7 Tage für jeden Sender, mit Beschreibung. Sendungen und ganze Serien lassen sich direkt aufnehmen.
- **Aufnahmen:** Fertige und geplante Aufnahmen aus tvheadend durchsuchen, abspielen und löschen, mit Pause, Spulen und 1,5-facher Geschwindigkeit.
- **Updates:** Einmal am Tag schaut die App still nach, ob es auf GitHub eine neue Version gibt, und meldet sich nur dann. Von Hand geht das über *Flimmerkiste → Nach Updates suchen …*
- **Sieben Sprachen:** Deutsch, Englisch, Französisch, Niederländisch, Italienisch, Spanisch und Polnisch. Die App richtet sich nach der Sprache des Macs, für alle anderen Sprachen nimmt sie Englisch.
- **Bild und Ton:** Die Wiedergabe läuft über VLCKit. Damit klappen alle üblichen Sat-, Kabel- und DVB-T-Formate, auch MPEG-2 (SD), H.264 (HD) und Dolby-Ton.

## Fertige App herunterladen

Unter [Releases](https://github.com/pr0xyzer/flimmerkiste/releases/latest) gibt es die fertige App als ZIP – ohne Xcode, ohne Bauen.

1. ZIP herunterladen, entpacken und **Flimmerkiste.app** in den Ordner **Programme** ziehen.
2. Die App ist nicht bei Apple notarisiert. Beim ersten Öffnen deshalb **Rechtsklick → Öffnen → Öffnen** wählen oder unter *Systemeinstellungen → Datenschutz & Sicherheit* auf **„Dennoch öffnen“** klicken.
3. Meldet macOS, die App sei „beschädigt“, einmal im Terminal ausführen:
   `xattr -dr com.apple.quarantine /Applications/Flimmerkiste.app`

Läuft auf macOS 13 oder neuer, auf Apple Silicon und Intel.

## Selbst bauen

### Voraussetzungen

- macOS 13 (Ventura) oder neuer
- Xcode oder die Xcode-Kommandozeilentools: `xcode-select --install`
- ein tvheadend-Server im Netz, Web-Port 9981

### Bauen

Repository herunterladen (oder als ZIP entpacken) und im Terminal bauen:

```bash
git clone https://github.com/pr0xyzer/flimmerkiste.git
cd flimmerkiste
./bauen.sh
```

Beim ersten Mal lädt das Skript VLCKit herunter, etwa 85 MB. Es landet im Ordner `Frameworks` und wird danach wiederverwendet. Die fertige App liegt unter `/Programme/Flimmerkiste.app` und startet von selbst.

Nach Änderungen an `main.swift` reicht ein erneutes `./bauen.sh`. Den Ordner `Frameworks` dabei nicht löschen, sonst lädt das Skript VLCKit noch einmal herunter.

## Erster Start

1. Die App fragt nach dem **tvheadend-Server**:
   - **Adresse:** IP oder Name, z. B. `192.168.178.20` oder `tvserver.fritz.box`. Ohne Port wird 9981 verwendet.
   - **Benutzer und Passwort:** nur nötig, wenn tvheadend eine Anmeldung verlangt. Das Passwort wird im Schlüsselbund gespeichert.
2. Die Frage nach dem **Zugriff auf das lokale Netzwerk** bitte erlauben, sonst bleibt das Bild schwarz.
3. Die ersten vier Sender des Servers werden automatisch zu Favoriten.

Die Einstellungen lassen sich jederzeit mit **⌘,** ändern. Bei einem anderen Server werden die Favoriten neu gesetzt.

## Favoriten einrichten

- **⌘E** oder **Rechtsklick auf die Senderleiste → Favoriten bearbeiten …**: Hier wählst du für jeden der 6 Plätze einen Sender oder „— leer —“. Optional gibst du einen Kurznamen ein, z. B. „ARD“ statt „Das Erste HD“. Leere Plätze werden nicht angezeigt.
- **Zurücksetzen** stellt wieder die ersten vier Sender des Servers ein.
- **⌘D** fügt den gerade laufenden Sender hinten an.
- Über das Sender-Menü oder per Rechtsklick lässt sich der aktuelle Sender aus den Favoriten entfernen.

## Programm

Über *Sender → Programm …* (**⌘⇧P**) oder einen Klick auf den Sendungstitel unten öffnet sich der Programmführer des aktuellen Senders.

- Oben wählst du Sender und Tag (heute bis in 6 Tagen). Die laufende Sendung ist fett gedruckt.
- Unten stehen Uhrzeit, Dauer und Beschreibung der gewählten Sendung.
- **Aufnehmen** (⌘R) plant die Sendung in tvheadend ein. Ist sie schon geplant, wird daraus **Aufnahme löschen**, läuft sie gerade, **Aufnahme beenden**.
- **Serie aufnehmen** legt in tvheadend eine Serienaufnahme an: Jede Folge auf diesem Sender wird aufgenommen.
- Oben rechts **suchst du im ganzen Programm**, über alle Sender und Tage. Die Treffer zeigen Datum und Sender und lassen sich direkt aufnehmen.
- **Erinnern** schickt zwei Minuten vor Beginn eine Mitteilung. Ein Klick darauf schaltet den Sender ein. In der Liste steht dann **🔔 Erinnerung**.
- **Einschalten** oder ein Doppelklick schaltet auf den Sender um.
- In der Liste zeigt **● geplant** bzw. **● nimmt auf**, was aufgenommen wird.

## Aufnahmen

Über *Sender → Aufnahmen …* (**⌘⇧A**) öffnet sich eine Liste deiner Aufnahmen. Oben links wählst du **Fertig** (die neuesten oben) oder **Geplant** (die nächsten oben). Oben kannst du nach Titel, Untertitel oder Sender suchen. Mit einem Doppelklick oder **Abspielen** startet die Aufnahme im Hauptfenster.

- Unten steht **▶︎ AUFNAHME** in Orange, daneben Sender, Datum und die Position, z. B. „12:34 / 45:00“.
- Leertaste, ← / → und ⇧← / ⇧→ funktionieren wie beim Live-Fernsehen, ⌘J spielt 1,5-mal so schnell ab.
- Mit **⌘L**, einem Klick auf „AUFNAHME“ oder einem Sender oben geht es zurück zum Live-Fernsehen.
- Die erste Spalte zeigt **✓** für gesehene und den Fortschritt in **%** für angefangene Aufnahmen. Angefangene laufen dort weiter, wo du aufgehört hast. *Wiedergabe → Aufnahme von vorn* startet neu. Mit einem Rechtsklick markierst du Aufnahmen als gesehen oder ungesehen. Der Stand wird auch in tvheadend gespeichert, Kodi sieht ihn also ebenfalls.
- **Löschen …** entfernt eine fertige Aufnahme endgültig vom Server, streicht eine geplante oder beendet eine laufende Aufnahme. Vorher fragt die App immer nach.

## Timeshift

Unten links zeigt die Infoleiste **● LIVE** in Rot. Bist du zeitversetzt, steht dort der Rückstand, z. B. **⏸ −2:15** (angehalten), **↺ −2:15** (zeitversetzt) oder **⏩ −2:15** (holt auf). Ein Klick darauf springt zurück zu live. Fährst du mit der Maus darüber, siehst du, wie viele Minuten schon im Puffer sind.

- Der Puffer beginnt bei jedem Senderwechsel neu. Direkt nach dem Umschalten kann man also noch nicht weit zurück.
- Er liegt in einem temporären Ordner und braucht bei HD-Sendern bis zu etwa 2–3 GB. Beim Beenden der App wird er gelöscht.
- Beim Springen kann das Bild einen Moment kurz klötzeln, bis das nächste vollständige Bild kommt.

## Sprachen und Übersetzungen

Die Texte stehen im Ordner `Sprachen`, eine Datei pro Sprache (`en.json`, `fr.json` …). Links steht jeweils der deutsche Text, rechts die Übersetzung:

```json
"Aufnehmen": "Enregistrer",
```

**Alle Sprachen außer Deutsch sind mit KI übersetzt.** Verbesserungen sind sehr willkommen: Einfach die Datei auf GitHub bearbeiten und als Pull Request einreichen oder ein Issue öffnen. Für eine neue Sprache kopierst du `en.json`, benennst sie nach dem Sprachkürzel (z. B. `sv.json` für Schwedisch), übersetzt die rechte Seite und trägst das Kürzel in `main.swift` bei `verfuegbareSprachen` ein. Fehlt ein Text, zeigt die App ihn auf Englisch.

Zum Testen einer Sprache, ohne die Mac-Sprache umzustellen:

```bash
defaults write io.github.flimmerkiste AppleLanguages '(fr)'   # zurück: defaults delete io.github.flimmerkiste AppleLanguages
```

## Tastenkürzel

**Sender**

| Taste | Funktion |
|---|---|
| ⌥⌘1 – ⌥⌘6 | Favorit 1 – 6 |
| ⌘↓ / ⌘↑ | nächster / voriger Sender (Favoriten, dann „Weitere“) |
| ⌘⇧P | Programm |
| ⌘⇧A | Aufnahmen |
| ⌘E | Favoriten bearbeiten |
| ⌘D | aktuellen Sender zu Favoriten |

**Wiedergabe**

| Taste | Funktion |
|---|---|
| Leertaste | Pause / weiter |
| ← / → | 10 s zurück / vor |
| ⇧← / ⇧→ | 1 min zurück / vor |
| ⌘J | aufholen (1,5×) |
| ⌘L | zurück zu live |
| ⌘R | neu verbinden |

**Ton**

| Taste | Funktion |
|---|---|
| ⌥⌘↑ / ⌥⌘↓ | lauter / leiser |
| ⌥⌘M | Ton aus / an |

**Ansicht**

| Taste | Funktion |
|---|---|
| ⌘T | immer im Vordergrund |
| ⌥⌘T | Senderleiste oben ein / aus |
| ⌥⌘I | Infoleiste unten ein / aus |
| ⌥⌘P | Bild-in-Bild |
| ⌘1 / ⌘2 / ⌘3 | Fenstergröße klein (480 px) / mittel (800 px) / groß (1280 px) |
| ⌃⌘F | Vollbild |
| ⌘, | Server einstellen |

## Wenn etwas nicht klappt

- **Bild bleibt schwarz:** In *Systemeinstellungen → Datenschutz & Sicherheit → Lokales Netzwerk* muss die Flimmerkiste erlaubt sein. Prüfe außerdem mit **⌘,**, ob die Serveradresse stimmt.
- **„Keine Sender gefunden“:** Adresse, Port oder Zugangsdaten stimmen nicht. Zum Testen `http://SERVER:9981/playlist/channels.m3u` im Browser öffnen, dort muss eine Senderliste erscheinen.
- **Keine Programminfo unten:** Der verwendete tvheadend-Benutzer darf das EPG nicht lesen. In tvheadend unter *Konfiguration → Benutzer → Zugriffseinträge* den Zugriff auf die Weboberfläche bzw. das EPG erlauben.
- **Frage nach dem Schlüsselbund nach dem Bauen:** Das ist normal, weil die App bei jedem Bauen neu signiert wird. Einfach „Immer erlauben“ wählen.
- **Keine Aufnahmen zu sehen oder Aufnehmen klappt nicht:** Der tvheadend-Benutzer braucht in den *Zugriffseinträgen* das Recht für Aufnahmen (Videorekorder/DVR).
- **Im Vollbild schmale Ränder:** Viele Mac-Bildschirme haben 16:10 statt 16:9.
- **Altes Icon im Dock:** alte App aus dem Dock entfernen und die Flimmerkiste aus den Programmen neu hineinziehen.

## Dateien

| Datei | Inhalt |
|---|---|
| `main.swift` | die komplette App |
| `bauen.sh` | Bauskript (lädt VLCKit, kompiliert, erstellt das Icon, installiert die App) |
| `Info.plist` | App-Name, Version, Netzwerk-Berechtigungen |
| `Sprachen/` | Übersetzungen der App, eine JSON-Datei pro Sprache |
| `*.lproj` | Texte für macOS selbst je Sprache (Netzwerk-Hinweis, System-Menüs) |
| `README.*.md` | diese Seite auf Englisch (vollständig) sowie Französisch, Niederländisch, Italienisch, Spanisch und Polnisch (Kurzfassung) |
| `bruecke.h` | Verbindung zwischen Swift und VLCKit |
| `CHANGELOG.md` | Änderungen je Version |
| `icon.png` | App-Icon (1024 × 1024) |
| `screenshot.png` | Bildschirmfoto für diese Seite |
| `.gitignore` | hält `Frameworks/` und die gebaute App aus dem Repository heraus |
| `LICENSE` | Lizenz (CC BY-NC 4.0: Namensnennung, nicht kommerziell) |

## Über

Version, Serververbindung und Anzahl der Sender stehen unter **Flimmerkiste → Über Flimmerkiste**.

## Unterstützen

Die Flimmerkiste ist kostenlos. Wenn sie dir gefällt, freue ich mich über einen Kaffee per [PayPal](https://paypal.me/svenschaefer1979) – auch erreichbar unter **Flimmerkiste → Flimmerkiste unterstützen …**.

## Lizenzen

- **Flimmerkiste** © 2026 Mara ([mail@mara-schaefer.com](mailto:mail@mara-schaefer.com)) steht unter [CC BY-NC 4.0](https://creativecommons.org/licenses/by-nc/4.0/deed.de) (siehe `LICENSE`). Du darfst den Code kopieren, verändern und weitergeben, solange du Mara als Urheberin nennst und ihn nicht kommerziell nutzt.
- Wiedergabe mit [VLCKit](https://code.videolan.org/videolan/VLCKit) (LGPL 2.1). VLCKit ist nicht im Repository enthalten, `bauen.sh` lädt es direkt von VideoLAN.
- Sender und EPG kommen von [tvheadend](https://tvheadend.org).
