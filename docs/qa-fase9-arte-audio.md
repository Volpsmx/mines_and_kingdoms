# QA Fase 9 — Presentación / arte / audio / interfaz

Auditoría estática + de archivos (sin Godot en esta máquina; Python 3.12,
PIL, numpy, ffmpeg/ffprobe sí). Auditor reproducible:

```
python3 tools/qa_assets_audit.py          # resumen; exit 1 si hay errores
python3 tools/qa_assets_audit.py --json   # detalle completo por archivo
```

**Resultado final: 0 errores, 12 avisos** (justificados abajo). La primera
pasada dio 7 errores, todos de objetivo táctil <40 px; corregidos en
presentación y re-ejecutado hasta 0. No se tocó lógica ni constantes de
juego; ningún sprite ni audio necesitó reproceso.

## 1. Referencias y sprites

- **162 referencias `res://` únicas** en `src/**/*.gd`, `game.tscn`,
  `project.godot` y `export_presets.cfg` (109 PNG, 36 OGG, 5 WebP,
  4 TTF, 7 GD, 1 TSCN): **0 rotas**.
- **109/109 sprites del manifiesto** (61 Fase 3 + 13 Fase 4 + 33 Fase 5 +
  dragón e icono de región de Fase 8) con lienzo exacto:
  768×768 dragón; 512 centro de mando, Vorath y 4 guardianes; 384 los
  otros 13 edificios y 4 entradas de mazmorra; 256 el resto.
- **9 tiles opacos** (7 de terreno + `mazmorra_suelo` + `mazmorra_muro`)
  con alfa mínimo 255. Los otros 100: esquinas con alfa 0, transparencia
  real y contenido opaco amplio. Ningún PNG fuera de manifiesto en la
  raíz de `assets/sprites/` salvo las 8 piezas de revisión.
- **Arte UI (15 piezas)**: 4 fondos WebP 1920×1080 opacos (menú,
  victoria, derrota, mapa de campaña), emblema WebP 1024×1024 con alfa y
  esquinas transparentes, panel nine-patch 1024×640 opaco, textura de
  piedra 512×512 opaca, 5 iconos 256×256 con alfa, iconos de app
  192/512/432 en su tamaño exacto (esquinas transparentes, ~36 % del
  lienzo transparente: emblema sobre transparente).

### Halos de chroma key

Definición del auditor: píxeles semitransparentes (8≤alfa≤247) con color
de clave magenta (R>120, B>90, R−G>70, B−G>40 **y R≥B−15**: la clave
generada es rosada R>B; el cristal morado legítimo es B≫R, distinción ya
usada en el procesado de Fase 5) o verde (G>120, G−R>70, G−B>70).
**Umbral de error: >0,5 % del lienzo** (el máximo histórico aceptado en
Fase 3 fue <0,5 %); aviso si >0,1 % o >60 px. Magenta opaco saturado
(R>200, G<80, B>150): 0 px en todo el set.

- **Ningún halo grave.** Máximo: `edificio_torre_defensa` 135 px
  (0,092 % de 384²). Total en los 100 sprites con alfa: 1.542 px.
- 8 avisos, todos muy por debajo del umbral y coherentes con el
  histórico de Fase 3 (follaje/bordes): torre_defensa 135, campamento
  116, centro_mando 114, pino_2 84, herrería 80, granja 73,
  árbol_frondoso_1 67, jabalí_acorazado 62 px.
- Nota de método: sin la condición R≥B−15, `guardian_mina` marcaba
  986 px — es el resplandor semitransparente de su cristal morado
  (RGB mediano 131,25,176), no halo de clave. No se reprocesó nada.

### Mapeos icono/sprite ↔ catálogo

Todos completos, sin duplicados dentro de cada mapa y con archivo en
disco: **12/12 cartas, 8/8 reliquias, 6/6 unidades** (HUD y tablero),
**6/6 enemigos, 2/2 jefes, 4/4 criaturas de fauna, 4/4 guardianes**
(mapa semántico por tipo de mazmorra), 12 iconos de edificio y 6 de
recurso en el HUD.

