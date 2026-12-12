<p align="center"><img src="icon.png" width="160" alt="Flimmerkiste"></p>

<h1 align="center">Flimmerkiste</h1>

<p align="center">Una pequeña app para Mac para ver TV en directo desde tu propio servidor <b>tvheadend</b>, con favoritos, información de programas y 30 minutos de timeshift.</p>

<p align="center">🇩🇪 <a href="README.md">Deutsch</a> · 🇬🇧 <a href="README.en.md">English</a> · 🇫🇷 <a href="README.fr.md">Français</a> · 🇳🇱 <a href="README.nl.md">Nederlands</a> · 🇮🇹 <a href="README.it.md">Italiano</a> · 🇪🇸 <a href="README.es.md">Español</a> · 🇵🇱 <a href="README.pl.md">Polski</a></p>

<p align="center"><img src="screenshot.png" width="720" alt="Flimmerkiste"></p>

> 🤖 Esta página y la traducción de la app se hicieron con IA. Las correcciones son bienvenidas, como issue o pull request. La documentación completa está en [inglés](README.en.md).

*Flimmerkiste* significa «caja parpadeante» en alemán, un antiguo apodo de la tele. La app sigue el idioma de tu Mac.

## Funciones

- TV en directo en una ventana pequeña, siempre 16:9, si quieres siempre visible
- Lista de canales cargada directamente desde tvheadend, hasta 6 favoritos en la barra superior
- Información del programa actual y el siguiente, con barra de progreso
- Guía de 7 días: graba un programa o una serie entera con un clic
- Busca, reproduce y elimina grabaciones terminadas y programadas
- Timeshift: pausa, retrocede y alcanza el directo a velocidad 1,5×
- Reproducción con VLCKit: MPEG-2, H.264 y Dolby funcionan sin transcodificación
- Elección de pista de audio y subtítulos, teclas multimedia, logotipos de canales; la pantalla no se apaga mientras ves algo
- Imagen en imagen (⌥⌘P), búsqueda en toda la guía, recordatorios antes de que empiece un programa
- Comprobación automática de actualizaciones

## Descargar

1. Descarga el ZIP en [Releases](https://github.com/pr0xyzer/flimmerkiste/releases/latest), descomprímelo y arrastra **Flimmerkiste.app** a **Aplicaciones**.
2. La app no está notarizada por Apple: la primera vez elige **clic derecho → Abrir → Abrir**.
3. Si macOS dice que la app está «dañada», ejecuta una vez en Terminal:
   `xattr -dr com.apple.quarantine /Applications/Flimmerkiste.app`

Funciona en macOS 13 o posterior, con Apple Silicon e Intel.

## Primer inicio

1. Introduce la dirección de tu servidor tvheadend (p. ej. `192.168.1.20`). Sin puerto se usa el 9981. Usuario y contraseña solo si tvheadend pide iniciar sesión.
2. Permite el **acceso a la red local**; si no, la imagen se queda en negro.
3. Los cuatro primeros canales del servidor pasan a ser tus favoritos; puedes cambiarlos con **⌘E**.

Para grabar, el usuario de tvheadend necesita el permiso «Grabador de vídeo – Básico».

## Mejorar la traducción

Los textos están en `Sprachen/es.json`: a la izquierda el original en alemán, a la derecha el español. Corrige la parte derecha y envía una pull request.

## Apoyar

Flimmerkiste es gratuito. Si te gusta, me alegrará un café vía [PayPal](https://paypal.me/svenschaefer1979).

## Licencia

Flimmerkiste © 2026 Mara ([mail@mara-schaefer.com](mailto:mail@mara-schaefer.com)) – [CC BY-NC 4.0](https://creativecommons.org/licenses/by-nc/4.0/deed.es): puedes usarla, modificarla y compartirla citando a la autora, pero no con fines comerciales. Reproducción con [VLCKit](https://code.videolan.org/videolan/VLCKit) (LGPL 2.1).
