# Änderungen

## 1.9.2

**Fehlerbehebungen**

- Beendet man die App während einer Aufnahme, wird der Gesehen-Stand jetzt zuverlässig noch an tvheadend (und damit Kodi) übertragen
- Ein Doppelklick auf „Jetzt installieren“ startet das Update nicht mehr zweimal

**Sicherheit**

- Das Update prüft zusätzlich, dass wirklich die angekündigte, neuere Version geladen wurde – ältere Versionen lassen sich nicht unterschieben
- Strengere Signaturprüfung: Die App lädt nur noch Programmteile, die mit demselben Zertifikat signiert sind

## 1.9.1

- Kleine Wartungsversion, um die neuen Updates mit einem Klick auszuprobieren: Wer 1.9 hat, wird über *Jetzt installieren* automatisch auf 1.9.1 gebracht

## 1.9

- Neu: **Updates mit einem Klick** – bei einer neuen Version lädt die Flimmerkiste sie selbst herunter, prüft die Apple-Signatur, ersetzt sich und startet neu

## 1.8

- Die App ist jetzt **von Apple notarisiert** – die Warnung „nicht verifizierter Entwickler“ beim ersten Öffnen entfällt

## 1.7

- Neu: **Flimmerkiste unterstützen** – Spendenlink per PayPal im App-Menü und im Fenster *Über Flimmerkiste*

## 1.6

- Neu: **Tonspur und Untertitel** wählen – über das Sprechblasen-Symbol unten rechts oder im Menü *Ton*
- Neu: **Medientasten und Kontrollzentrum** – Play/Pause-Taste, AirPods und das Kontrollzentrum steuern die Flimmerkiste, dort erscheinen auch Sender und Sendung
- Neu: **Senderlogos** aus tvheadend in der Senderleiste, im „Weitere“-Menü und im Programm (abschaltbar unter *Ansicht*)
- Der Bildschirm geht nicht mehr in den Ruhezustand, solange etwas läuft – abschaltbar über die Tasse oben rechts oder unter *Ansicht*
- Neu: **Bild-in-Bild** (⌥⌘P) – das Bild schwebt klein und ohne Leisten über allen Fenstern und auf allen Schreibtischen; Ziehen verschiebt es, Scrollen ändert die Lautstärke, Doppelklick holt das große Fenster zurück
- Neu: **Suche im ganzen Programm** – im Programm-Fenster oben rechts, über alle Sender und Tage, mit Aufnehmen-Knopf
- Neu: **Erinnerungen** – eine Mitteilung zwei Minuten vor Beginn einer vorgemerkten Sendung; ein Klick darauf schaltet den Sender ein
- Neu: Mitteilung, wenn eine **Aufnahme fertig** ist (solange die App läuft)
- Neu: **Gesehen und angefangen** – die Aufnahmen-Liste zeigt ✓ für gesehene und den Fortschritt in % für angefangene Aufnahmen; angefangene laufen dort weiter, wo du aufgehört hast. Der Stand wird auch in tvheadend gespeichert, sodass Kodi ihn ebenfalls sieht. Rechtsklick markiert als gesehen oder ungesehen, *Wiedergabe → Aufnahme von vorn* startet neu

- Neues, ruhigeres **App-Icon**, das auf hellem und dunklem Hintergrund gut aussieht

**Fehlerbehebungen**

