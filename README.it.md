<p align="center"><img src="icon.png" width="160" alt="Flimmerkiste"></p>

<h1 align="center">Flimmerkiste</h1>

<p align="center">Una piccola app per Mac per guardare la TV in diretta dal tuo server <b>tvheadend</b> – con preferiti, info sui programmi e 30 minuti di timeshift.</p>

<p align="center">🇩🇪 <a href="README.md">Deutsch</a> · 🇬🇧 <a href="README.en.md">English</a> · 🇫🇷 <a href="README.fr.md">Français</a> · 🇳🇱 <a href="README.nl.md">Nederlands</a> · 🇮🇹 <a href="README.it.md">Italiano</a> · 🇪🇸 <a href="README.es.md">Español</a> · 🇵🇱 <a href="README.pl.md">Polski</a></p>

<p align="center"><img src="screenshot.png" width="720" alt="Flimmerkiste"></p>

> 🤖 Questa pagina e la traduzione dell'app sono state realizzate con l'IA. Le correzioni sono benvenute – come issue o pull request. La documentazione completa è disponibile in [inglese](README.en.md).

*Flimmerkiste* in tedesco significa «scatola che sfarfalla», un vecchio soprannome della TV. L'app segue la lingua del tuo Mac.

## Funzioni

- TV in diretta in una piccola finestra, sempre 16:9, se vuoi sempre in primo piano
- Elenco canali caricato direttamente da tvheadend, fino a 6 preferiti nella barra in alto
- Info sul programma attuale e successivo, con barra di avanzamento
- Guida TV di 7 giorni – registra un programma o un'intera serie con un clic
- Cerca, riproduci ed elimina le registrazioni completate e programmate
- Timeshift: pausa, riavvolgi e recupera la diretta a velocità 1,5×
- Riproduzione con VLCKit: MPEG-2, H.264 e Dolby funzionano senza transcodifica
- Scelta di traccia audio e sottotitoli, tasti multimediali, loghi dei canali; lo schermo resta acceso durante la visione
- Picture in picture (⌥⌘P), ricerca in tutta la guida, promemoria prima dell'inizio di un programma
- Controllo automatico degli aggiornamenti

## Download

1. Scarica lo ZIP da [Releases](https://github.com/pr0xyzer/flimmerkiste/releases/latest), estrailo e trascina **Flimmerkiste.app** in **Applicazioni**.
2. L'app non è notarizzata da Apple: la prima volta scegli **clic destro → Apri → Apri**.
3. Se macOS dice che l'app è «danneggiata», esegui una volta nel Terminale:
   `xattr -dr com.apple.quarantine /Applications/Flimmerkiste.app`

Funziona su macOS 13 o successivo, con Apple Silicon e Intel.

## Primo avvio

1. Inserisci l'indirizzo del tuo server tvheadend (ad es. `192.168.1.20`). Senza porta viene usata la 9981. Utente e password solo se tvheadend richiede l'accesso.
2. Consenti l'**accesso alla rete locale**, altrimenti l'immagine resta nera.
3. I primi quattro canali del server diventano i tuoi preferiti – modificabili con **⌘E**.

Per registrare, l'utente tvheadend ha bisogno del permesso «Videoregistratore – Base».

## Migliorare la traduzione

I testi si trovano in `Sprachen/it.json`: a sinistra l'originale tedesco, a destra l'italiano. Correggi la parte destra e invia una pull request.

## Sostenere

Flimmerkiste è gratuito. Se ti piace, un caffè via [PayPal](https://paypal.me/svenschaefer1979) mi fa piacere.

## Licenza

Flimmerkiste © 2026 Mara ([mail@mara-schaefer.com](mailto:mail@mara-schaefer.com)) – [CC BY-NC 4.0](https://creativecommons.org/licenses/by-nc/4.0/deed.it): puoi usarla, modificarla e condividerla citando l'autrice, ma non a scopo commerciale. Riproduzione con [VLCKit](https://code.videolan.org/videolan/VLCKit) (LGPL 2.1).