## 2. Arte no usado por el juego (para excluir del paquete)

Peso referenciado por el juego: **24,71 MB** (PNG 12,37 + OGG 8,13 +
TTF 2,17 + WebP 1,59 + código). Proyecto en disco: ~99,4 MB. No usado:

| Categoría | Archivos | MB | ¿Excluido en presets? |
|---|---:|---:|---|
| `assets/sprites/originales/` (WebP de generación + intentos) | 150 imágenes (170 archivos con JSON) | 52,05 | Sí, `originales/*` en los 4 presets — ver aviso |
| Revisión: 6 hojas de contacto + escena de pueblo + composición mazmorra | 8 | 19,26 | Sí, patrones explícitos en los 4 presets |
| Manifiesto sin uso: 7 criaturas sin tipo en la sim (`arana_pantano`, `cabra_montana`, `cuervo_carronero`, `gusano_desierto`, `sapo_pantano`, `tortuga_roca`, `zorro_dos_colas`) | 7 | 0,52 | **No**: entrarían en el paquete |
| UI sin uso: `icono_sonido.png` 0,035 + `icono_cerrar.png` 0,033 + `textura_piedra_oscura_tileable.png` 0,269 | 3 | 0,34 | **No**: entrarían en el paquete |

Avisos (decisión de empaquetado, no se tocaron presets):

1. `exclude_filter` usa `assets/sprites/originales/*`. Hay que verificar
   en la primera exportación real que el comodín excluye también los
   subdirectorios `clave_clara_descartada/` (45 archivos), `fase8/` (6)
   y `ui_fase6_png/` (4, ~9,1 MB de PNG de fondos). Si no, añadir
   patrones por subdirectorio. Son ~25,8 MB de los 52,05 en subcarpetas.
2. Los 0,86 MB sin referencia que sí se empaquetarían: las 7 criaturas
   son fauna futura documentada (docs/11) y los iconos/textura son
   reserva de UI; o se excluyen, o se asumen como reserva consciente.

## 3. Audio (36 OGG, 8,13 MB)

Decodificación completa con ffmpeg de los 36; ffprobe: Vorbis,
44 100 Hz, música/ambientes estéreo, 25 SFX mono. Duración, canales,
peak y RMS coinciden con `assets/audio/MANIFIESTO_AUDIO_FASE6.md`
(peak dentro de ±0,6 dB en todos). Referencias código↔disco exactas en
ambos sentidos (36 referenciados, 36 en disco, 0 huérfanos; `order` y
`error` reutilizan click/back a propósito). `AudioManager` activa
`.loop = true` en música y ambiente (2 sitios); los SFX no loopean.

- **Sin clipping**: 0 muestras ≥0,999 en los 36; peak máximo global
  **−1,13 dBFS** (`musica_menu`). Música −1,13…−1,47 dBFS, ambientes
  −5,71…−6,35, SFX −1,47…−12,11 (hover bajo a propósito).
- **Silencio inicial ≤0,003 s** en todo (umbral −60 dBFS); colas de
  SFX ≤0,061 s. Nada que recortar.
- **Loops música/ambiente** (salto último→primero; error >0,15,
  aviso >0,06; todos por debajo de su salto interno p99.9):

