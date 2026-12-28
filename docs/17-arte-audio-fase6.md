# 17 — Arte, tipografía y audio de Fase 6

Manifiesto de los activos nuevos de interfaz y presentación. Todo el arte y el
audio de esta fase son originales para **MINES & KINGDOMS**. No se copiaron
gráficos, nombres, interfaz, música ni efectos de WarSweeper ni de ningún otro
juego. La dirección visual continúa el dark/grimdark de los sprites: piedra
negra, hierro, latón envejecido, hueso, rojo sangre, luz cálida de antorcha,
niebla fría y cristal violeta.

## Arte de interfaz (`assets/ui/`)

| Archivo | Tamaño | Uso |
|---|---:|---|
| `fondo_menu_principal.png` | 1920×1080 | Menú principal: fortaleza minera nocturna, río, bosque, estandartes y mina con cristal; tercio izquierdo oscuro para botones. Sin texto. |
| `fondo_victoria.png` | 1920×1080 | Victoria: amanecer dorado y estandartes alzados. Sin texto. |
| `fondo_derrota.png` | 1920×1080 | Derrota: puerta rota, estandarte caído, cielo rojo sangre y ceniza. Sin texto. |
| `emblema_mines_and_kingdoms.png` | 1024×1024 RGBA | Emblema sin texto: anillo de hierro almenado, pico y espada cruzados, cristal violeta y estandartes. |
| `panel_ui_oscuro.png` | 1024×640 | Panel nine-patch de piedra oscura con marco de hierro/latón, remaches y cristal. Márgenes de nine-patch: 56 px. |
| `textura_piedra_oscura_tileable.png` | 512×512 | Textura repetible derivada del camino de piedra del set, oscurecida y sin costura. |
| `icono_pausa.png` | 256×256 RGBA | Pausa/seguir. |
| `icono_ajustes.png` | 256×256 RGBA | Opciones. |
| `icono_sonido.png` | 256×256 RGBA | Sonido/volumen. |
| `icono_velocidad.png` | 256×256 RGBA | Velocidad de juego. |
| `icono_cerrar.png` | 256×256 RGBA | Cerrar/volver. |

Los fondos y el emblema se generaron como imágenes originales sin texto y se
revisaron visualmente. El panel y los iconos se compusieron con PIL en la misma
paleta. El manifiesto detallado de producción quedó en
`assets/ui/MANIFIESTO_UI_FASE6.md`.

Correcciones durante la producción:

- El primer alfa del emblema, obtenido por flood-fill de negro, se comía el
  hierro oscuro del anillo; se rechazó y se sustituyó por una máscara
  geométrica.
- El primer panel era demasiado negro y ocultaba la piedra; se regeneró con
  piedra visible y alfa opaco.
- El emblema conserva un leve filo oscuro en algunas puntas. Está pensado para
  fondos oscuros, que es donde se usa; no debe colocarse sobre fondos claros.

Limitaciones: los tres fondos pesan aproximadamente 2,4–2,8 MB cada uno. Se
mantienen en PNG para no perder calidad en esta fase; una optimización futura
podría convertirlos a WebP/JPG tras comprobar el resultado en Godot y Android.
Iconos y panel son composición PIL: consistentes y legibles a tamaño pequeño,
pero menos pictóricos que los fondos.

## Tipografía (`assets/fonts/`)

Se incluyen fuentes Noto con licencia SIL Open Font License 1.1:

- `NotoSerifDisplay-ExtraBold.ttf` y `NotoSerifDisplay-Bold.ttf`: títulos,
  banners y números con carácter.
- `NotoSans-Regular.ttf` y `NotoSans-Bold.ttf`: HUD, botones, tooltips y texto
  largo legible.
- `LICENCIA_OFL-1.1_Noto_copyright.txt`: licencia/copyright incluido.

Cinzel no estaba instalada en la máquina de producción. Noto Serif Display no
es una fuente medieval, pero era la opción con más carácter y licencia
verificable disponible localmente. Se comprobó el render de
“MINES & KINGDOMS”, acentos, ñ, ¡ y ¿. El proyecto usa Noto Sans Regular como
fuente GUI por defecto y `DarkTheme` carga las variantes de título/cuerpo con
fallback a una fuente serif del sistema si faltara un archivo.

