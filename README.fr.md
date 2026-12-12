<p align="center"><img src="icon.png" width="160" alt="Flimmerkiste"></p>

<h1 align="center">Flimmerkiste</h1>

<p align="center">Une petite app Mac pour regarder la télé en direct depuis ton propre serveur <b>tvheadend</b> – avec favoris, infos sur les programmes et 30 minutes de timeshift.</p>

<p align="center">🇩🇪 <a href="README.md">Deutsch</a> · 🇬🇧 <a href="README.en.md">English</a> · 🇫🇷 <a href="README.fr.md">Français</a> · 🇳🇱 <a href="README.nl.md">Nederlands</a> · 🇮🇹 <a href="README.it.md">Italiano</a> · 🇪🇸 <a href="README.es.md">Español</a> · 🇵🇱 <a href="README.pl.md">Polski</a></p>

<p align="center"><img src="screenshot.png" width="720" alt="Flimmerkiste"></p>

> 🤖 Cette page et la traduction de l'app ont été réalisées avec l'IA. Les corrections sont les bienvenues – via une issue ou une pull request. La documentation complète est disponible en [anglais](README.en.md).

*Flimmerkiste* signifie « boîte qui scintille » en allemand, un vieux surnom pour la télé. L'app suit la langue de ton Mac.

## Fonctions

- Télé en direct dans une petite fenêtre, toujours en 16:9, au premier plan si tu veux
- Liste des chaînes chargée directement depuis tvheadend, jusqu'à 6 favoris dans la barre du haut
- Infos sur l'émission en cours et la suivante, avec barre de progression
- Guide des programmes sur 7 jours – enregistrer une émission ou toute une série en un clic
- Parcourir, lire et supprimer les enregistrements terminés et programmés
- Timeshift : pause, retour en arrière et rattrapage du direct en vitesse 1,5×
- Lecture avec VLCKit : MPEG-2, H.264 et Dolby fonctionnent sans transcodage
- Choix de la piste audio et des sous-titres, touches multimédia, logos des chaînes ; l'écran reste allumé pendant la lecture
- Image dans l'image (⌥⌘P), recherche dans tout le guide, rappels avant le début d'une émission
- Vérification automatique des mises à jour

## Télécharger

1. Télécharge le ZIP sous [Releases](https://github.com/pr0xyzer/flimmerkiste/releases/latest), décompresse-le et glisse **Flimmerkiste.app** dans **Applications**.
2. L'app n'est pas notarisée par Apple : la première fois, fais **clic droit → Ouvrir → Ouvrir**.
3. Si macOS dit que l'app est « endommagée », exécute une fois dans le Terminal :
   `xattr -dr com.apple.quarantine /Applications/Flimmerkiste.app`

Fonctionne sous macOS 13 ou plus récent, sur Apple Silicon et Intel.

## Premier lancement

1. Saisis l'adresse de ton serveur tvheadend (p. ex. `192.168.1.20`). Sans port, 9981 est utilisé. Utilisateur et mot de passe seulement si tvheadend demande une connexion.
2. Autorise l'**accès au réseau local**, sinon l'image reste noire.
3. Les quatre premières chaînes du serveur deviennent tes favoris – modifiables avec **⌘E**.

Pour enregistrer, l'utilisateur tvheadend a besoin du droit « Enregistreur vidéo – Basique ».

## Améliorer la traduction

Les textes se trouvent dans `Sprachen/fr.json` : à gauche l'original allemand, à droite le français. Corrige simplement la partie droite et propose une pull request.

## Soutenir

Flimmerkiste est gratuit. S'il vous plaît, un café via [PayPal](https://paypal.me/svenschaefer1979) me fera plaisir.

## Licence

Flimmerkiste © 2026 Mara ([mail@mara-schaefer.com](mailto:mail@mara-schaefer.com)) – [CC BY-NC 4.0](https://creativecommons.org/licenses/by-nc/4.0/deed.fr) : utilisation, modification et partage autorisés en citant l'autrice, sans usage commercial. Lecture avec [VLCKit](https://code.videolan.org/videolan/VLCKit) (LGPL 2.1).