| Archivo | Dur. | Peak dBFS | RMS dBFS | Salto loop | p99.9 interno |
|---|---:|---:|---:|---:|---:|
| musica_menu | 53,33 | −1,13 | −14,27 | 0,0069 | 0,1037 |
| musica_exploracion_construccion | 45,71 | −1,40 | −13,58 | 0,0099 | 0,1428 |
| musica_combate_oleada | 43,64 | −1,37 | −11,46 | 0,0111 | 0,2631 |
| musica_mazmorra | 48,00 | −1,46 | −13,96 | 0,0075 | 0,0617 |
| musica_jefe | 40,00 | −1,34 | −11,75 | 0,0020 | 0,2151 |
| musica_victoria | 36,00 | −1,28 | −12,93 | 0,0026 | 0,1500 |
| musica_derrota | 42,86 | −1,47 | −12,10 | 0,0017 | 0,1760 |
| ambiente_bosque | 32,00 | −6,35 | −25,07 | 0,0212 | 0,1708 |
| ambiente_agua | 32,00 | −6,21 | −22,81 | 0,0428 | 0,1214 |
| ambiente_pantano | 32,00 | −5,71 | −24,25 | 0,0126 | 0,0684 |
| ambiente_viento_oscuro | 32,00 | −6,19 | −24,46 | 0,0147 | 0,1528 |

El salto mayor (`ambiente_agua`, 0,0428) sigue siendo ~3× menor que el
salto interno típico alto de ese archivo: sin click esperable. Ningún
audio necesitó normalización.

## 4. Fuentes e iconos de app

- 4 TTF Noto presentes, cabecera válida y renderizan con PIL
  (incl. ñ, acentos, ¡¿): NotoSans Regular/Bold, NotoSerifDisplay
  Bold/ExtraBold. Licencia OFL 1.1 con copyright presente en
  `assets/fonts/LICENCIA_OFL-1.1_Noto_copyright.txt`.
- Iconos declarados y existentes: `config/icon` → `icono_app_512.png`
  (project.godot), Android `main_192x192` y
  `adaptive_foreground_432x432`. Aviso: `adaptive_background_432x432`
  está vacío; el fondo adaptativo lo pondrá el sistema — revisar el
  aspecto en la primera exportación Android (el primer plano es
  transparente en esquinas).

## 5. Interfaz estática

- **mouse_filter**: paneles del HUD STOP (`hud.gd:357` superior,
  `:549` izquierdo, `:1183` fase 5, scrolls `:677`/`:1189`), minimapa
  STOP (`minimap.gd:38`, también `mouse_filter = 0` en la escena),
  overlays de pantallas STOP en raíz y panel (`screens.gd:337,363,405`).
  Decoración IGNORE: viñeta, fondos/sombras de overlay, emblema, banner,
  fade, etiquetas (vía `DarkTheme.style_label`/`hud._make_label`) e
  iconos dentro de filas. 10 STOP y 21 IGNORE explícitos contados.
- **focus_mode**: 23 interactivos creados a mano en hud/screens
  comprobados: todos FOCUS_NONE directo o vía estilo
  (`dark_theme.gd:90` botón, `:166` slider, `:188` check, `:199`
  option; `make_button` pasa por `style_button`). Espacio (pausa) no
  puede reactivar el último botón. Único FOCUS_ALL: el LineEdit de
  semilla (`dark_theme.gd:207`), a propósito para poder escribir.
- **Emulación desactivada** en `project.godot`:
  `emulate_mouse_from_touch=false` y `emulate_touch_from_mouse=false`
  (el táctil se trata como táctil en game.gd).
- **Escala UI y contraste implementados de verdad**: opciones en
  `screens.gd:569` (85/100/115/130 %) y `:576` (contraste alto) →
  `GameState` persistido → `settings_changed` →
  `game.gd:262 content_scale_factor = GameState.ui_scale()` y
  `board_view` números con placa/fuente/contorno reforzados
  (`board_view.gd:1542-1560`). Contraste de texto medido (WCAG):
  hueso sobre panel 14,1:1, hueso sobre botón 12,8:1, hueso tenue
  sobre panel 7,3:1; texto deshabilitado 3,4:1 (convencional para
  deshabilitado, anotado).