## Audio (`assets/audio/`)

Audio 100 % original, sintetizado localmente con Python, numpy/scipy y
codificado con ffmpeg/libvorbis. Sin samples, bancos de sonido ni música con
copyright. El manifiesto completo con duraciones, canales, peak/RMS y método
está en `assets/audio/MANIFIESTO_AUDIO_FASE6.md`.

Total: **36 archivos OGG Vorbis a 44 100 Hz, aproximadamente 7,7 MB**.
Música y ambientes en estéreo; efectos en mono.

### Música loopable

| Archivo | Duración | Estado |
|---|---:|---|
| `musica_menu.ogg` | 53,33 s | Menú principal |
| `musica_exploracion_construccion.ogg` | 45,71 s | Exploración/construcción |
| `musica_combate_oleada.ogg` | 43,64 s | Oleada/combate |
| `musica_mazmorra.ogg` | 48,00 s | Interior de mazmorra |
| `musica_jefe.ogg` | 40,00 s | Vorath vivo |
| `musica_victoria.ogg` | 36,00 s | Victoria |
| `musica_derrota.ogg` | 42,86 s | Derrota |

Estilo: Re menor/frigio, laúd oscuro sintetizado, cuerdas graves, coro sin
sílabas, trompas, campanas inarmónicas, tambores de marco/guerra, sonajero de
huesos y pico/yunque como firma minera. Cada tema tiene un número entero de
compases, regresa a la tónica y pliega su cola de reverb sobre el inicio para
que el loop no corte colas ni produzca click. `AudioManager` activa
`AudioStreamOggVorbis.loop` en tiempo de ejecución y hace crossfade de 1,6 s
entre dos reproductores.

### Ambientes loopable

| Archivo | Duración | Uso |
|---|---:|---|
| `ambiente_bosque.ogg` | 32,00 s | Bosque/pradera/pantano exterior y victoria |
| `ambiente_agua.ogg` | 32,00 s | Agua, río y costa bajo la cámara |
| `ambiente_pantano.ogg` | 32,00 s | Interior de mazmorra: fondo turbio, gotas/burbujas e insectos |
| `ambiente_viento_oscuro.ogg` | 32,00 s | Menú, derrota, montaña/desierto/nieve y zonas sin ambiente específico |

Los ambientes usan cama continua con crossfade circular de 3 s y eventos con
cola plegada. El ambiente se elige por estado y, en exterior, por el bioma
descubierto bajo la cámara.

### Efectos

Hay 25 SFX mono: hover/click/back de interfaz; construir y completar edificio;
recolectar; revelar; bandera; emboscada; ataque cuerpo a cuerpo, arco y magia;
impacto; muerte de unidad y enemigo; carta; reliquia; subida de nivel; aviso de
oleada; jefe; criatura; trampa; cofre; y stings cortos de victoria/derrota.

`AudioManager` usa buses independientes `Music`, `SFX`, `Ambience` y `UI`,
pool de 24 reproductores, cooldown por clave y variación de pitch solo de
presentación. Orden y error reutilizan click/back con distinta ganancia para no
inventar archivos duplicados.

### Verificación de audio

- Los 36 OGG decodifican sin error; Vorbis, 44 100 Hz.
- Peak máximo global: −1,13 dBFS. Cero muestras ≥ 0,999: sin clipping.
- Silencio inicial ≤ 0,003 s; colas de silencio de SFX ≤ 0,06 s.
- Salto de sample último→primero en loops: 0,0017–0,043, por debajo del salto
  interno típico medido.
- RMS de música: −11,46…−14,27 dBFS. RMS de ambientes:
  −22,81…−25,07 dBFS.
- `tools/validate_fase6.py` vuelve a comprobar cabecera OggS y duración con
  ffprobe cuando está disponible.

Limitaciones honestas: es síntesis aditiva/FM, no instrumentos grabados. El
coro no pronuncia sílabas y las voces de criatura/jefe son FM. Hay una sola
variante por efecto; la variación de pitch ayuda, pero ataques repetidos pueden
reconocerse. No hay stems adaptativos por intensidad. La mezcla final y los
crossfades solo pueden juzgarse escuchando dentro de Godot con gameplay real.