- **Die Update-Prüfung hat nie angeschlagen:** Das Hochlade-Skript hatte beim Eintragen des GitHub-Namens versehentlich auch eine Prüfung in der App verändert. Ab 1.6 meldet die App neue Versionen wieder zuverlässig
- Ein geändertes tvheadend-Passwort gilt jetzt sofort und nicht erst nach einem Neustart der App
- Gewählte Tonspur und Untertitel bleiben beim Spulen im Timeshift erhalten
- Nach dem Ruhezustand des Macs verbindet sich die App sauber neu, statt hängen zu bleiben
- Senderlogos, die beim ersten Versuch nicht geladen wurden, werden später erneut geladen
- Der Update-Hinweis zeigt jetzt die Neuerungen statt der App-Beschreibung
- Beendet man die App im Bild-in-Bild, öffnet sie beim nächsten Start wieder in normaler Größe
- Hinweisfenster erscheinen im Bild-in-Bild nicht mehr als winziges Blatt am kleinen Fenster
- Datum der Aufnahmen und „ohne Titel“ werden jetzt in der eingestellten Sprache angezeigt
- Der Timeshift-Puffer gibt Verbindungen zu VLC sauber frei
- Programminfo und Suche funktionieren jetzt auch bei Sendern mit „+“ im Namen (z. B. ANIXE+)
- Die Suche im Programm nimmt Sonderzeichen wie ( ? + wörtlich
- Beim Wechsel auf einen anderen tvheadend-Server lädt die App den alten Sender nicht mehr im Hintergrund weiter, alte Senderlogos werden verworfen
- Gibt es zwei Sender mit gleichem Namen, verschwindet keiner mehr aus den Auswahllisten (Favoriten, „Weitere“, Programm)

**Sicherheit**

- Benutzername und Passwort für tvheadend gehen nur noch an den eingestellten Server – nie an fremde Adressen, etwa wenn ein Senderlogo woanders liegt
- Der lokale Timeshift-Puffer ist mit einem zufälligen Schlüssel geschützt, damit andere Programme auf dem Mac den Stream nicht mitlesen können
- Der Update-Hinweis öffnet nur Seiten auf github.com

## 1.5

- Neu: **Französisch, Niederländisch, Italienisch, Spanisch und Polnisch** – die App richtet sich nach der Sprache des Macs
- Die Übersetzungen liegen jetzt als eigene Dateien im Ordner `Sprachen` (eine JSON-Datei pro Sprache) und lassen sich ohne Programmierkenntnisse verbessern oder ergänzen

> **Hinweis zu den Übersetzungen:** Alle Sprachen außer Deutsch wurden mit KI übersetzt. Verbesserungen von Muttersprachlerinnen und Muttersprachlern sind sehr willkommen – gern als Issue oder Pull Request auf GitHub. Fehlt ein Text in einer Sprache, zeigt die App ihn auf Englisch.

## 1.3

- Neu: **Englisch** – die App richtet sich nach der Sprache des Macs, dazu eine englische README
- Neu: **Programm** (⌘⇧P) mit dem EPG der nächsten 7 Tage – Sendungen und Serien direkt aufnehmen, Klick auf den Sendungstitel öffnet es
- Neu: Aufnahmen-Fenster zeigt jetzt auch **geplante Aufnahmen**, Aufnahmen lassen sich löschen oder beenden
- Update-Hinweise erscheinen jetzt direkt am Hauptfenster und verschwinden nicht mehr dahinter
- Während der Update-Suche steht „Suche nach Updates …“ in der Infoleiste

## 1.2

- Neu: **Aufnahmen** aus tvheadend durchsuchen und abspielen (⌘⇧A), mit Pause, Spulen und 1,5-facher Geschwindigkeit
- Neu: Menü **Bearbeiten**, damit Kopieren und Einfügen in Textfeldern funktioniert

## 1.1

- Neu: Die App sucht einmal am Tag nach einer neuen Version auf GitHub, von Hand unter *Flimmerkiste → Nach Updates suchen …*
- Favoriten zeigen „HD“ nicht mehr im Namen, damit mehr Sender in die Leiste passen
- „Weitere“ und die Stecknadel bleiben auch bei vielen Favoriten sichtbar

## 1.0

- Erste Version: Live-TV vom eigenen tvheadend-Server mit Favoriten, Programminfo, 30 Minuten Timeshift, Lautstärke und „Immer im Vordergrund“
