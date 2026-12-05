# PelisPlusHD para Apple TV 4K (tvOS)

Aplicación nativa para **Apple TV 4K (tvOS 18+)** diseñada desde cero para películas, series y animes de **PelisPlusHD**, completamente libre de publicidad, ventanas emergentes o scripts de seguimiento.

## Características

- **Cero publicidad ni WebView**: Extracción nativa con `URLSession`, descifrado AES-256-CBC de enlaces `Embed69` (`CryptoKit` + `CommonCrypto`) y reproducción directa en `AVPlayerViewController`.
- **Soporte de audio y servidores**: Selección de audio (**Latino**, **Subtitulado**, **Castellano**) con extractores nativos para **VOE**, **Vidhide**, **Streamwish** y **MediaFire**.
- **Navegación completa Apple TV**: `Inicio`, `Películas` (filtros por género y popularidad), `Series` (Series, Animes y Doramas con selector de temporadas y capítulos), `Favoritos`, `Historial` y `Buscar`.
- **Resolución automática de dominio**: Conecta con el dominio activo (`pelisplushd.bz`) cuando `pelisplushd.biz` no responde.