- **Objetivos táctiles** (alturas fijadas en código, tras corrección):
  make_button 46, slider 40, check 40, option 42, line_edit 42,
  hud._make_button 40, pausa/velocidad/opciones/menú 40, reclutar 52,
  construir 56, nueva partida/saltar tutorial/entrenar/toggle fase 5
  40. No medibles sin motor: ítems del popup de OptionButton y altura
  real con escala UI 85 % (40 px → 34 px efectivos; es la opción
  «compacta» elegida por el jugador).
- **Reinicio limpio**: `game.gd:491 _new_game` resetea pausa, modo
  bandera/construcción, selección completa, órdenes, mazmorra, arrastre,
  táctil/pellizco, estadísticas, sacudida y cámara, y llama a
  `board_view.clear_settlement()` (`board_view.gd:775`: entidades,
  desgaste, partículas, textos flotantes, fantasmas) y
  `hud.reset_panels()` (`hud.gd:1109`: selección, botones de
  construcción desmarcados, cachés de cartas/draft, panel fase 5
  expandido y vaciado, bloqueos de campaña). Aviso: `_new_game` no
  reasigna 22 variables (cámaras exterior/mazmorra guardadas,
  `_drag_start_screen`, `_in_sim_tick`, `_last_camera_*`,
  `_mouse_press_pos`, `_touch_start_*`, `_screen_state`,
  `_audio_state_timer`, `_shake_strength`, `_last_impact_signature`,
  `_last_gather_sound_msec`, `_last_autosave_tick`,
  `_pending_autosave_events`, `_tutorial_cache_*`). La mayoría son
  cachés/posiciones que se sobrescriben antes de usarse o estado que
  fijan los llamadores (`_screen_state`), pero `_pending_autosave_events`
  y `_tutorial_cache_*` merecen un vistazo del QA de lógica: no se
  tocaron por ser estado de partida, fuera de esta parte.
- Observación menor: `screens.gd:151 is_blocking()` no incluye
  `_new_game_panel` ni `_credits_panel` y nadie lo llama hoy (el bloqueo
  real lo hace `_screen_state` en game.gd). Inofensivo, pero si se usa
  en el futuro dará un falso «no bloquea» con esos paneles abiertos.

## 6. Correcciones aplicadas (solo presentación)

Primera pasada: 7 errores de objetivo táctil. Corregidos y re-verificado
0 errores:

1. `src/ui/dark_theme.gd:167` slider 180×34 → 180×40;
   `:189` check 38 → 40 px de alto.
2. `src/ui/hud.gd:777` `_make_button` fija `custom_minimum_size`
   (0, 40): sube selección, órdenes militares, pestañas y botones de
   carta/draft, que antes dependían solo de fuente+márgenes (~35 px).
3. `src/ui/hud.gd:399,524,715,1161` altura mínima 40 en «Nueva
   partida», «Saltar tutorial», «Entrenar trabajador» y toggle de
   cartas/reliquias/objetivos.
4. Toggle fase 5: de 30 a 40 px de alto (`hud.gd:1170` offset_bottom
   146→156; responsive `:818-821` panel baja 10 px —150→160 / 118→128—
   y toggle a panel_top−44), para no tapar el panel superior.

Sin cambios en sprites, audio, fuentes, presets ni lógica.

## 7. Limitaciones honestas

- **Sin Godot no se ve el layout real ni se oye la mezcla**: solapes a
  1280×720 y en móvil, popup de OptionButton, nine-patch del panel,
  legibilidad de sprites a tamaño de juego, crossfades de música,
  ducking y niveles relativos en contexto quedan para la primera
  apertura en motor. Las alturas táctiles son las fijadas en código,
  no medidas en pantalla.
- El halo se mide por color/alfa, no visualmente sobre cada fondo del
  juego; los 8 avisos son compatibles con follaje/borde histórico.
- El salto de loop es de sample, no escucha: un acento musical en el
  tiempo 1 no es un click, y eso solo se confirma oyendo.
- La exclusión de originales en el paquete no está probada hasta
  exportar (aviso 1 de la sección 2).
